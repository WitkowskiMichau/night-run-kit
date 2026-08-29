#!/usr/bin/env python3
"""gates.py — bramki akceptacyjne z dowodem zamiast ptaszka.

Po co: sekcja „kryteria akceptacji" napisana prozą jest samooceną i nic jej nie weryfikuje.
Ten skrypt zamienia ją w ledger: box odhaczony bez linii EVIDENCE liczy się jako nieodhaczony,
a EVIDENCE bierze się z realnego wyjścia komendy, nie z deklaracji.

Format bramki w pliku markdown:

    - [ ] N1: opis tego, co ma być prawdą
      CHECK: <komenda powłoki>
      EXPECT: /regex na wyjściu/
      EVIDENCE: pending

Bramka bez CHECK jest ręczna: zostaje otwarta, dopóki człowiek nie wpisze EVIDENCE sam.

Użycie:
  gates.py new <nazwa>          # kopia szablonu na dziś, zwraca ścieżkę
  gates.py check <nazwa|plik>   # odpala CHECK-i, wpisuje EVIDENCE, kod 1 gdy coś otwarte
  gates.py open                 # wypisz nieodhaczone bramki we wszystkich plikach
"""
import os, re, sys, subprocess, datetime, shutil, glob

HOME = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.environ.get("NIGHT_PROJECT") or os.path.dirname(HOME)
GATES = os.path.join(HOME, "gates")
TPL = os.path.join(GATES, "templates")
TODAY = datetime.date.today().isoformat()

BOX = re.compile(r"^- \[( |x)\] (\S+):")


def run(cmd, timeout=120):
    try:
        p = subprocess.run(["bash", "-c", cmd], cwd=PROJECT, capture_output=True,
                           text=True, timeout=timeout)
        return (p.stdout + p.stderr).strip()
    except subprocess.TimeoutExpired:
        return "[timeout]"
    except Exception as e:  # noqa: BLE001
        return f"[blad uruchomienia: {e}]"


def check(path):
    lines = open(path, encoding="utf-8").read().split("\n")
    out, i, opened = [], 0, 0
    while i < len(lines):
        m = BOX.match(lines[i])
        if not m:
            out.append(lines[i]); i += 1; continue
        block, j = [lines[i]], i + 1
        while j < len(lines) and (lines[j].startswith("  ") or lines[j].strip() == ""):
            if lines[j].strip() == "" and (j + 1 >= len(lines) or not lines[j + 1].startswith("  ")):
                break
            block.append(lines[j]); j += 1
        cmd = expect = None
        for b in block:
            s = b.strip()
            if s.startswith("CHECK:"):
                cmd = s[6:].strip()
            elif s.startswith("EXPECT:"):
                expect = s[7:].strip().strip("/")
        if cmd:
            res = run(cmd)
            ok = bool(re.search(expect, res, re.M)) if expect else bool(res)
            snippet = " / ".join(res.split("\n"))[:200] or "(brak wyjscia)"
            block[0] = re.sub(r"^- \[( |x)\]", "- [x]" if ok else "- [ ]", block[0])
            ev = f"  EVIDENCE: {'OK' if ok else 'FAIL'} {TODAY} :: {snippet}"
            block = [b for b in block if not b.strip().startswith("EVIDENCE:")] + [ev]
            if not ok:
                opened += 1
        else:
            has_ev = any(b.strip().startswith("EVIDENCE:") and "pending" not in b for b in block)
            if not has_ev or block[0].startswith("- [ ]"):
                opened += 1
        out.extend(block); i = j
    open(path, "w", encoding="utf-8").write("\n".join(out))
    print(path)
    print(f"otwarte bramki: {opened}")
    return 1 if opened else 0


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "help"
    arg = sys.argv[2] if len(sys.argv) > 2 else ""
    os.makedirs(GATES, exist_ok=True)
    if cmd == "new":
        if not arg:
            print("podaj nazwe: gates.py new night-run"); return 2
        src = os.path.join(TPL, arg + ".md")
        if not os.path.isfile(src):
            avail = [os.path.basename(f)[:-3] for f in glob.glob(os.path.join(TPL, "*.md"))]
            print(f"brak szablonu {src} (dostepne: {' '.join(avail) or 'brak'})"); return 2
        dst = os.path.join(GATES, f"{arg}-{TODAY}.md")
        if os.path.exists(dst):
            print(f"istnieje juz plik bramek na dzis, pracuj na nim: {dst}")
        else:
            shutil.copy(src, dst); print(dst)
        return 0
    if cmd == "check":
        if not arg:
            print("podaj nazwe albo plik"); return 2
        path = arg if os.path.isfile(arg) else os.path.join(GATES, f"{arg}-{TODAY}.md")
        if not os.path.isfile(path):
            print(f"brak pliku bramek: {path} (odpal najpierw: gates.py new {arg})"); return 2
        return check(path)
    if cmd == "open":
        found = False
        for f in sorted(glob.glob(os.path.join(GATES, "*.md"))):
            txt = open(f, encoding="utf-8").read()
            n = len(re.findall(r"^- \[ \]", txt, re.M))
            p = len(re.findall(r"^\s*EVIDENCE: pending$", txt, re.M))
            if n or p:
                print(f"{os.path.basename(f)}: nieodhaczone={n}, evidence-pending={p}"); found = True
        if not found:
            print("brak otwartych bramek")
        return 0
    print(__doc__)
    return 0


if __name__ == "__main__":
    sys.exit(main())
