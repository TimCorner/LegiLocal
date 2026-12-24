#!/usr/bin/env python3
"""
LégiLocal — Importateur officiel DILA Open Data (Base LEGI) v2
Extrait l'intégralité du Code civil et du Code pénal (TOUTES les versions :
en vigueur, modifiées, abrogées, différées) directement depuis l'archive
Freemium_legi_global_*.tar.gz en streaming (sans décompresser sur le disque).

Améliorations v2 :
- Utilise curl natif sur macOS (HTTP/2, certificats système, reprise auto -C -)
  avec repli automatique sur urllib Python.
- Rapport de progression fluide toutes les 0,4s (Mo téléchargés, vitesse Mo/s,
  pourcentage même si le serveur DILA ne renvoie pas de Content-Length).
"""

import argparse
import datetime
import html
import json
import os
import re
import shutil
import signal
import sqlite3
import ssl
import subprocess
import sys
import tarfile
import time
import unicodedata
import urllib.request
import xml.etree.ElementTree as ET

DILA_LEGI_INDEX_URL = "https://echanges.dila.gouv.fr/OPENDATA/LEGI/"

ALL_KNOWN_CODES = {
    "LEGITEXT000006070721": ("Code civil", "C. civ.", 1),
    "LEGITEXT000006070719": ("Code pénal", "C. pén.", 2),
    "LEGITEXT000006070716": ("Code de procédure civile", "CPC", 3),
    "LEGITEXT000006071154": ("Code de procédure pénale", "CPP", 4),
    "LEGITEXT000005634379": ("Code de commerce", "C. com.", 5),
    "LEGITEXT000006072050": ("Code du travail", "C. trav.", 6),
    "LEGITEXT000006069565": ("Code de la consommation", "C. consom.", 7),
    "LEGITEXT000006070933": ("Code de justice administrative", "CJA", 8),
}

TARGET_CODES = {
    "LEGITEXT000006070721": ALL_KNOWN_CODES["LEGITEXT000006070721"],
    "LEGITEXT000006070719": ALL_KNOWN_CODES["LEGITEXT000006070719"],
}
TARGET_BYTES = [cid.encode("ascii") for cid in TARGET_CODES.keys()]


def configure_target_codes(codes_csv):
    global TARGET_CODES, TARGET_BYTES
    if not codes_csv:
        return
    selected = {}
    for raw in codes_csv.split(","):
        cid = raw.strip()
        if cid in ALL_KNOWN_CODES:
            selected[cid] = ALL_KNOWN_CODES[cid]
    if selected:
        TARGET_CODES = selected
        TARGET_BYTES = [cid.encode("ascii") for cid in TARGET_CODES.keys()]

TAG_RE = re.compile(r"<[^>]+>")
WS_RE = re.compile(r"\s+")
NUM_TOKEN_RE = re.compile(r"(\d+|[a-zA-Z]+)")

ACTIVE_CHILD_PROC = None
ACTIVE_TMP_DB = None


def _cleanup_on_signal(_signum, _frame):
    global ACTIVE_CHILD_PROC, ACTIVE_TMP_DB
    if ACTIVE_CHILD_PROC is not None:
        try:
            ACTIVE_CHILD_PROC.terminate()
            ACTIVE_CHILD_PROC.wait(timeout=3)
        except Exception:
            try:
                ACTIVE_CHILD_PROC.kill()
            except Exception:
                pass
    if ACTIVE_TMP_DB and os.path.exists(ACTIVE_TMP_DB):
        try:
            os.remove(ACTIVE_TMP_DB)
        except Exception:
            pass
    sys.exit(143)


signal.signal(signal.SIGTERM, _cleanup_on_signal)
signal.signal(signal.SIGINT, _cleanup_on_signal)


def emit_progress(stage, percent, message):
    payload = json.dumps({"stage": stage, "percent": round(percent, 1), "message": message}, ensure_ascii=False)
    print(f"PROGRESS:{payload}", flush=True)


