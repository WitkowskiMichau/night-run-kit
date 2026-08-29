# night-run-kit — nocna zmiana AI, która zostawia pliki zamiast obietnic

Lokalny silnik kolejki dla autonomicznych zadań wykonywanych przez świeże workery Paseo.
Zamiast ufać statusowi agenta, wymaga niepustego artefaktu na dysku zanim dopuści `done`.
Test referencyjny: `codex-main/gpt-5.6-terra`, `medium`, `auto-review`.

Instalacja jedną komendą:

```bash
bash install.sh /sciezka/do/repo
```

## Problem, który to rozwiązuje

Agent zostawiony na noc z listą zadań w prompcie robi trzy rzeczy źle, wszystkie przewidywalne:

1. **Deleguje.** Odpala własne subagenty, kończy turę przed ich wynikiem i raportuje sukces. Efekt: sto kilkadziesiąt tysięcy tokenów, zero plików.
2. **Zapomina reguły.** Kompaktowanie kontekstu kasuje reguły miękkie znacznie mocniej niż twarde, więc po trzech godzinach agent pamięta zadanie, ale nie pamięta zakazów.
3. **Uznaje się za skończonego.** Status „done" jest deklaracją modelu, nie faktem z dysku.

Zestaw przenosi te trzy rzeczy z promptu na dysk. Wyłączność to atomowa blokada katalogiem.
Ograniczenia to plik pinowany, doklejany do każdego zadania i wczytywany ponownie przed każdym zapisem.
Domknięcie to `done`, które sprawdza, czy zadeklarowane pliki istnieją i nie są puste, i odmawia, gdy ich nie ma.

## Co dostajesz

```
.night/                    <- jeden katalog ze wszystkim: silnik, konfiguracja, stan
  night-run.sh             silnik kolejki: claim / renew / done / fail / status / morning / brief
  gates.py                 bramki akceptacyjne z dowodem z komendy zamiast ptaszka
  config.sh                jedyne miejsce do dopasowania: konta, katalogi wyniku, limity
  constraints.md           plik pinowany z zakazami, doklejany do każdego zadania
  queue.tsv                kolejka zadań (to jest cała „baza", nic więcej nie trzeba stawiać)
  briefs/                  kontekst per zadanie, z szablonem _TEMPLATE.md
  runs/, reports/          ślad przebiegów, brief poranny
  gates/templates/         szablon bramek uzbrojenia
.codex/skills/night-run/   skill: SKILL.md + worker-prompt.md
```

Kolejka to plik TSV pod krótką blokadą katalogiem, nie serwer bazy. Nie ma czego stawiać ani utrzymywać,
a stan przeżywa restart maszyny, pad sesji i zamknięcie terminala.

## Warunki, żeby to działało

| Warunek | Po co | Bez tego |
|---|---|---|
| `bash`, `python3`, `awk` | silnik, daty przenośne, bramki | nie wystartuje |
| Paseo z dostępem do Codex | worker nocny i harmonogram | nie ma czym uruchomić świeżych workerów |
| Harmonogram Paseo | podnoszenie workera co 40 minut | jeden bieg i cisza po pierwszym padzie |
| `auto-review` | kwalifikujące się zgody nie blokują workera | zawiesza się na pierwszym pytaniu i noc przepada |
| Blokada usypiania maszyny | harmonogram musi mieć na czym odpalić | zero biegów, najczęstsza przyczyna martwej nocy |
| Zasilanie, klapa otwarta | jak wyżej | zamknięta klapa usypia mimo blokady |
| Jeden lub więcej workerów | równoległość tylko dla rozłącznych zasobów | jeden worker działa szeregowo |
| Katalog wiedzy i katalog output | wynik nocy ma gdzie wylądować | agent zapisze wszystko w śladzie przebiegu i rano nie ma produktu |

Blokada snu: macOS `caffeinate -dimsu -t 36000 &` albo aplikacja Caffeine.
Linux: `systemd-inhibit --what=idle:sleep --why="night-run" sleep 10h &`.

## Trzy rzeczy do ustawienia przed pierwszą nocą

1. **`.night/config.sh`** — nazwy workerów (`NIGHT_ACCOUNTS`), konto główne i konserwatywny
   cutoff dla nowych zadań (`NIGHT_WIN_END_PRIMARY`), katalog wiedzy i katalog output.
2. **`.night/constraints.md`, sekcja Z4** — czego agentowi nie wolno w Twoim repo. Domyślna lista
   jest ostrożna (zero wysyłki do ludzi, zero publikacji, zero `git push`, zero sekretów), ale nie zna
   Twoich narzędzi. To jedyny plik, którego agent nie może zignorować, więc opłaca się go rozbudować.
3. **Briefy.** Zadanie bez briefu nie wejdzie do kolejki, i to jest celowe. Brief to lista komend
   w kolejności plus sekcja „Definicja skończenia" wypisująca pliki, które muszą powstać.
   Przykład kompletnego briefu: `.night/examples/`.

## Test kwalifikacji: co wolno zostawić na noc

Wszystkie cztery muszą być spełnione:

1. Nie ma rozstrzygnięcia, które agent musiałby zgadnąć.
2. Nie wymaga kliknięcia człowieka (logowanie, panel, sekret, zgoda).
3. Klasa dozwolona: research, recon, synteza, drafty bez wysyłki, narzędzia z testami,
   uzupełnianie trackerów z danych, które już są, higiena baz.
4. Wynik da się zweryfikować plikiem na dysku.

Zadanie, które nie przechodzi tego testu, zrobione nocą kosztuje więcej niż zrobione rano.

## Cykl w praktyce

```bash
# wieczorem
cp .night/briefs/_TEMPLATE.md .night/briefs/recon.md && $EDITOR .night/briefs/recon.md
bash .night/night-run.sh add recon "Recon trzech konkurentów"
bash .night/night-run.sh status
python3 .night/gates.py new night-run && python3 .night/gates.py check night-run
# harmonogramy: SKILL.md sekcja A4 (Paseo)
bash .night/night-run.sh armed 2

# rano
bash .night/night-run.sh morning
```

Zero biegów przy zapisanym uzbrojeniu = `morning` mówi „MARTWY CZŁOWIEK" i wychodzi z kodem 1.
To defekt harmonogramu, nie spokojna noc, i zestaw celowo nie pozwala tego przemilczeć.

## Jak to czytać po kolei

1. `README.md` (ten plik) — warunki i cykl.
2. `.codex/skills/night-run/SKILL.md` — pełna procedura: kwalifikacja, briefy, harmonogramy, poranek, awarie.
3. `.night/constraints.md` — to, co realnie ogranicza agenta w nocy.
4. `.night/night-run.sh`, nagłówek — mechanika trzech zamków i kolumny kolejki.

## Wynik smoke testu

29 sierpnia 2026 Paseo uruchomiło świeżego workera `gpt-5.6-terra` z `medium` i `auto-review`.
Przebieg trwał 2 min 13 s, wykonał `claim -> renew -> done`, zwolnił zasób i zapisał dwa niepuste
artefakty: notatkę trwałą (6758 B) oraz raport biegu (1047 B, z `## Decyzja`). Nie było oczekujących
zgód ani płatnych wywołań zewnętrznych.

## Licencja i pochodzenie

Zestaw wyjęty z prywatnej konfiguracji i oczyszczony z jej treści: nazwy kont, katalogi, zakazy
i briefy są tu placeholderami. Licencja: Apache-2.0.
