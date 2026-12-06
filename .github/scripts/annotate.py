#!/usr/bin/env python3
"""Recopie un journal dans le résumé de l'exécution (onglet Summary) et en annotations,
pour le lire sans ouvrir les logs.  Usage : annotate.py <journal> <titre>"""
import os
import pathlib
import sys

log = pathlib.Path(sys.argv[1])
title = (sys.argv[2] if len(sys.argv) > 2 else "Résultat").replace(":", " ").replace(",", " ")
text = log.read_text(encoding="utf-8", errors="replace") if log.exists() else "(pas de journal)"

summary = os.environ.get("GITHUB_STEP_SUMMARY")
if summary:
    with open(summary, "a", encoding="utf-8") as f:
        f.write(f"### {title}\n\n```\n{text[-200000:]}\n```\n")

chunks, cur = [], ""
for line in text.splitlines():
    line = line[:3000]
    if cur and len(cur) + len(line) > 3500:
        chunks.append(cur)
        cur = ""
    cur += line + "\n"
if cur:
    chunks.append(cur)
if len(chunks) > 9:  # GitHub garde 10 annotations de chaque sorte par étape
    chunks = chunks[:4] + [f"[{len(chunks) - 8} parties omises : journal complet dans Summary]\n"] + chunks[-4:]
for i, c in enumerate(chunks, 1):
    msg = c.replace("%", "%25").replace("\r", "").replace("\n", "%0A")
    print(f"::notice title={title} {i}/{len(chunks)}::{msg}")