def strip_accents(text):
    if not text:
        return ""
    nfkd = unicodedata.normalize("NFKD", text)
    return "".join(c for c in nfkd if not unicodedata.combining(c))


def normalize_search(text):
    if not text:
        return ""
    s = strip_accents(text).lower()
    s = re.sub(r"[^a-z0-9\-]+", " ", s)
    return WS_RE.sub(" ", s).strip()


def normalize_num(num):
    if not num:
        return ""
    s = strip_accents(num).lower().strip()
    s = re.sub(r"^art(?:icle)?\.?\s*", "", s)
    s = re.sub(r"\s+", " ", s)
    return s


def natural_num_sort_key(num):
    if not num:
        return "zzz"
    parts = NUM_TOKEN_RE.findall(num)
    out = []
    for p in parts:
        if p.isdigit():
            out.append(p.zfill(6))
        else:
            out.append(p.lower().ljust(6, "_"))
    return ".".join(out)


def inner_xml_html(elem):
    if elem is None:
        return ""
    parts = []
    if elem.text:
        parts.append(elem.text)
    for child in elem:
        parts.append(ET.tostring(child, encoding="unicode"))
    return "".join(parts).strip()


def html_to_plain(raw_html):
    if not raw_html:
        return ""
    s = re.sub(r"</p\s*>", "\n\n", raw_html, flags=re.IGNORECASE)
    s = re.sub(r"<br\s*/?>", "\n", s, flags=re.IGNORECASE)
    s = re.sub(r"</(li|tr|div|h[1-6])\s*>", "\n", s, flags=re.IGNORECASE)
    s = TAG_RE.sub("", s)
    s = html.unescape(s)
    lines = [re.sub(r"[ \t]+", " ", line).strip() for line in s.splitlines()]
    text = "\n".join(lines)
    return re.sub(r"\n{3,}", "\n\n", text).strip()


def init_db(db_path):
    os.makedirs(os.path.dirname(os.path.abspath(db_path)), exist_ok=True)
    tmp_path = db_path + ".tmp"
    if os.path.exists(tmp_path):
        os.remove(tmp_path)
    conn = sqlite3.connect(tmp_path)
    conn.execute("PRAGMA journal_mode = OFF")
    conn.execute("PRAGMA synchronous = OFF")
    conn.execute("PRAGMA cache_size = -64000")
    conn.executescript("""
        CREATE TABLE metadata (
            key TEXT PRIMARY KEY,
            value TEXT
        );
        CREATE TABLE codes (
            id TEXT PRIMARY KEY,
            titre TEXT NOT NULL,
            titre_court TEXT NOT NULL,
            ordre INTEGER NOT NULL
        );
        CREATE TABLE sections (
            id TEXT PRIMARY KEY,
            code_id TEXT NOT NULL,
            parent_id TEXT NOT NULL,
            titre TEXT NOT NULL,
            etat TEXT,
            date_debut TEXT,
            date_fin TEXT,
            ordre INTEGER DEFAULT 0
        );
        CREATE TABLE articles (
            id TEXT PRIMARY KEY,
            code_id TEXT NOT NULL,
            section_id TEXT,
            num TEXT NOT NULL,
            num_norm TEXT NOT NULL,
            num_sort TEXT NOT NULL,
            version_group TEXT NOT NULL,
            etat TEXT,
            date_debut TEXT,
            date_fin TEXT,
            texte_html TEXT,
            texte_plain TEXT,
            texte_search TEXT,
            nota_html TEXT,
            ordre INTEGER DEFAULT 0,
            chemin_json TEXT
        );
        CREATE TABLE article_versions (
            article_id TEXT NOT NULL,
            version_id TEXT NOT NULL,
            num TEXT,
            etat TEXT,
            date_debut TEXT,
            date_fin TEXT,
            PRIMARY KEY (article_id, version_id)
        );
        CREATE TABLE liens (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            article_id TEXT NOT NULL,
            type_lien TEXT,
            sens TEXT,
            cible_id TEXT,
            cible_cid TEXT,
            cible_num TEXT,
            libelle TEXT,
            date_signa TEXT
        );
    """)
    for cid, (titre, court, ordre) in TARGET_CODES.items():
        conn.execute("INSERT INTO codes (id, titre, titre_court, ordre) VALUES (?, ?, ?, ?)", (cid, titre, court, ordre))
    conn.commit()
    return conn, tmp_path


