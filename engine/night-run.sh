#!/usr/bin/env bash
# night-run.sh — overnight queue engine for N model accounts running in parallel.
#
# Po co: agent zostawiony na noc z listą zadań w prompcie kończy z „completed" i zerem
# plików na dysku. Ten skrypt przenosi trzy rzeczy z modelu na dysk:
#   1. WYŁĄCZNOŚĆ — atomowa blokada katalogiem, nie zdanie w prompcie.
#   2. DOMKNIĘCIE — `done` odmawia, gdy zadeklarowanego pliku nie ma albo jest pusty.
#   3. OGRANICZENIA — plik pinowany, wczytywany ponownie przy każdym zapisie, bo
#      kompaktowanie kontekstu kasuje reguły miękkie znacznie mocniej niż twarde.
#
# Trzy poziomy ochrony przed kolizją dwóch workerów, wszystkie na dysku:
#   1. Transakcja wyboru zadania pod krótką blokadą katalogiem (milisekundy), więc dwa
#      równoległe `claim` nigdy nie dostaną tego samego zadania ani nie nadpiszą kolejki.
#   2. Dzierżawa na zadaniu (lease + attempts): padnięty worker oddaje zadanie sam.
#   3. Dzierżawa na ZASOBIE: brief deklaruje `RESOURCES:` (np. `db:crm`, `api:scraper`,
#      `knowledge/sales`), a `claim` nie wyda zadania, którego zasób trzyma ktoś inny.
#
# Okno pracy ma konserwatywny cutoff ustawiany w config.sh. Nie próbujemy
# rekonstruować limitów providera z lokalnych transkryptów innego narzędzia.
#
# Kolumny queue.tsv: 1 status, 2 night, 3 title, 4 brief, 5 created,
#                    6 night:<slug>, 7 claimed_by, 8 lease_until, 9 attempts,
#                    10 artifacts, 11 resources
#
# Usage:
#   night-run.sh add <slug> <title>          # add a task (a brief must exist)
#   night-run.sh claim <account> [--force]   # claim the next task for this account
#   night-run.sh renew <slug>                # renew the lease (checkpoint)
#   night-run.sh done <slug> <file> [file…]  # close after checking artifacts on disk
#   night-run.sh fail <slug> "<reason>"      # return a task to the queue
#   night-run.sh status | sweep | release | armed [n] | stop | resume
#   night-run.sh morning                     # PORANEK: zbiórka nocy
#   night-run.sh brief [noc]                 # scal ślady biegów w jeden brief

set -uo pipefail

NIGHT_HOME="${NIGHT_HOME:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
PROJECT="${NIGHT_PROJECT:-$(cd "$NIGHT_HOME/.." && pwd)}"
# shellcheck source=/dev/null
[ -f "$NIGHT_HOME/config.sh" ] && . "$NIGHT_HOME/config.sh"

Q="$NIGHT_HOME/queue.tsv"
BRIEFS="$NIGHT_HOME/briefs"
RUNS="$NIGHT_HOME/runs"
REPORTS="$NIGHT_HOME/reports"
TXLOCK="$NIGHT_HOME/.claim-lock"
STOPF="$NIGHT_HOME/.stop"
CONSTRAINTS="$NIGHT_HOME/constraints.md"

LEASE_MIN="${NIGHT_LEASE_MIN:-90}"
MAX_RUNS="${NIGHT_MAX_RUNS:-24}"
MAX_ATTEMPTS="${NIGHT_MAX_ATTEMPTS:-3}"
WIN_END_OTHER="${NIGHT_WIN_END_OTHER:-0630}"
TX_WAIT="${NIGHT_TX_WAIT:-10}"
PRIMARY="${NIGHT_PRIMARY:-primary}"
WIN_END_PRIMARY="${NIGHT_WIN_END_PRIMARY:-0230}"
KDIR="${NIGHT_KNOWLEDGE_DIR:-knowledge}"
ODIR="${NIGHT_OUTPUT_DIR:-output}"
REL_HOME="${NIGHT_HOME#"$PROJECT"/}"

mkdir -p "$BRIEFS" "$RUNS" "$REPORTS"
touch "$Q"

