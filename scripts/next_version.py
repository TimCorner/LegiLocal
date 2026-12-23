#!/usr/bin/env python3
"""
Calcule la prochaine version libre pour LégiLocal :
- Si le tag v<VERSION> n'existe pas encore dans Git, retourne VERSION tel quel.
- Sinon, prend le maximum numérique entre VERSION et tous les tags v* existants,
  puis incrémente le numéro de correctif (ex: 2.1 -> 2.1.1, 2.1.1 -> 2.1.2).
"""

import os
import re
import subprocess
import sys


def parse_version(raw: str):
    cleaned = raw.strip().lstrip("vV")
    if "-" in cleaned:
        cleaned = cleaned.split("-", 1)[0]
    parts = [p for p in cleaned.split(".") if p.strip() != ""]
    if not parts or not all(p.isdigit() for p in parts):
        return None
    return tuple(int(p) for p in parts)


def version_key(v):
    # Compare numériquement en complétant par des zéros à droite (ex: (2, 1) == (2, 1, 0)).
    return v + (0,) * max(0, 4 - len(v))


def read_file_version(root_dir: str) -> str:
    version_file = os.path.join(root_dir, "VERSION")
    if os.path.isfile(version_file):
        with open(version_file, "r", encoding="utf-8") as f:
            content = f.read().strip()
            if content:
                return content.lstrip("vV")
    return "2.1"


def list_git_tags(root_dir: str):
    try:
        out = subprocess.check_output(
            ["git", "tag", "-l", "v*"],
            cwd=root_dir,
            stderr=subprocess.DEVNULL,
            text=True,
        )
    except (subprocess.SubprocessError, FileNotFoundError):
        return set(), []

    raw_tags = set()
    parsed = []
    for line in out.splitlines():
        tag = line.strip()
        if not tag:
            continue
        raw_tags.add(tag.lstrip("vV"))
        if re.match(r"^[vV]\d+(\.\d+)*(-.*)?$", tag):
            pv = parse_version(tag)
            if pv is not None:
                parsed.append(pv)
    return raw_tags, parsed


def main():
    root_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    file_version = read_file_version(root_dir)
    raw_tags, parsed_tags = list_git_tags(root_dir)

    if file_version not in raw_tags:
        print(file_version)
        return

    candidates = list(parsed_tags)
    fv = parse_version(file_version)
    if fv is not None:
        candidates.append(fv)

    if not candidates:
        print("2.1.1")
        return

    highest = max(candidates, key=version_key)
    if len(highest) == 1:
        next_v = (highest[0], 0, 1)
    elif len(highest) == 2:
        next_v = (highest[0], highest[1], 1)
    else:
        next_v = (highest[0], highest[1], highest[2] + 1)

    print(".".join(str(x) for x in next_v))


if __name__ == "__main__":
    main()