def create_indexes(conn):
    conn.executescript("""
        CREATE INDEX idx_articles_code_num ON articles(code_id, num_norm);
        CREATE INDEX idx_articles_section ON articles(section_id, ordre, num_sort);
        CREATE INDEX idx_articles_code_dates ON articles(code_id, date_debut, date_fin);
        CREATE INDEX idx_articles_group ON articles(version_group);
        CREATE INDEX idx_articles_etat ON articles(code_id, etat);
        CREATE INDEX idx_sections_parent ON sections(code_id, parent_id, ordre);
        CREATE INDEX idx_liens_article ON liens(article_id);
        CREATE INDEX IF NOT EXISTS idx_liens_cible ON liens(cible_id);
        CREATE INDEX IF NOT EXISTS idx_liens_cible_cid_num ON liens(cible_cid, cible_num);
        CREATE INDEX idx_av_article ON article_versions(article_id);
        CREATE INDEX idx_av_version ON article_versions(version_id);
    """)
    try:
        conn.executescript("""
            CREATE VIRTUAL TABLE articles_fts USING fts5(
                id UNINDEXED,
                num,
                texte_search,
                tokenize = 'unicode61 remove_diacritics 2'
            );
            INSERT INTO articles_fts (id, num, texte_search)
            SELECT id, num, COALESCE(texte_search, '') FROM articles;
        """)
    except sqlite3.OperationalError:
        pass
    conn.commit()