# ── pomocniki dat, przenośne między macOS (BSD) a Linuksem (GNU) ───────────────
now() { date +%s; }
py_date() { python3 -c "$1" "${@:2}"; }
# doba nocna: granica o 6:00, więc bieg o 01:00 należy do poprzedniego dnia
NID="$(py_date 'import datetime;print((datetime.datetime.now()-datetime.timedelta(hours=6)).strftime("%Y-%m-%d"))')"
PREV_NID="$(py_date 'import datetime;print((datetime.datetime.now()-datetime.timedelta(hours=6,days=1)).strftime("%Y-%m-%d"))')"
fmt_epoch() { py_date 'import sys,datetime;print(datetime.datetime.fromtimestamp(int(sys.argv[1])).strftime("%H:%M"))' "$1"; }
mins_between() { py_date 'import sys,datetime
f="%Y-%m-%dT%H:%M:%S"
try:
    a=datetime.datetime.strptime(sys.argv[1],f); b=datetime.datetime.strptime(sys.argv[2],f)
    print(int((b-a).total_seconds()//60))
except Exception:
    print("-")' "$1" "$2"; }

runlog() { printf '%s\t%s\t%s\t%s\n' "$(date +%Y-%m-%dT%H:%M:%S)" "${2:--}" "$1" "${3:-}" >> "$RUNS/$NID.tsv"; }
report_path() { echo "$REPORTS/$NID/$1.md"; }

# ── krótka transakcja na wybór zadania ─────────────────────────────────────────
tx_lock() {
  local i=0
  while [ "$i" -lt "$TX_WAIT" ]; do
    if mkdir "$TXLOCK" 2>/dev/null; then date +%s > "$TXLOCK/at"; return 0; fi
    local at; at=$(cat "$TXLOCK/at" 2>/dev/null || echo 0)
    if [ $(( $(now) - at )) -gt 60 ]; then rm -rf "$TXLOCK"; continue; fi
    sleep 1; i=$((i+1))
  done
  return 1
}
tx_unlock() { rm -rf "$TXLOCK"; }

# ── operacje na kolejce ────────────────────────────────────────────────────────
q_set() {  # $1 slug, potem pary: nr_pola wartość ('-' czyści)
  local slug="$1"; shift
  awk -F'\t' -v slug="$slug" -v args="$*" 'BEGIN{OFS="\t"; n=split(args,a," ")}
    { while (NF<11) $(NF+1)="";
      if ($6=="night:" slug) { for(i=1;i<=n;i+=2){ f=a[i]; v=a[i+1]; if(v=="-") v=""; $f=v } }
      print }' "$Q" > "$Q.tmp" && mv "$Q.tmp" "$Q"
}
q_get() { awk -F'\t' -v slug="$1" -v f="$2" '$6=="night:" slug {print $f}' "$Q" | head -1; }

sweep() {
  awk -F'\t' -v n="$(now)" 'BEGIN{OFS="\t"}
    { while(NF<11) $(NF+1)="";
      if ($1=="claimed" && $8!="" && n>$8+0) { $1="open"; $7=""; $8="" }
      print }' "$Q" > "$Q.tmp" && mv "$Q.tmp" "$Q"
}

active_resources() { awk -F'\t' -v n="$(now)" -v skip="$1" '$1=="claimed" && $8+0>n && $6!="night:" skip {print $11}' "$Q" | tr ' ' '\n' | sed '/^$/d' | sort -u; }
account_busy()     { awk -F'\t' -v n="$(now)" -v a="$1" '$1=="claimed" && $8+0>n && index($7,a)==1 {print $6; exit}' "$Q"; }

window_ok() {
  if [ "$1" = "$PRIMARY" ]; then
    [ "$(date +%H%M)" \< "$WIN_END_PRIMARY" ]
  else
    [ "$(date +%H%M)" \< "$WIN_END_OTHER" ]
  fi
}

case "${1:-help}" in

add)
  slug="${2:?slug}"; title="${3:?title}"
  b="$BRIEFS/$slug.md"
  [ -f "$b" ] || { echo "ERROR: brief $b does not exist. A task without complete context cannot enter the queue."; exit 2; }
  if awk -F'\t' -v s="night:$slug" '$6==s{f=1}END{exit !f}' "$Q"; then echo "already exists: $slug"; exit 0; fi
  grep -q '^## Definition of done' "$b" || { echo "ERROR: brief $b has no '## Definition of done' section. Disk state cannot be verified without it."; exit 2; }
  res=$(grep -m1 '^RESOURCES:' "$b" | sed 's/^RESOURCES:[[:space:]]*//' | tr -s ' ')
  [ -z "$res" ] && { echo "ERROR: brief $b has no RESOURCES line. Parallel workers could otherwise write to the same file or database."; exit 2; }
  printf 'open\t%s\t%s\t%s\t%s\t%s\t\t\t0\t\t%s\n' \
    "$NID" "$title" "$REL_HOME/briefs/$slug.md" "$(date +%Y-%m-%d)" "night:$slug" "$res" >> "$Q"
  echo "added to overnight queue: $slug (resources: $res)"
  ;;

armed)
  echo "night=$NID armed_at=$(date +%Y-%m-%dT%H:%M:%S) workers=${2:-2}" > "$NIGHT_HOME/.armed"
  runlog armed "-" "workers=${2:-2}"
  echo "night $NID armed at $(date +%H:%M), workers: ${2:-2}"
  ;;

stop)   touch "$STOPF"; echo "overnight STOP enabled; subsequent runs will exit without working";;
resume) rm -f "$STOPF"; echo "overnight STOP removed";;

