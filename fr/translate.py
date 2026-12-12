#!/usr/bin/env python3
"""Remplace les textes chinois de l'interface par leur traduction (fr/fr.json).
Usage : python3 fr/translate.py [--extract fichier.json]"""
import json, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SKIP_DIRS = ("lib/http/", "lib/grpc/")
HAN = re.compile(r"[\u4e00-\u9fff]")

def scan(src, i, out, depth=0):
    """Parcourt src depuis i ; ajoute (start, end, contenu) des littéraux à out.
    Renvoie l'index de fin (sur '}' fermante si depth>0)."""
    n = len(src)
    brace = 0
    while i < n:
        c = src[i]
        if src.startswith("//", i):
            j = src.find("\n", i); i = n if j < 0 else j; continue
        if src.startswith("/*", i):
            j = src.find("*/", i + 2); i = n if j < 0 else j + 2; continue
        if c in "'\"":
            raw = i > 0 and src[i-1] == "r" and not (src[i-2:i-1].isalnum() or src[i-2:i-1] == "_")
            q = src[i:i+3] if src[i:i+3] in ("'''", '"""') else c
            start = i + len(q); j = start
            while j < n and not src.startswith(q, j):
                if src[j] == "\\" and not raw: j += 2; continue
                if src.startswith("${", j) and not raw:
                    j = scan(src, j + 2, out, depth + 1) + 1; continue
                if src[j] == "\n" and len(q) == 1: break
                j += 1
            out.append((start, j, src[start:j], raw))
            i = j + len(q); continue
        if depth:
            if c == "{": brace += 1
            elif c == "}":
                if brace == 0: return i
                brace -= 1
        i += 1
    return i

def risky(src, s, e):
    before = src[max(0, s-40):s-1].rstrip()
    after = src[e+1:e+4].lstrip()
    if re.search(r"(RegExp\(|==|!=|contains\(|startsWith\(|endsWith\(|case|replaceAll\(|split\()$", before):
        return True
    line_start = src.rfind("\n", 0, s) + 1
    if after.startswith(":") and src[line_start:s-1].strip() == "":
        return True   # clé de map / case
    return False

def files():
    for p in sorted((ROOT / "lib").rglob("*.dart")):
        rel = p.relative_to(ROOT).as_posix()
        if not rel.startswith(SKIP_DIRS):
            yield p, rel

def main():
    if len(sys.argv) > 2 and sys.argv[1] == "--extract":
        found = {}
        for p, rel in files():
            src = p.read_text(encoding="utf8"); lits = []
            scan(src, 0, lits)
            for s, e, t, raw in lits:
                if HAN.search(t) and not risky(src, s, e):
                    found.setdefault(t, rel)
        json.dump(found, open(sys.argv[2], "w", encoding="utf8"), ensure_ascii=False, indent=1)
        print(len(found), "textes"); return
    tr = {k: v for k, v in json.load(open(ROOT / "fr" / "fr.json", encoding="utf8")).items()
          if valid(k, v)}
    total = 0
    for _ in range(3):  # plusieurs passes pour les textes imbriqués dans ${...}
        total += apply(tr)
    print(f"{total} textes traduits")

INTERP = re.compile(r"\$\{(?:[^{}]|\{[^{}]*\})*\}|\$[A-Za-z_][A-Za-z0-9_]*")

def valid(zh, fr):
    """La traduction doit garder les mêmes variables et guillemets que l'original."""
    ok = (sorted(INTERP.findall(zh)) == sorted(INTERP.findall(fr))
          and all(zh.count(c) == fr.count(c) for c in "'\"{}")
          and zh.count("\\") == fr.count("\\"))
    if not ok:
        print("ignoré :", zh[:60])
    return ok

def apply(tr):
    total = 0
    for p, rel in files():
        src = p.read_text(encoding="utf8"); lits = []
        scan(src, 0, lits)
        reps = [(s, e, tr[t]) for s, e, t, raw in lits
                if t in tr and tr[t] and not risky(src, s, e)]
        # ne garder que les littéraux les plus externes non chevauchants, en partant de la fin
        reps.sort(key=lambda r: (r[0], -r[1]))
        keep, last_end = [], -1
        for r in reps:
            if r[0] >= last_end: keep.append(r); last_end = r[1]
        for s, e, f in reversed(keep):
            src = src[:s] + f + src[e:]
        if keep:
            p.write_text(src, encoding="utf8"); total += len(keep)
    return total

if __name__ == "__main__":
    main()
