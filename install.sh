#!/usr/bin/env bash
# install.sh — wkłada zestaw night-run do wskazanego repozytorium i sprawdza warunki pracy.
#
#   bash install.sh                  # instaluje do bieżącego katalogu
#   bash install.sh /sciezka/do/repo # instaluje do wskazanego
#   bash install.sh --user           # skill globalnie w ~/.codex/skills, stan w bieżącym repo
#
# Idempotentny: istniejące config.sh, constraints.md i kolejka NIE są nadpisywane.

set -euo pipefail
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

USER_SCOPE=0; TARGET=""
for a in "$@"; do
  case "$a" in
    --user) USER_SCOPE=1 ;;
    -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) TARGET="$a" ;;
  esac
done
TARGET="${TARGET:-$PWD}"
# The documented one-command install may point at a repository directory that
# has not been created yet. Create precisely that directory before resolving it.
mkdir -p "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"

echo "== night-run: instalacja do $TARGET"

# ── 1. warunki ────────────────────────────────────────────────────────────────
miss=0
need() { command -v "$1" >/dev/null 2>&1 || { echo "  BRAK: $1 — $2"; miss=1; }; }
need bash    "powłoka silnika"
need python3 "daty przenośne, okna tokenów, bramki"
need awk     "operacje na kolejce"
need paseo  "worker nocny i harmonogram Paseo"
echo "-- wymagane narzędzia sprawdzone"
[ "$miss" = "1" ] && echo "   Uzupełnij braki, zanim uzbroisz pierwszą noc."

echo "-- paseo jest: harmonogramy przez 'paseo schedule create'"

# ── 2. silnik i stan ──────────────────────────────────────────────────────────
NH="$TARGET/.night"
mkdir -p "$NH/briefs" "$NH/runs" "$NH/reports" "$NH/gates/templates"
for f in night-run.sh gates.py; do
  cp "$SRC/engine/$f" "$NH/$f"; chmod +x "$NH/$f"
done
cp "$SRC/engine/gates/templates/night-run.md" "$NH/gates/templates/night-run.md"
cp "$SRC/engine/briefs/_TEMPLATE.md" "$NH/briefs/_TEMPLATE.md"

keep() { [ -f "$2" ] && echo "-- zostawiam istniejący $(basename "$2")" || cp "$1" "$2"; }
keep "$SRC/engine/config.sh"      "$NH/config.sh"
keep "$SRC/engine/constraints.md" "$NH/constraints.md"
[ -f "$NH/queue.tsv" ] || : > "$NH/queue.tsv"

cat > "$NH/.gitignore" <<'GI'
# stan przebiegów: lokalny, nie do repozytorium
runs/
reports/
brief-*.md
gates/*-20*.md
queue.tsv
.armed
.stop
.claim-lock/
cron.log
GI

# ── 3. skill ──────────────────────────────────────────────────────────────────
if [ "$USER_SCOPE" = "1" ]; then
  SK="$HOME/.codex/skills/night-run"
else
  SK="$TARGET/.codex/skills/night-run"
fi
mkdir -p "$SK"
cp "$SRC/skill/SKILL.md" "$SK/SKILL.md"
cp "$SRC/skill/worker-prompt.md" "$SK/worker-prompt.md"

mkdir -p "$TARGET/.night/examples"
cp "$SRC/examples/"*.md "$TARGET/.night/examples/" 2>/dev/null || true

# ── 4. test dymny ─────────────────────────────────────────────────────────────
echo "-- test dymny silnika"
( cd "$TARGET" && bash .night/night-run.sh status >/dev/null ) \
  && echo "   status: OK" || { echo "   status: BŁĄD, silnik nie wystartował"; exit 1; }

KD=$(sed -n 's/^NIGHT_KNOWLEDGE_DIR=.*:-\([^}]*\)}.*/\1/p' "$NH/config.sh" | head -1)
OD=$(sed -n 's/^NIGHT_OUTPUT_DIR=.*:-\([^}]*\)}.*/\1/p' "$NH/config.sh" | head -1)

cat <<EOF

== gotowe. Zainstalowane:
   silnik i stan   $NH
   skill           $SK

== zanim uzbroisz pierwszą noc, zrób trzy rzeczy:
   1. Otwórz $NH/config.sh i ustaw nazwy kont oraz katalogi wyniku.
      Teraz: wiedza -> ${KD:-knowledge}/, deliverable -> ${OD:-output}/. Te katalogi muszą istnieć.
   2. Przeczytaj $NH/constraints.md i dopisz do Z4 własne zakazy.
      Domyślna lista jest ostrożna, ale nie zna Twojego repo.
   3. Sprawdź dostępność providera Codex w Paseo. Jedno konto wystarcza; kolejne workery
      uruchamiaj tylko dla zadań z rozłącznymi zasobami.

== pierwsza noc:
   cp $NH/briefs/_TEMPLATE.md $NH/briefs/moje-zadanie.md   # i wypełnij
   bash .night/night-run.sh add moje-zadanie "Tytuł zadania"
   bash .night/night-run.sh status
   python3 .night/gates.py new night-run && python3 .night/gates.py check night-run
   # harmonogramy: SKILL.md sekcja A4
   bash .night/night-run.sh armed 2

== rano:
   bash .night/night-run.sh morning
EOF