def fetch_text_url(url, timeout=30):
    curl_bin = shutil.which("curl")
    if curl_bin:
        res = subprocess.run(
            [curl_bin, "-fsSL", "--max-time", str(timeout), "-A", "LegiLocal/2.0", url],
            capture_output=True, text=True
        )
        if res.returncode == 0 and res.stdout:
            return res.stdout
    req = urllib.request.Request(url, headers={"User-Agent": "LegiLocal/2.0"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.read().decode("utf-8", errors="replace")
    except ssl.SSLError:
        ctx = ssl._create_unverified_context()
        with urllib.request.urlopen(req, timeout=timeout, context=ctx) as resp:
            return resp.read().decode("utf-8", errors="replace")


def probe_remote_size(url):
    curl_bin = shutil.which("curl")
    if curl_bin:
        try:
            res = subprocess.run(
                [curl_bin, "-sIL", "--max-time", "15", "-A", "LegiLocal/2.0", url],
                capture_output=True, text=True
            )
            matches = re.findall(r"(?i)^content-length:\s*(\d+)", res.stdout, flags=re.MULTILINE)
            if matches:
                val = int(matches[-1])
                if val > 0:
                    return val
        except Exception:
            pass
    return 0


def find_latest_dila_archive():
    emit_progress("discover", 2, "Connexion au serveur Open Data DILA...")
    page = fetch_text_url(DILA_LEGI_INDEX_URL, timeout=30)
    matches = re.findall(r'href=["\'](Freemium_legi_global_[^"\']+\.tar\.gz)["\']', page)
    if not matches:
        matches = re.findall(r'href=["\'](legi_global_[^"\']+\.tar\.gz)["\']', page)
    if not matches:
        raise RuntimeError("Impossible de trouver une archive globale .tar.gz sur le serveur DILA.")
    matches.sort()
    latest = matches[-1]
    emit_progress("discover", 4, f"Archive officielle détectée : {latest}")
    return DILA_LEGI_INDEX_URL + latest, latest


def format_download_status(downloaded, total, speed_bps):
    mb_done = downloaded / (1024 * 1024)
    speed_mbs = speed_bps / (1024 * 1024)
    speed_str = f" — {speed_mbs:.1f} Mo/s" if speed_mbs >= 0.05 else ""
    if total > 0:
        mb_tot = total / (1024 * 1024)
        pct = 5 + min(30.0, (downloaded / total) * 30.0)
        return pct, f"Téléchargement : {mb_done:.1f} Mo / {mb_tot:.0f} Mo{speed_str}"
    else:
        # Progression fluide estimée sur ~1,8 Go si Content-Length est absent
        est_total = 1850 * 1024 * 1024
        pct = 5 + min(29.0, (downloaded / est_total) * 29.0)
        return pct, f"Téléchargement : {mb_done:.1f} Mo reçus{speed_str}"


def download_archive_curl(curl_bin, url, tmp_dl, total):
    global ACTIVE_CHILD_PROC
    start_size = os.path.getsize(tmp_dl) if os.path.exists(tmp_dl) else 0
    if total > 0 and start_size >= total:
        emit_progress("download", 35, f"Téléchargement déjà complet ({start_size / (1024*1024):.0f} Mo).")
        return

    cmd = [
        curl_bin,
        "-fL",
        "-C", "-",
        "--connect-timeout", "25",
        "--speed-time", "45",
        "--speed-limit", "512",
        "--retry", "3",
        "--retry-delay", "2",
        "-A", "LegiLocal/2.0",
        "-s", "-S",
        "-o", tmp_dl,
        url,
    ]
    start_time = time.monotonic()
    last_size = start_size
    last_time = start_time

    proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    ACTIVE_CHILD_PROC = proc
    try:
        while proc.poll() is None:
            time.sleep(0.45)
            now = time.monotonic()
            curr_size = os.path.getsize(tmp_dl) if os.path.exists(tmp_dl) else 0
            dt = max(0.1, now - last_time)
            inst_speed = max(0.0, (curr_size - last_size) / dt)
            avg_speed = max(0.0, (curr_size - start_size) / max(0.5, now - start_time))
            speed = inst_speed if inst_speed > 0 else avg_speed
            pct, msg = format_download_status(curr_size, total, speed)
            emit_progress("download", pct, msg)
            last_size = curr_size
            last_time = now

        stderr_txt = (proc.stderr.read() or b"").decode("utf-8", errors="replace").strip()
        if proc.returncode != 0:
            if proc.returncode == 33 and os.path.exists(tmp_dl):
                # Reprise refusée (ex. fichier partiel obsolète ou 416) : on repart proprement
                os.remove(tmp_dl)
            raise RuntimeError(f"curl a échoué (code {proc.returncode}) : {stderr_txt}")
    finally:
        ACTIVE_CHILD_PROC = None


def _urlopen_with_ssl_fallback(req, timeout=60):
    try:
        return urllib.request.urlopen(req, timeout=timeout)
    except ssl.SSLError:
        ctx = ssl._create_unverified_context()
        return urllib.request.urlopen(req, timeout=timeout, context=ctx)


def download_archive_urllib(url, tmp_dl, total):
    existing = os.path.getsize(tmp_dl) if os.path.exists(tmp_dl) else 0
    if total > 0 and existing >= total:
        return
    headers = {"User-Agent": "LegiLocal/2.0"}
    mode = "wb"
    if existing > 0:
        headers["Range"] = f"bytes={existing}-"
        mode = "ab"

    req = urllib.request.Request(url, headers=headers)
    try:
        resp = _urlopen_with_ssl_fallback(req, timeout=60)
    except urllib.error.HTTPError as e:
        if e.code == 416:
            # Fichier déjà complet
            return
        if existing > 0:
            # Reprise non supportée -> recommencer proprement
            req = urllib.request.Request(url, headers={"User-Agent": "LegiLocal/2.0"})
            resp = _urlopen_with_ssl_fallback(req, timeout=60)
            existing = 0
            mode = "wb"
        else:
            raise

    with resp, open(tmp_dl, mode) as out:
        if resp.status == 200 and existing > 0:
            out.seek(0)
            out.truncate()
            existing = 0
        resp_len = int(resp.headers.get("Content-Length") or 0)
        if resp_len > 0 and total == 0:
            total = existing + resp_len

        downloaded = existing
        start_time = time.monotonic()
        last_report_time = 0.0
        chunk_size = 64 * 1024
        while True:
            chunk = resp.read(chunk_size)
            if not chunk:
                break
            out.write(chunk)
            downloaded += len(chunk)
            now = time.monotonic()
            if now - last_report_time >= 0.45:
                speed = (downloaded - existing) / max(0.2, now - start_time)
                pct, msg = format_download_status(downloaded, total, speed)
                emit_progress("download", pct, msg)
                last_report_time = now


def download_archive(url, dest_path):
    os.makedirs(os.path.dirname(os.path.abspath(dest_path)), exist_ok=True)
    remote_size = probe_remote_size(url)

    if os.path.exists(dest_path):
        local_size = os.path.getsize(dest_path)
        if local_size > 100_000_000 and (remote_size == 0 or local_size == remote_size):
            emit_progress("download", 35, f"Archive déjà en cache ({local_size / (1024*1024):.0f} Mo) : {os.path.basename(dest_path)}")
            return dest_path

    size_hint = f" (~{remote_size / (1024*1024):.0f} Mo)" if remote_size > 0 else ""
    emit_progress("download", 5, f"Connexion pour télécharger {os.path.basename(url)}{size_hint}...")

    tmp_dl = dest_path + ".part"
    curl_bin = shutil.which("curl")
    if curl_bin:
        try:
            download_archive_curl(curl_bin, url, tmp_dl, remote_size)
        except Exception as exc:
            emit_progress("download", 6, f"Repli Python suite à : {exc}")
            download_archive_urllib(url, tmp_dl, remote_size)
    else:
        download_archive_urllib(url, tmp_dl, remote_size)

    if not os.path.exists(tmp_dl) or os.path.getsize(tmp_dl) < 1024:
        raise RuntimeError("Le fichier téléchargé est vide ou incomplet.")

    os.replace(tmp_dl, dest_path)
    emit_progress("download", 35, f"Téléchargement terminé ({os.path.getsize(dest_path) / (1024*1024):.0f} Mo).")
    return dest_path


def get_context_code_id(root):
    texte = root.find("./CONTEXTE/TEXTE")
    if texte is not None:
        cid = texte.attrib.get("cid", "")
        if cid in TARGET_CODES:
            return cid
    return None


def extract_context_chain(root):
    chain = []
    texte = root.find("./CONTEXTE/TEXTE")
    if texte is None:
        return chain

    def walk_tm(node):
        for tm in node.findall("./TM"):
            titre_tm = tm.find("./TITRE_TM")
            if titre_tm is not None:
                sid = titre_tm.attrib.get("id", "").strip()
                title = (titre_tm.text or "").strip()
                debut = titre_tm.attrib.get("debut", "")
                fin = titre_tm.attrib.get("fin", "")
                if sid and title:
                    chain.append({"id": sid, "titre": title, "debut": debut, "fin": fin})
            walk_tm(tm)

    walk_tm(texte)
    return chain


def import_archive(archive_path, db_path):
    global ACTIVE_TMP_DB
    conn, tmp_path = init_db(db_path)
    ACTIVE_TMP_DB = tmp_path
    cur = conn.cursor()

    sections_map = {}
    article_placement = {}

    file_size = os.path.getsize(archive_path) or 1
    files_scanned = 0
    articles_imported = 0
    last_emit = time.monotonic()

    emit_progress("parse", 38, f"Lecture en streaming de {os.path.basename(archive_path)}...")

    succeeded = False
    try:
        with open(archive_path, "rb") as raw_file:
            with tarfile.open(fileobj=raw_file, mode="r|gz") as tar:
                for member in tar:
                    if not member.isfile() or not member.name.endswith(".xml"):
                        continue
                    files_scanned += 1

                    if files_scanned % 250 == 0:
                        now = time.monotonic()
                        if now - last_emit >= 0.45:
                            pos = raw_file.tell()
                            pct = 38 + min(52, (pos / file_size) * 52)
                            emit_progress(
                                "parse",
                                pct,
                                f"Analyse : {files_scanned:,} XML lus — {articles_imported:,} versions extraites"
                            )
                            last_emit = now

                    basename = os.path.basename(member.name)
                    is_target_text = any(basename == f"{cid}.xml" for cid in TARGET_CODES)
                    is_scta = basename.startswith("LEGISCTA")
                    is_arti = basename.startswith("LEGIARTI")
                    if not (is_target_text or is_scta or is_arti):
                        continue

                    fobj = tar.extractfile(member)
                    if fobj is None:
                        continue
                    raw_bytes = fobj.read()

                    if not is_target_text:
                        if not any(tb in raw_bytes for tb in TARGET_BYTES):
                            continue

                    try:
                        root = ET.fromstring(raw_bytes)
                    except ET.ParseError:
                        continue

                    if is_target_text:
                        struct = root.find("./STRUCT")
                        if struct is None:
                            continue
                        code_id = basename[:-4]
                        for idx, lien_s in enumerate(struct.findall("./LIEN_SECTION_TA"), start=1):
                            sid = lien_s.attrib.get("id", "").strip()
                            if not sid:
                                continue
                            titre = (lien_s.text or "").strip()
                            existing = sections_map.get(sid, {})
                            sections_map[sid] = {
                                "id": sid,
                                "code_id": code_id,
                                "parent_id": code_id,
                                "titre": titre or existing.get("titre", ""),
                                "etat": lien_s.attrib.get("etat") or existing.get("etat", "VIGUEUR"),
                                "date_debut": lien_s.attrib.get("debut") or existing.get("date_debut", ""),
                                "date_fin": lien_s.attrib.get("fin") or existing.get("date_fin", "2999-01-01"),
                                "ordre": idx,
                            }
                        for idx, lien_a in enumerate(struct.findall("./LIEN_ART"), start=1):
                            aid = lien_a.attrib.get("id", "").strip()
                            if aid:
                                article_placement[aid] = (code_id, idx)
                        continue

                    code_id = get_context_code_id(root)
                    if not code_id:
                        continue

                    if is_scta:
                        sid = (root.findtext("./ID") or basename[:-4]).strip()
                        titre_ta = (root.findtext("./TITRE_TA") or "").strip()
                        chain = [c for c in extract_context_chain(root) if c["id"] != sid]
                        parent_id = chain[-1]["id"] if chain else code_id

                        existing = sections_map.get(sid, {})
                        sections_map[sid] = {
                            "id": sid,
                            "code_id": code_id,
                            "parent_id": existing.get("parent_id") or parent_id,
                            "titre": titre_ta or existing.get("titre", ""),
                            "etat": existing.get("etat", ""),
                            "date_debut": existing.get("date_debut", ""),
                            "date_fin": existing.get("date_fin", ""),
                            "ordre": existing.get("ordre", 0),
                        }

                        prev_parent = code_id
                        for node in chain:
                            nid = node["id"]
                            if nid not in sections_map:
                                sections_map[nid] = {
                                    "id": nid,
                                    "code_id": code_id,
                                    "parent_id": prev_parent,
                                    "titre": node["titre"],
                                    "etat": "",
                                    "date_debut": node.get("debut", ""),
                                    "date_fin": node.get("fin", ""),
                                    "ordre": 0,
                                }
                            prev_parent = nid

                        struct_ta = root.find("./STRUCTURE_TA")
                        if struct_ta is not None:
                            s_idx = 0
                            a_idx = 0
                            for child in struct_ta:
                                if child.tag == "LIEN_SECTION_TA":
                                    s_idx += 1
                                    csid = child.attrib.get("id", "").strip()
                                    if not csid or csid == sid:
                                        continue
                                    ex = sections_map.get(csid, {})
                                    sections_map[csid] = {
                                        "id": csid,
                                        "code_id": code_id,
                                        "parent_id": sid,
                                        "titre": (child.text or "").strip() or ex.get("titre", ""),
                                        "etat": child.attrib.get("etat") or ex.get("etat", ""),
                                        "date_debut": child.attrib.get("debut") or ex.get("date_debut", ""),
                                        "date_fin": child.attrib.get("fin") or ex.get("date_fin", ""),
                                        "ordre": s_idx,
                                    }
                                elif child.tag == "LIEN_ART":
                                    a_idx += 1
                                    aid = child.attrib.get("id", "").strip()
                                    if aid:
                                        article_placement[aid] = (sid, a_idx)
                        continue

                    if is_arti:
                        aid = (root.findtext("./META/META_COMMUN/ID") or basename[:-4]).strip()
                        meta_art = root.find("./META/META_SPEC/META_ARTICLE")
                        if meta_art is None:
                            continue
                        num = (meta_art.findtext("./NUM") or "").strip() or aid
                        etat = (meta_art.findtext("./ETAT") or "").strip()
                        date_debut = (meta_art.findtext("./DATE_DEBUT") or "").strip()
                        date_fin = (meta_art.findtext("./DATE_FIN") or "").strip()

                        bloc = root.find("./BLOC_TEXTUEL/CONTENU")
                        texte_html = inner_xml_html(bloc)
                        texte_plain = html_to_plain(texte_html)
                        texte_search = normalize_search(f"{num} {texte_plain}")

                        nota = root.find("./NOTA/CONTENU")
                        nota_html = inner_xml_html(nota)

                        chain = extract_context_chain(root)
                        prev_parent = code_id
                        for node in chain:
                            nid = node["id"]
                            if nid not in sections_map:
                                sections_map[nid] = {
                                    "id": nid,
                                    "code_id": code_id,
                                    "parent_id": prev_parent,
                                    "titre": node["titre"],
                                    "etat": "",
                                    "date_debut": node.get("debut", ""),
                                    "date_fin": node.get("fin", ""),
                                    "ordre": 0,
                                }
                            prev_parent = nid

                        fallback_section_id = chain[-1]["id"] if chain else code_id
                        chemin_json = json.dumps(
                            [{"id": c["id"], "titre": c["titre"]} for c in chain],
                            ensure_ascii=False
                        )

                        version_ids = [aid]
                        versions_rows = []
                        for v_node in root.findall("./VERSIONS/VERSION"):
                            la = v_node.find("./LIEN_ART")
                            if la is None:
                                continue
                            vid = la.attrib.get("id", "").strip()
                            if not vid:
                                continue
                            version_ids.append(vid)
                            versions_rows.append((
                                aid, vid, la.attrib.get("num", num),
                                la.attrib.get("etat") or v_node.attrib.get("etat", ""),
                                la.attrib.get("debut", ""), la.attrib.get("fin", ""),
                            ))

                        version_group = f"{code_id}:{min(version_ids)}"
                        num_norm = normalize_num(num)
                        num_sort = natural_num_sort_key(num)

                        cur.execute(
                            """INSERT OR REPLACE INTO articles
                            (id, code_id, section_id, num, num_norm, num_sort, version_group, etat,
                             date_debut, date_fin, texte_html, texte_plain, texte_search, nota_html, ordre, chemin_json)
                            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                            (aid, code_id, fallback_section_id, num, num_norm, num_sort, version_group, etat,
                             date_debut, date_fin, texte_html, texte_plain, texte_search, nota_html, 0, chemin_json)
                        )

                        if versions_rows:
                            cur.executemany(
                                """INSERT OR IGNORE INTO article_versions
                                (article_id, version_id, num, etat, date_debut, date_fin)
                                VALUES (?, ?, ?, ?, ?, ?)""",
                                versions_rows
                            )

                        liens_rows = []
                        for l_node in root.findall("./LIENS/LIEN"):
                            t_lien = l_node.attrib.get("typelien", "").strip()
                            libelle = (l_node.text or "").strip()
                            if not libelle and not l_node.attrib.get("id"):
                                continue
                            liens_rows.append((
                                aid, t_lien, l_node.attrib.get("sens", ""),
                                l_node.attrib.get("id", ""), l_node.attrib.get("cidtexte", ""),
                                l_node.attrib.get("num", ""), libelle, l_node.attrib.get("datesignatexte", ""),
                            ))
                        if liens_rows:
                            cur.executemany(
                                """INSERT INTO liens
                                (article_id, type_lien, sens, cible_id, cible_cid, cible_num, libelle, date_signa)
                                VALUES (?, ?, ?, ?, ?, ?, ?, ?)""",
                                liens_rows
                            )

                        articles_imported += 1
                        if articles_imported % 2000 == 0:
                            conn.commit()

        if articles_imported == 0:
            raise RuntimeError("Aucun article correspondant aux codes sélectionnés n'a été trouvé dans cette archive.")

        emit_progress("finalize", 92, f"Assemblage de l'arborescence ({len(sections_map):,} sections)...")

        cur.executemany(
            """INSERT OR REPLACE INTO sections
            (id, code_id, parent_id, titre, etat, date_debut, date_fin, ordre)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)""",
            [
                (s["id"], s["code_id"], s["parent_id"], s["titre"], s["etat"], s["date_debut"], s["date_fin"], s["ordre"])
                for s in sections_map.values()
            ]
        )

        if article_placement:
            cur.executemany(
                "UPDATE articles SET section_id = ?, ordre = ? WHERE id = ?",
                [(sid, ordre, aid) for aid, (sid, ordre) in article_placement.items()]
            )

        meta = {
            "source": "dila_legi",
            "archive_name": os.path.basename(archive_path),
            "build_date": datetime.datetime.now().strftime("%Y-%m-%d %H:%M"),
            "article_count": str(articles_imported),
            "section_count": str(len(sections_map)),
        }
        cur.executemany("INSERT OR REPLACE INTO metadata (key, value) VALUES (?, ?)", list(meta.items()))
        conn.commit()

        emit_progress("finalize", 96, "Création des index de recherche rapide...")
        create_indexes(conn)
        conn.execute("ANALYZE")
        conn.close()
        conn = None

        os.replace(tmp_path, db_path)
        succeeded = True
        emit_progress(
            "done",
            100,
            f"Import terminé ! {articles_imported:,} versions d'articles et {len(sections_map):,} sections importées."
        )
    finally:
        if conn is not None:
            try:
                conn.close()
            except Exception:
                pass
        if not succeeded and os.path.exists(tmp_path):
            try:
                os.remove(tmp_path)
            except Exception:
                pass
        ACTIVE_TMP_DB = None


def main():
    if hasattr(sys.stdout, "reconfigure"):
        try:
            sys.stdout.reconfigure(line_buffering=True)
        except Exception:
            pass
    parser = argparse.ArgumentParser(description="Importateur officiel DILA LEGI -> SQLite pour LégiLocal")
    parser.add_argument("--auto", action="store_true", help="Télécharge automatiquement la dernière archive officielle DILA")
    parser.add_argument("--archive", type=str, help="Chemin vers une archive locale Freemium_legi_global_*.tar.gz")
    parser.add_argument("--cache-dir", type=str, default=os.path.expanduser("~/.legilocal_cache"), help="Dossier de cache pour le téléchargement")
    parser.add_argument("--codes", type=str, default="", help="Liste CSV des LEGITEXT à importer (par défaut : Code civil + Code pénal)")
    parser.add_argument("--output", type=str, required=True, help="Chemin du fichier codes.sqlite à générer")
    args = parser.parse_args()

    configure_target_codes(args.codes)

    try:
        if args.archive:
            archive_path = os.path.expanduser(args.archive)
            if not os.path.exists(archive_path):
                raise FileNotFoundError(f"Archive introuvable : {archive_path}")
        elif args.auto:
            url, filename = find_latest_dila_archive()
            archive_path = os.path.join(args.cache_dir, filename)
            download_archive(url, archive_path)
        else:
            parser.error("Spécifiez --auto ou --archive /chemin/vers/archive.tar.gz")

        import_archive(archive_path, args.output)
    except Exception as exc:
        emit_progress("error", 0, f"Erreur : {exc}")
        sys.exit(1)


if __name__ == "__main__":
    main()
