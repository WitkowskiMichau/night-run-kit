# Gates: night-run (uzbrojenie nocnej zmiany)

Scope: wieczorne uzbrojenie kolejki i harmonogramu + poranne domknięcie briefu.
Kopia na dziś: `python3 .night/gates.py new night-run`, sprawdzenie: `python3 .night/gates.py check night-run`.
Odhaczony box bez `EVIDENCE` liczy się jako nieodhaczony.

- [ ] N1: kolejka nocna nie jest pusta
  CHECK: awk -F'\t' '$1=="open" && $6 ~ /^night:/' .night/queue.tsv | wc -l | tr -d ' '
  EXPECT: /^[1-9]/
  EVIDENCE: pending

- [ ] N2: każdy brief W KOLEJCE ma sekcję „Definicja skończenia" (inaczej nie da się zweryfikować dysku)
  CHECK: awk -F'\t' '$6 ~ /^night:/{s=$6;sub(/^night:/,"",s);print s}' .night/queue.tsv | while read -r s; do grep -q 'Definicja skończenia' ".night/briefs/$s.md" 2>/dev/null || echo "BRAK: $s"; done | wc -l | tr -d ' '
  EXPECT: /^0$/
  EVIDENCE: pending

- [ ] N2b: każde zadanie w kolejce ma zadeklarowane zasoby (bez tego dwa workery wejdą w ten sam plik albo bazę)
  CHECK: awk -F'\t' '$6 ~ /^night:/ && $11=="" {print "BRAK ZASOBOW: " $6}' .night/queue.tsv; echo ok
  EXPECT: /^ok/
  EVIDENCE: pending

- [ ] N2c: jeżeli uruchamiasz więcej niż jednego workera, ich pierwsze zadania stoją na rozłącznych zasobach
  EVIDENCE: pending

- [ ] N3: żadne zadanie nocne nie wymaga decyzji ani kliknięcia człowieka (test kwalifikacji przejrzany pozycja po pozycji)
  EVIDENCE: pending

- [ ] N4: harmonogram istnieje, startuje od razu, używa `auto-review` i wygasa nad ranem
  CHECK: paseo schedule ls 2>/dev/null | grep -c 'noc-'
  EXPECT: /^[1-9]/
  EVIDENCE: pending

- [ ] N4b: cutoff konta głównego jest ustawiony przed poranną sesją
  CHECK: grep '^NIGHT_WIN_END_PRIMARY=' .night/config.sh
  EXPECT: /NIGHT_WIN_END_PRIMARY/
  EVIDENCE: pending

- [ ] N5: maszyna nie zaśnie w nocy (bez tego harmonogram nie odpali ani razu)
  CHECK: pmset -g assertions 2>/dev/null | grep -c PreventUserIdleSystemSleep || true
  EXPECT: /^[1-9]/
  EVIDENCE: pending

- [ ] N6: uzbrojenie zapisane na dysk (bez tego rano nie wykryjesz nocy, która nie wystartowała)
  CHECK: cat .night/.armed
  EXPECT: /night=/
  EVIDENCE: pending

- [ ] N7: plik ograniczeń istnieje i zawiera zakaz delegacji oraz zakaz wysyłki do ludzi
  CHECK: grep -ci 'nie wolno ci użyć narzędzia agent\|wysyłka czegokolwiek do ludzi' .night/constraints.md
  EXPECT: /^[2-9]/
  EVIDENCE: pending

- [ ] N8: RANO — zbiórka odpalona, brief scalony i przeczytany, nie odtworzony z pamięci
  CHECK: bash .night/night-run.sh morning
  EXPECT: /NOC |MARTWY|nie byla uzbrojona/
  EVIDENCE: pending

- [ ] N9: RANO — artefakty potwierdzone na dysku, nie tylko statusem `done`
  EVIDENCE: pending

- [ ] N10: RANO — martwy człowiek sprawdzony: zero biegów przy zapisanym uzbrojeniu zgłoszone jako defekt, nie przemilczane
  EVIDENCE: pending
