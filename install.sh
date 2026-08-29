#!/usr/bin/env bash
# install.sh — installs night-run-kit into a target repository and checks prerequisites.
#
#   bash install.sh                  # install into the current directory
#   bash install.sh /path/to/repo    # install into a specified directory
#   bash install.sh --user           # install the skill globally; keep state in the current repository
#
# Idempotent: existing config.sh, constraints.md, and queue state are NOT overwritten.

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

echo "== night-run: installing into $TARGET"

# ── 1. prerequisites ─────────────────────────────────────────────────────────
miss=0
need() { command -v "$1" >/dev/null 2>&1 || { echo "  MISSING: $1 — $2"; miss=1; }; }
need bash    "engine shell"
need python3 "portable dates, time windows, acceptance gates"
need awk     "queue operations"
need paseo  "overnight worker and scheduler"
echo "-- required tools checked"
[ "$miss" = "1" ] && echo "   Install missing tools before arming the first night."

echo "-- Paseo detected: schedules use 'paseo schedule create'"

# ── 2. engine and state ───────────────────────────────────────────────────────
NH="$TARGET/.night"
mkdir -p "$NH/briefs" "$NH/runs" "$NH/reports" "$NH/gates/templates"
for f in night-run.sh gates.py; do
  cp "$SRC/engine/$f" "$NH/$f"; chmod +x "$NH/$f"
done
cp "$SRC/engine/gates/templates/night-run.md" "$NH/gates/templates/night-run.md"
cp "$SRC/engine/briefs/_TEMPLATE.md" "$NH/briefs/_TEMPLATE.md"

keep() { [ -f "$2" ] && echo "-- keeping existing $(basename "$2")" || cp "$1" "$2"; }
keep "$SRC/engine/config.sh"      "$NH/config.sh"
keep "$SRC/engine/constraints.md" "$NH/constraints.md"
[ -f "$NH/queue.tsv" ] || : > "$NH/queue.tsv"

cat > "$NH/.gitignore" <<'GI'
# run state: local, do not commit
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

# ── 4. smoke test ─────────────────────────────────────────────────────────────
echo "-- engine smoke test"
( cd "$TARGET" && bash .night/night-run.sh status >/dev/null ) \
  && echo "   status: OK" || { echo "   status: ERROR, engine did not start"; exit 1; }

KD=$(sed -n 's/^NIGHT_KNOWLEDGE_DIR=.*:-\([^}]*\)}.*/\1/p' "$NH/config.sh" | head -1)
OD=$(sed -n 's/^NIGHT_OUTPUT_DIR=.*:-\([^}]*\)}.*/\1/p' "$NH/config.sh" | head -1)

cat <<EOF

== installed:
   engine and state  $NH
   skill             $SK

== before you arm the first night:
   1. Open $NH/config.sh and set account names and result directories.
      Current values: knowledge -> ${KD:-knowledge}/, deliverables -> ${OD:-output}/. Both directories must exist.
   2. Read $NH/constraints.md and add your own restrictions to Z4.
      The default is conservative, but does not know your repository.
   3. Confirm that Paseo has access to a Codex provider. One account is enough; add workers only for tasks with disjoint resources.

== first night:
   cp $NH/briefs/_TEMPLATE.md $NH/briefs/my-task.md        # then fill it in
   bash .night/night-run.sh add my-task "Task title"
   bash .night/night-run.sh status
   python3 .night/gates.py new night-run && python3 .night/gates.py check night-run
   # schedules: SKILL.md section A4
   bash .night/night-run.sh armed 2

== morning:
   bash .night/night-run.sh morning
EOF
