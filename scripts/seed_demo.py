#!/usr/bin/env python3
"""
Génère une base SQLite de démonstration légère pour LégiLocal.
Permet de tester immédiatement l'interface Légifrance, la navigation par date,
la chronologie des versions et le comparateur (diff) avant d'importer
l'intégralité des données officielles DILA via importer_legi.py.
"""

import datetime
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from importer_legi import init_db, create_indexes, normalize_num, normalize_search, natural_num_sort_key, html_to_plain


def build_demo_db(output_path):
    conn, tmp_path = init_db(output_path)
    cur = conn.cursor()

    CIV = "LEGITEXT000006070721"
    PEN = "LEGITEXT000006070719"

    sections = [
        # Code civil
        ("DEMO_CIV_TP", CIV, CIV, "Titre préliminaire : De la publication, des effets et de l'application des lois en général", "VIGUEUR", "1804-03-21", "2999-01-01", 1),
        ("DEMO_CIV_L1", CIV, CIV, "Livre Ier : Des personnes", "VIGUEUR", "1804-03-21", "2999-01-01", 2),
        ("DEMO_CIV_L1_T1", CIV, "DEMO_CIV_L1", "Titre Ier : Des droits civils", "VIGUEUR", "1804-03-21", "2999-01-01", 1),
        ("DEMO_CIV_L3", CIV, CIV, "Livre III : Des différentes manières dont on acquiert la propriété", "VIGUEUR", "1804-03-21", "2999-01-01", 3),
        ("DEMO_CIV_L3_T3", CIV, "DEMO_CIV_L3", "Titre III : Des sources d'obligations", "VIGUEUR", "2016-10-01", "2999-01-01", 1),
        ("DEMO_CIV_L3_T3_OLD", CIV, "DEMO_CIV_L3", "Titre III : Des contrats ou des obligations conventionnelles en général (ancien)", "ABROGE", "1804-02-17", "2016-10-01", 2),
        ("DEMO_CIV_L3_T3_ST1", CIV, "DEMO_CIV_L3_T3", "Sous-titre Ier : Le contrat", "VIGUEUR", "2016-10-01", "2999-01-01", 1),
        ("DEMO_CIV_L3_T3_ST2", CIV, "DEMO_CIV_L3_T3", "Sous-titre II : La responsabilité extracontractuelle", "VIGUEUR", "2016-10-01", "2999-01-01", 2),
        ("DEMO_CIV_L3_T4_OLD", CIV, "DEMO_CIV_L3", "Titre IV : Des engagements qui se forment sans convention (ancien)", "ABROGE", "1804-02-19", "2016-10-01", 3),

        # Code pénal
        ("DEMO_PEN_L1", PEN, PEN, "Livre Ier : Dispositions générales", "VIGUEUR", "1994-03-01", "2999-01-01", 1),
        ("DEMO_PEN_L1_T1", PEN, "DEMO_PEN_L1", "Titre Ier : De la loi pénale", "VIGUEUR", "1994-03-01", "2999-01-01", 1),
        ("DEMO_PEN_L1_T2", PEN, "DEMO_PEN_L1", "Titre II : De la responsabilité pénale", "VIGUEUR", "1994-03-01", "2999-01-01", 2),
        ("DEMO_PEN_L2", PEN, PEN, "Livre II : Des crimes et délits contre les personnes", "VIGUEUR", "1994-03-01", "2999-01-01", 2),
        ("DEMO_PEN_L3", PEN, PEN, "Livre III : Des crimes et délits contre les biens", "VIGUEUR", "1994-03-01", "2999-01-01", 3),
    ]

    cur.executemany(
        "INSERT INTO sections (id, code_id, parent_id, titre, etat, date_debut, date_fin, ordre) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        sections,
    )

    sec_titles = {s[0]: s[3] for s in sections}
    sec_parents = {s[0]: s[2] for s in sections}

    def make_chain(sec_id, code_id):
        chain = []
        curr = sec_id
        while curr and curr != code_id:
            chain.insert(0, {"id": curr, "titre": sec_titles[curr]})
            curr = sec_parents.get(curr)
        return json.dumps(chain, ensure_ascii=False)

    # Échantillon de démonstration (plusieurs versions historiques pour tester la navigation temporelle et le diff)
    demo_articles = [
        # Code civil - Art. 1 (2 versions)
        (
            "DEMO_CIV_1_1804", CIV, "DEMO_CIV_TP", "1", "GRP_CIV_1", "MODIFIE",
            "1804-03-21", "2004-06-01", 1,
            "<p>[Base de démonstration — version historique 1804] Les lois sont exécutoires dans tout le territoire français en vertu de la promulgation faite par le chef de l'État, à compter de leur connaissance présumée dans chaque département.</p>",
            "<p>Importez la base officielle DILA pour obtenir le texte intégral officiel de l'ensemble des articles.</p>",
            [("CREATION", "Loi du 5 mars 1803 promulguée le 15 mars 1803 (Code civil des Français)", "1803-03-05")]
        ),
        (
            "DEMO_CIV_1_2004", CIV, "DEMO_CIV_TP", "1", "GRP_CIV_1", "VIGUEUR",
            "2004-06-01", "2999-01-01", 1,
            "<p>[Base de démonstration — version en vigueur depuis 2004] Les lois et actes administratifs publiés au Journal officiel entrent en vigueur à la date qu'ils fixent ou, à défaut, le lendemain de leur publication, sous réserve des mesures d'exécution nécessaires.</p>",
            "",
            [("MODIFICATION", "Ordonnance n°2004-164 du 20 février 2004 - art. 1", "2004-02-20")]
        ),
        # Code civil - Art. 9
        (
            "DEMO_CIV_9_1970", CIV, "DEMO_CIV_L1_T1", "9", "GRP_CIV_9", "VIGUEUR",
            "1970-07-19", "2999-01-01", 1,
            "<p>[Base de démonstration] Chacun a droit au respect de sa vie privée. Les juges peuvent prescrire toute mesure propre à empêcher ou faire cesser une atteinte à l'intimité de la vie privée, y compris en référé en cas d'urgence.</p>",
            "",
            [("CREATION", "Loi n°70-643 du 17 juillet 1970 - art. 22", "1970-07-17")]
        ),
        # Code civil - Art. 1101 (2 versions : 1804 vs 2016)
        (
            "DEMO_CIV_1101_1804", CIV, "DEMO_CIV_L3_T3_OLD", "1101", "GRP_CIV_1101", "MODIFIE",
            "1804-02-17", "2016-10-01", 1,
            "<p>[Base de démonstration — version 1804–2016] Le contrat est une convention par laquelle une ou plusieurs personnes s'obligent, envers une ou plusieurs autres, à donner, à faire ou à ne pas faire quelque chose.</p>",
            "",
            [("CREATION", "Loi du 7 février 1804 promulguée le 17 février 1804", "1804-02-07")]
        ),
        (
            "DEMO_CIV_1101_2016", CIV, "DEMO_CIV_L3_T3_ST1", "1101", "GRP_CIV_1101", "VIGUEUR",
            "2016-10-01", "2999-01-01", 1,
            "<p>[Base de démonstration — version en vigueur depuis le 1er octobre 2016] Le contrat est un accord de volontés entre deux ou plusieurs personnes destiné à créer, modifier, transmettre ou éteindre des obligations. Voir aussi l'article 1104.</p>",
            "",
            [("MODIFICATION", "Ordonnance n°2016-131 du 10 février 2016 - art. 2", "2016-02-10")]
        ),
        # Code civil - Art. 1104
        (
            "DEMO_CIV_1104_2016", CIV, "DEMO_CIV_L3_T3_ST1", "1104", "GRP_CIV_1104", "VIGUEUR",
            "2016-10-01", "2999-01-01", 2,
            "<p>[Base de démonstration] Les contrats doivent être négociés, formés et exécutés de bonne foi. Cette disposition est d'ordre public. (Cf. ancien article 1134).</p>",
            "",
            [("MODIFICATION", "Ordonnance n°2016-131 du 10 février 2016 - art. 2", "2016-02-10")]
        ),
        # Code civil - Ancien Art. 1134 (abrogé/déplacé en 2016)
        (
            "DEMO_CIV_1134_1804", CIV, "DEMO_CIV_L3_T3_OLD", "1134", "GRP_CIV_1134", "ABROGE",
            "1804-02-17", "2016-10-01", 2,
            "<p>[Base de démonstration — ancien article 1134, 1804–2016] Les conventions légalement formées tiennent lieu de loi à ceux qui les ont faites. Elles ne peuvent être révoquées que de leur consentement mutuel ou pour les causes autorisées par la loi, et doivent être exécutées de bonne foi.</p>",
            "<p>Dispositions reprises aux articles 1103, 1104 et 1193 à compter du 1er octobre 2016.</p>",
            [("ABROGATION", "Ordonnance n°2016-131 du 10 février 2016 - art. 2", "2016-02-10")]
        ),
        # Code civil - Art. 1195 (2 versions : 2016 vs 2018)
        (
            "DEMO_CIV_1195_2016", CIV, "DEMO_CIV_L3_T3_ST1", "1195", "GRP_CIV_1195", "MODIFIE",
            "2016-10-01", "2018-10-01", 3,
            "<p>[Base de démonstration — version 2016] Si un changement de circonstances imprévisible lors de la conclusion du contrat rend l'exécution excessivement onéreuse pour une partie qui n'avait pas accepté d'en assumer le risque, celle-ci peut demander une renégociation du contrat à son cocontractant.</p>",
            "",
            [("CREATION", "Ordonnance n°2016-131 du 10 février 2016 - art. 2", "2016-02-10")]
        ),
        (
            "DEMO_CIV_1195_2018", CIV, "DEMO_CIV_L3_T3_ST1", "1195", "GRP_CIV_1195", "VIGUEUR",
            "2018-10-01", "2999-01-01", 3,
            "<p>[Base de démonstration — version consolidée 2018] Si un changement de circonstances imprévisible lors de la conclusion du contrat rend l'exécution excessivement onéreuse pour une partie qui n'avait pas accepté d'en assumer le risque, celle-ci peut demander une renégociation du contrat, tout en continuant à exécuter ses obligations durant la renégociation. À défaut d'accord, le juge peut réviser ou mettre fin au contrat à la demande d'une partie.</p>",
            "",
            [("MODIFICATION", "Loi n°2018-287 du 20 avril 2018 de ratification - art. 16", "2018-04-20")]
        ),
        # Code civil - Art. 1240 (ex-1382)
        (
            "DEMO_CIV_1240_2016", CIV, "DEMO_CIV_L3_T3_ST2", "1240", "GRP_CIV_1240", "VIGUEUR",
            "2016-10-01", "2999-01-01", 1,
            "<p>[Base de démonstration — ex-article 1382] Tout fait quelconque de l'homme qui cause à autrui un dommage oblige celui par la faute duquel il est arrivé à le réparer. Voir aussi l'ancien article 1382.</p>",
            "<p>Numérotation issue de l'ordonnance n°2016-131 du 10 février 2016 (anciennement article 1382).</p>",
            [("TRANSFERT", "Ordonnance n°2016-131 du 10 février 2016 - art. 2 (ancien art. 1382)", "2016-02-10")]
        ),
        # Code civil - Ancien Art. 1382
        (
            "DEMO_CIV_1382_1804", CIV, "DEMO_CIV_L3_T4_OLD", "1382", "GRP_CIV_1382", "ABROGE",
            "1804-02-19", "2016-10-01", 1,
            "<p>[Base de démonstration — version historique 1804–2016] Tout fait quelconque de l'homme qui cause à autrui un dommage oblige celui par la faute duquel il est arrivé à le réparer. (Transféré à l'article 1240 au 1er octobre 2016).</p>",
            "",
            [("TRANSFERT", "Ordonnance n°2016-131 du 10 février 2016 - art. 2 (devenu art. 1240)", "2016-02-10")]
        ),

        # Code pénal - Art. 111-3
        (
            "DEMO_PEN_111_3", PEN, "DEMO_PEN_L1_T1", "111-3", "GRP_PEN_111_3", "VIGUEUR",
            "1994-03-01", "2999-01-01", 1,
            "<p>[Base de démonstration — Principe de légalité] Nul ne peut être puni pour un crime ou pour un délit dont les éléments ne sont pas définis par la loi, ni pour une contravention dont les éléments ne sont pas définis par le règlement. Voir aussi l'article 111-4.</p>",
            "",
            [("CREATION", "Loi n°92-683 du 22 juillet 1992 portant réforme des dispositions générales du code pénal", "1992-07-22")]
        ),
        # Code pénal - Art. 111-4
        (
            "DEMO_PEN_111_4", PEN, "DEMO_PEN_L1_T1", "111-4", "GRP_PEN_111_4", "VIGUEUR",
            "1994-03-01", "2999-01-01", 2,
            "<p>[Base de démonstration] La loi pénale est d'interprétation stricte.</p>",
            "",
            [("CREATION", "Loi n°92-683 du 22 juillet 1992", "1992-07-22")]
        ),
        # Code pénal - Art. 112-1
        (
            "DEMO_PEN_112_1", PEN, "DEMO_PEN_L1_T1", "112-1", "GRP_PEN_112_1", "VIGUEUR",
            "1994-03-01", "2999-01-01", 3,
            "<p>[Base de démonstration — Application dans le temps] Sont seuls punissables les faits constitutifs d'une infraction à la date à laquelle ils ont été commis. Toutefois, les dispositions nouvelles moins sévères s'appliquent aux infractions commises avant leur entrée en vigueur et n'ayant pas donné lieu à une condamnation passée en force de chose jugée.</p>",
            "",
            [("CREATION", "Loi n°92-683 du 22 juillet 1992", "1992-07-22")]
        ),
        # Code pénal - Art. 121-3 (3 VERSIONS HISTORIQUES pour démontrer le comparateur !)
        (
            "DEMO_PEN_121_3_1994", PEN, "DEMO_PEN_L1_T2", "121-3", "GRP_PEN_121_3", "MODIFIE",
            "1994-03-01", "1996-05-14", 1,
            "<p>[Base de démonstration — version initiale 1994] Il n'y a point de crime ou de délit sans intention de le commettre. Toutefois, lorsque la loi le prévoit, il y a délit en cas d'imprudence, de négligence ou de mise en danger délibérée de la personne d'autrui.</p>",
            "",
            [("CREATION", "Loi n°92-683 du 22 juillet 1992", "1992-07-22")]
        ),
        (
            "DEMO_PEN_121_3_1996", PEN, "DEMO_PEN_L1_T2", "121-3", "GRP_PEN_121_3", "MODIFIE",
            "1996-05-14", "2000-07-11", 1,
            "<p>[Base de démonstration — version 1996] Il n'y a point de crime ou de délit sans intention de le commettre. Toutefois, lorsque la loi le prévoit, il y a délit en cas d'imprudence, de négligence ou de manquement à une obligation de prudence ou de sécurité prévue par la loi ou les règlements, sauf si l'auteur des faits a accompli les diligences normales compte tenu de ses missions, de ses compétences et des moyens dont il disposait.</p>",
            "",
            [("MODIFICATION", "Loi n°96-393 du 13 mai 1996 - art. 1", "1996-05-13")]
        ),
        (
            "DEMO_PEN_121_3_2000", PEN, "DEMO_PEN_L1_T2", "121-3", "GRP_PEN_121_3", "VIGUEUR",
            "2000-07-11", "2999-01-01", 1,
            "<p>[Base de démonstration — version Loi Fauchon en vigueur depuis 2000] Il n'y a point de crime ou de délit sans intention de le commettre. Toutefois, lorsque la loi le prévoit, il y a délit en cas de mise en danger délibérée de la personne d'autrui, ou en cas de faute d'imprudence, de négligence ou de manquement à une obligation de prudence ou de sécurité.</p><p>En cas de causalité indirecte, les personnes physiques ne sont responsables pénalement que s'il est établi qu'elles ont soit violé de façon manifestement délibérée une obligation particulière de prudence ou de sécurité, soit commis une faute caractérisée exposant autrui à un risque d'une particulière gravité qu'elles ne pouvaient ignorer.</p>",
            "",
            [("MODIFICATION", "Loi n°2000-647 du 10 juillet 2000 (Loi Fauchon) - art. 1", "2000-07-10")]
        ),
        # Code pénal - Art. 122-1 (2 versions : 1994 vs 2014)
        (
            "DEMO_PEN_122_1_1994", PEN, "DEMO_PEN_L1_T2", "122-1", "GRP_PEN_122_1", "MODIFIE",
            "1994-03-01", "2014-10-01", 2,
            "<p>[Base de démonstration — version 1994] N'est pas pénalement responsable la personne atteinte, au moment des faits, d'un trouble psychique ou neuropsychique ayant aboli son discernement ou le contrôle de ses actes. La personne dont le discernement était altéré demeure punissable, la juridiction tenant compte de cette circonstance.</p>",
            "",
            [("CREATION", "Loi n°92-683 du 22 juillet 1992", "1992-07-22")]
        ),
        (
            "DEMO_PEN_122_1_2014", PEN, "DEMO_PEN_L1_T2", "122-1", "GRP_PEN_122_1", "VIGUEUR",
            "2014-10-01", "2999-01-01", 2,
            "<p>[Base de démonstration — version 2014] N'est pas pénalement responsable la personne atteinte, au moment des faits, d'un trouble psychique ou neuropsychique ayant aboli son discernement ou le contrôle de ses actes. La personne dont le discernement était altéré demeure punissable ; la peine privative de liberté encourue est en principe réduite du tiers (ou ramenée à trente ans en cas de réclusion à perpétuité), sauf décision spécialement motivée.</p>",
            "",
            [("MODIFICATION", "Loi n°2014-896 du 15 août 2014 - art. 17", "2014-08-15")]
        ),
        # Code pénal - Art. 122-5
        (
            "DEMO_PEN_122_5", PEN, "DEMO_PEN_L1_T2", "122-5", "GRP_PEN_122_5", "VIGUEUR",
            "1994-03-01", "2999-01-01", 3,
            "<p>[Base de démonstration — Légitime défense] N'est pas pénalement responsable la personne qui, devant une atteinte injustifiée envers elle-même ou autrui, accomplit dans le même temps un acte commandé par la nécessité de la légitime défense, sauf disproportion entre les moyens de défense employés et la gravité de l'atteinte.</p>",
            "",
            [("CREATION", "Loi n°92-683 du 22 juillet 1992", "1992-07-22")]
        ),
        # Code pénal - Art. 221-1
        (
            "DEMO_PEN_221_1", PEN, "DEMO_PEN_L2", "221-1", "GRP_PEN_221_1", "VIGUEUR",
            "1994-03-01", "2999-01-01", 1,
            "<p>[Base de démonstration — Meurtre] Le fait de donner volontairement la mort à autrui constitue un meurtre. Il est puni de trente ans de réclusion criminelle.</p>",
            "",
            [("CREATION", "Loi n°92-684 du 22 juillet 1992", "1992-07-22")]
        ),
        # Code pénal - Art. 311-1
        (
            "DEMO_PEN_311_1", PEN, "DEMO_PEN_L3", "311-1", "GRP_PEN_311_1", "VIGUEUR",
            "1994-03-01", "2999-01-01", 1,
            "<p>[Base de démonstration — Vol] Le vol est la soustraction frauduleuse de la chose d'autrui.</p>",
            "",
            [("CREATION", "Loi n°92-685 du 22 juillet 1992", "1992-07-22")]
        ),
    ]

    # Grouper les versions par version_group pour peupler article_versions
    groups = {}
    for row in demo_articles:
        aid, code_id, sec_id, num, vgroup, etat, ddeb, dfin, ordre, thtml, nhtml, liens = row
        groups.setdefault(vgroup, []).append((aid, num, etat, ddeb, dfin))

        tplain = html_to_plain(thtml)
        tsearch = normalize_search(f"{num} {tplain}")
        cur.execute(
            """INSERT INTO articles
            (id, code_id, section_id, num, num_norm, num_sort, version_group, etat,
             date_debut, date_fin, texte_html, texte_plain, texte_search, nota_html, ordre, chemin_json)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
            (aid, code_id, sec_id, num, normalize_num(num), natural_num_sort_key(num), vgroup, etat,
             ddeb, dfin, thtml, tplain, tsearch, nhtml, ordre, make_chain(sec_id, code_id)),
        )
        for tlien, lib, dsig in liens:
            cur.execute(
                "INSERT INTO liens (article_id, type_lien, sens, cible_id, cible_cid, cible_num, libelle, date_signa) VALUES (?, ?, 'source', '', '', '', ?, ?)",
                (aid, tlien, lib, dsig),
            )

    for vgroup, vlist in groups.items():
        for aid, _, _, _, _ in vlist:
            for vid, vnum, vetat, vdeb, vfin in vlist:
                cur.execute(
                    "INSERT OR IGNORE INTO article_versions (article_id, version_id, num, etat, date_debut, date_fin) VALUES (?, ?, ?, ?, ?, ?)",
                    (aid, vid, vnum, vetat, vdeb, vfin),
                )

    meta = {
        "source": "demo",
        "archive_name": "base_demonstration_integree",
        "build_date": datetime.datetime.now().strftime("%Y-%m-%d %H:%M"),
        "article_count": str(len(demo_articles)),
        "section_count": str(len(sections)),
    }
    cur.executemany("INSERT OR REPLACE INTO metadata (key, value) VALUES (?, ?)", list(meta.items()))
    conn.commit()
    create_indexes(conn)
    conn.close()
    os.replace(tmp_path, output_path)
    print(f"Base de démonstration générée : {output_path} ({len(demo_articles)} versions)")


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "data", "codes.sqlite")
    build_demo_db(out)