claim)
  acct="$PRIMARY"; force=""
  for a in "${@:2}"; do case "$a" in --force) force="--force";; --*) ;; *) acct="$a";; esac; done

  [ -f "$STOPF" ] && { runlog stop "-" "$acct"; echo "STOP. End this turn; do no work."; exit 5; }

  if [ "$force" != "--force" ] && ! window_ok "$acct"; then
    if [ "$acct" = "$PRIMARY" ]; then
      echo "OUTSIDE WINDOW (account $acct): the new-task cutoff is $WIN_END_PRIMARY to protect the morning session."
    else
      echo "OUTSIDE WINDOW (account $acct): work ends at $WIN_END_OTHER to avoid the morning session."
    fi
    runlog window "-" "$acct"; exit 6
  fi

  runs=$(awk -F'\t' '$3=="claim"' "$RUNS/$NID.tsv" 2>/dev/null | wc -l | tr -d ' ')
  if [ "${runs:-0}" -ge "$MAX_RUNS" ]; then
    runlog budget "-" "$acct runs=$runs"; echo "BUDGET: $runs claims tonight, ceiling $MAX_RUNS. End this turn."; exit 4
  fi

  tx_lock || { echo "ZAJĘTE: nie udało się wejść w transakcję wyboru zadania. Zakończ turę, następny bieg spróbuje."; exit 3; }
  sweep
  held=$(account_busy "$acct")
  if [ -n "$held" ]; then
    tx_unlock; runlog busy "$held" "$acct"
    echo "ZAJĘTE: konto $acct trzyma już zadanie ${held#night:}. Domknij je (done/fail), zanim weźmiesz kolejne."; exit 3
  fi

  busy_res=$(active_resources "" | tr '\n' ' ')
  slug=$(awk -F'\t' -v m="$MAX_ATTEMPTS" -v busy="$busy_res" '
    BEGIN{ nb=split(busy,B," "); }
    $1=="open" && $6 ~ /^night:/ {
      a=($9==""?0:$9+0); if (a>=m) next;
      nr=split($11,R," "); coll=0;
      for(i=1;i<=nr;i++) for(j=1;j<=nb;j++) if (R[i]==B[j]) coll=1;
      if (coll) next;
      s=$6; sub(/^night:/,"",s); print s; exit }' "$Q")

  if [ -z "$slug" ]; then
    blocked=$(awk -F'\t' -v m="$MAX_ATTEMPTS" '$1=="open" && $6 ~ /^night:/ && (($9==""?0:$9+0)<m)' "$Q" | wc -l | tr -d ' ')
    tx_unlock
    if [ "${blocked:-0}" -gt 0 ]; then
      runlog blocked "-" "$acct blocked=$blocked"
      echo "ZABLOKOWANE: $blocked zadań czeka, ale wszystkie potrzebują zasobu trzymanego przez drugiego workera ($busy_res). Zakończ turę, następne odpalenie spróbuje ponownie."; exit 7
    fi
    runlog empty "-" "$acct"
    echo "PUSTO: brak kwalifikującego się zadania. Zakończ turę, nic nie wymyślaj."; exit 2
  fi

  att=$(( $(q_get "$slug" 9)+0 + 1 ))
  until_ts=$(( $(now) + LEASE_MIN*60 ))
  q_set "$slug" 1 claimed 7 "$acct-$(date +%H%M)" 8 "$until_ts" 9 "$att"
  tx_unlock
  runlog claim "$slug" "konto=$acct proba=$att"
  rp="$(report_path "$slug")"; mkdir -p "$(dirname "$rp")"
  cat <<EOF
=== ZADANIE NOCNE: $slug (próba $att z $MAX_ATTEMPTS, konto $acct) ===
Noc: $NID · dzierżawa do: $(fmt_epoch "$until_ts") · zasoby zajęte przez Ciebie: $(q_get "$slug" 11)
Raport zapisz do: ${rp#"$PROJECT"/}
Checkpoint: bash $REL_HOME/night-run.sh renew $slug
Domknięcie: bash $REL_HOME/night-run.sh done $slug <ścieżka> [<ścieżka>…]
Porażka:    bash $REL_HOME/night-run.sh fail $slug "powód"
Następne:   bash $REL_HOME/night-run.sh claim $acct

RÓWNOLEGLE PRACUJE DRUGI WORKER. Trzymasz się zasobów wypisanych wyżej i plików z briefu.
Zasób spoza tej listy jest dla Ciebie cudzy, nawet gdy wydaje się wolny.

--- OGRANICZENIA (wczytaj ponownie przed KAŻDYM zapisem) ---
$(cat "$CONSTRAINTS")

--- BRIEF ZADANIA ---
$(cat "$BRIEFS/$slug.md")
EOF
  ;;

renew)
  slug="${2:?slug}"; until_ts=$(( $(now) + LEASE_MIN*60 ))
  q_set "$slug" 8 "$until_ts"; runlog renew "$slug" ""
  echo "dzierżawa $slug przedłużona do $(fmt_epoch "$until_ts")"
  ;;

done)
  slug="${2:?slug}"; shift 2
  rp="$(report_path "$slug")"
  [ -s "$rp" ] || { echo "ODMOWA: brak raportu $rp. Napisz raport, potem domykaj."; exit 1; }
  [ "$(wc -c <"$rp")" -ge 200 ] || { echo "ODMOWA: raport $rp ma poniżej 200 bajtów."; exit 1; }
  [ "$#" -gt 0 ] || { echo "ODMOWA: nie zadeklarowałeś ani jednego pliku. Zadanie bez artefaktu nie jest skończone."; exit 1; }
  miss=""
  for f in "$@"; do
    p="$f"; case "$f" in /*) ;; *) p="$PROJECT/$f";; esac
    [ -s "$p" ] || miss="$miss $f"
  done
  [ -n "$miss" ] && { echo "ODMOWA: zadeklarowane pliki nie istnieją albo są puste:$miss. Status 'completed' bez pliku na dysku to dokładnie ten błąd, dla którego ten silnik powstał."; exit 1; }
  arts=$(printf '%s,' "$@" | sed 's/,$//' | tr ' ' '_')
  tx_lock; q_set "$slug" 1 done 7 - 8 - 10 "${arts:--}"; tx_unlock
  runlog done "$slug" "pliki=$#"
  echo "zamknięte: $slug ($# plików zweryfikowanych na dysku). Zasoby zwolnione."
  ;;

fail)
  slug="${2:?slug}"; reason="${3:-brak powodu}"
  tx_lock; q_set "$slug" 1 open 7 - 8 -; tx_unlock
  runlog fail "$slug" "$reason"
  echo "oddane do kolejki: $slug ($reason)"
  ;;

release) rm -rf "$TXLOCK"; sweep; echo "transakcja odblokowana, wygasłe dzierżawy zwrócone";;
sweep)   sweep; echo "sweep wykonany";;

status)
  echo "noc: $NID   teraz: $(date +%H:%M)   projekt: $PROJECT"
  [ -f "$NIGHT_HOME/.armed" ] && echo "uzbrojenie: $(cat "$NIGHT_HOME/.armed")" || echo "uzbrojenie: BRAK"
  [ -f "$STOPF" ] && echo "STOP: włączony"
  echo "okno konta $PRIMARY: do $WIN_END_PRIMARY $( [ "$(date +%H%M)" \< "$WIN_END_PRIMARY" ] && echo '(otwarte)' || echo '(zamknięte)')"
  echo "okno pozostałych kont: do $WIN_END_OTHER $( [ "$(date +%H%M)" \< "$WIN_END_OTHER" ] && echo '(otwarte)' || echo '(zamknięte)')"
  echo "--- kolejka nocna ---"
  awk -F'\t' -v n="$(now)" '$6 ~ /^night:/ {s=$6; sub(/^night:/,"",s);
      st=$1; if(st=="claimed" && $8+0<n) st="claimed(wygasła)";
      printf "  %-16s %-16s prób:%s  %-20s %s\n", s, st, ($9==""?0:$9), ($7==""?"-":$7), $3}' "$Q"
  echo "--- zasoby zajęte teraz ---"
  r=$(active_resources "" | tr '\n' ' '); echo "  ${r:-brak}"
  echo "--- biegi tej nocy ---"
  [ -f "$RUNS/$NID.tsv" ] && awk -F'\t' '{printf "  %s  %-8s %-16s %s\n",substr($1,12,5),$3,$2,$4}' "$RUNS/$NID.tsv" || echo "  (żadnego)"
  ;;

morning)
  found=0
  for N in "$PREV_NID" "$NID"; do
    log="$RUNS/$N.tsv"; [ -f "$log" ] || continue
    claims=$(awk -F'\t' '$3=="claim"' "$log" | wc -l | tr -d ' ')
    [ "${claims:-0}" -eq 0 ] && continue
    found=1
    dones=$(awk -F'\t' '$3=="done"' "$log" | wc -l | tr -d ' ')
    fails=$(awk -F'\t' '$3=="fail"' "$log" | wc -l | tr -d ' ')
    b="$NIGHT_HOME/brief-$N.md"; [ -f "$b" ] || "$0" brief "$N" >/dev/null
    echo "NOC $N: zajete $claims, domkniete $dones, porazki $fails."
    echo "Brief: ${b#"$PROJECT"/}"
    echo "Otwarte zadania nocne, ktore przechodza dalej:"
    awk -F'\t' '$6 ~ /^night:/ && $1=="open" {s=$6; sub(/^night:/,"",s); printf "  %-16s prob:%s  %s\n", s, ($9==""?0:$9), $3}' "$Q"
    echo "Zweryfikuj dysk: find $KDIR $ODIR $REL_HOME -newermt \"$N 18:00\" -name '*.md' | head -30"
  done
  if [ "$found" = "0" ]; then
    if [ -f "$NIGHT_HOME/.armed" ]; then
      an=$(awk -F'[= ]' '{print $2}' "$NIGHT_HOME/.armed" 2>/dev/null)
      if [ "$an" = "$PREV_NID" ] || [ "$an" = "$NID" ]; then
        echo "MARTWY CZLOWIEK: noc $an byla uzbrojona, a nie odbyl sie ANI JEDEN bieg."
        echo "To defekt harmonogramu, nie spokojna noc. Diagnoza po kolei:"
        echo "  pmset -g assertions | grep -i preventuseridle   # macOS: czy maszyna nie zasnela"
        echo "  paseo status                                    # czy daemon harmonogramu zyje"
        echo "  paseo schedule ls; paseo schedule logs <id>      # czy harmonogram odpalil"
        exit 1
      fi
    fi
    echo "Noc nie byla uzbrojona i nic sie nie dzialo. Nic do zebrania."
  fi
  ;;

brief)
  n="${2:-}"
  [ -z "$n" ] && n=$(ls -1 "$RUNS" 2>/dev/null | sed 's/\.tsv$//' | sort | tail -1)
  [ -n "$n" ] || { echo "brak jakichkolwiek biegów"; exit 2; }
  out="$NIGHT_HOME/brief-$n.md"; log="$RUNS/$n.tsv"
  {
    echo "# Brief nocny — noc $n"; echo
    echo "*Wygenerowane $(date '+%Y-%m-%d %H:%M') przez \`night-run.sh brief\`. Liczby z logu biegów i z dysku, nie z pamięci.*"; echo
    claims=$(awk -F'\t' '$3=="claim"' "$log" 2>/dev/null | wc -l | tr -d ' ')
    dones=$(awk -F'\t' '$3=="done"'  "$log" 2>/dev/null | wc -l | tr -d ' ')
    fails=$(awk -F'\t' '$3=="fail"'  "$log" 2>/dev/null | wc -l | tr -d ' ')
    armed=$(awk -F'\t' '$3=="armed"' "$log" 2>/dev/null | wc -l | tr -d ' ')
    echo "## Wynik w jednej linii"; echo
    echo "Zajętych zadań: **$claims**, domkniętych: **$dones**, porażek: **$fails**, uzbrojenie zapisane: $armed."; echo
    if [ "$claims" -eq 0 ]; then
      echo "> [!warning] MARTWY CZŁOWIEK: noc była uzbrojona, a nie odbył się ani jeden bieg."
      echo "> Sprawdź sen maszyny, daemon harmonogramu i logi harmonogramu."; echo
    fi
    echo "## Zadania"; echo
    echo "| Zadanie | Konto | Status | Start | Koniec | Minut | Artefakty |"
    echo "|---|---|---|---|---|---|---|"
    awk -F'\t' '$3=="claim"{start[$2]=$1; acct[$2]=$4} $3=="done"{end[$2]=$1; st[$2]="done"} $3=="fail"{end[$2]=$1; st[$2]="fail"}
      END{ for (s in start) printf "%s\t%s\t%s\t%s\t%s\n", s, (st[s]==""?"przerwane":st[s]), start[s], (end[s]==""?"-":end[s]), acct[s] }' "$log" 2>/dev/null |
    while IFS=$'\t' read -r s stt a b acct; do
      mins="-"; [ "$b" != "-" ] && mins=$(mins_between "$a" "$b")
      arts=$(awk -F'\t' -v s="night:$s" '$6==s{print $10}' "$Q" | head -1)
      k=$(echo "$acct" | sed 's/.*konto=\([^ ]*\).*/\1/')
      printf '| %s | %s | %s | %s | %s | %s | %s |\n' "$s" "${k:--}" "$stt" "${a:11:5}" "$( [ "$b" = "-" ] && echo "-" || echo "${b:11:5}")" "$mins" "${arts:--}"
    done
    echo; echo "## Raporty z biegów"; echo
    if [ -d "$REPORTS/$n" ] && [ -n "$(ls -A "$REPORTS/$n" 2>/dev/null)" ]; then
      for f in "$REPORTS/$n"/*.md; do
        echo "### $(basename "$f" .md)  ·  ${f#"$PROJECT"/}"; echo
        sed 's/^\(#\{1,\}\)/###\1/' "$f"; echo
      done
    else
      echo "Brak raportów na dysku."; echo
    fi
    echo "## Do decyzji"; echo
    dec=""
    if [ -d "$REPORTS/$n" ]; then
      for f in "$REPORTS/$n"/*.md; do
        [ -e "$f" ] || continue
        body=$(awk '/^## Decyzja/{on=1;next} on && /^## /{on=0} on' "$f" | sed '/^[[:space:]]*$/d')
        first=$(echo "$body" | head -1 | tr 'A-Z' 'a-z' | tr -d ' .')
        case "$first" in ""|"brak"|"niema"|"none") continue;; esac
        dec="tak"; echo "**$(basename "$f" .md)**"; echo; echo "$body"; echo
      done
    fi
    [ -z "$dec" ] && echo "Brak. Nic nie czeka na Twoje słowo."
    echo; echo "## Pełny log biegów"; echo '```'
    cat "$log" 2>/dev/null; echo '```'
  } > "$out"
  echo "$out"
  ;;

*) sed -n '/^# Użycie:/,/^$/p' "$0" | sed 's/^# \{0,1\}//';;
esac
