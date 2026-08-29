---
name: night-run
description: >
  Nocna zmiana AI: uzbraja kolejkę zadań wykonywalnych bez człowieka, odpala je harmonogramem
  (świeży agent na bieg, jedno zadanie na bieg, blokada z dzierżawą), pilnuje domknięcia
  z weryfikacją plików na dysku i rano scala raporty w jeden brief z jedną decyzją.
  Trigger: "uzbrój noc", "arm", "zadania nocne", "co zrobiła noc", "brief nocny", "night run", "rozbrój noc".
---

> [!important] Trzy rzeczy, których ten skill nie robi z modelu, tylko z dysku
> 1. **Wyłączność** — atomowa blokada katalogiem z dzierżawą, nie zdanie w prompcie.
> 2. **Domknięcie** — `done` odmawia, gdy zadeklarowanego pliku nie ma. Status „completed" bez artefaktu to błąd, dla którego ten silnik powstał.
> 3. **Ograniczenia** — plik pinowany `.night/constraints.md`, wczytywany ponownie przy każdym zapisie, bo kompaktowanie kontekstu kasuje reguły miękkie wielokrotnie mocniej niż twarde.

# /night-run — nocna zmiana przez harmonogramy

*Wersja 1.0 (port przenośny) — zestaw `night-run-kit`*

Cel: praca, która nie wymaga kliknięcia ani decyzji człowieka, leci od chwili, gdy on kończy dzień, do rana, na wszystkich dostępnych kontach naraz, a o poranku zostaje jeden brief i pełne okno tokenów na jego pracę.

## Architektura w pięciu zdaniach

1. **Kolejka** to `.night/queue.tsv`, jeden magazyn zadań, kolumny opisane w nagłówku `night-run.sh`.
2. **Kontekst zadania** leży w `.night/briefs/<slug>.md`, bo worker bez sesji musi wykonać zadanie bez zgadywania.
3. **Harmonogramy** (po jednym na konto) startują w chwili uzbrojenia i pracują RÓWNOLEGLE, każdy na innym uwierzytelnieniu; cadence co 40 minut podnosi workera, który zginął.
4. **Silnik** `.night/night-run.sh` trzyma transakcję wyboru zadania, dzierżawę zadania i zasobu, liczbę prób, log biegów i weryfikację artefaktów.
5. **Rano** `night-run.sh morning` scala ślady biegów w `.night/brief-<noc>.md`; poranna sesja czyta go i decyduje, nie odtwarza nocy z pamięci.

## Gdzie ląduje wynik nocy (twarde)

Trzy różne miejsca, bo trzy różne rzeczy. Ścieżki ustawia `.night/config.sh`.

| Co powstało | Gdzie ląduje | Dla kogo |
|---|---|---|
| Wiedza trwała: fakty, wnioski z reconu, stan rzeczy | katalog wiedzy (`NIGHT_KNOWLEDGE_DIR`), z nagłówkiem i cytatami | człowiek, na stałe. To jest realny produkt nocy |
| Deliverable do wyjęcia: draft, artykuł, PDF, CSV | katalog output (`NIGHT_OUTPUT_DIR`) | człowiek, do użycia raz |
| Ślad przebiegu: raport z biegu, scalony brief, log | `.night/` | maszyna i poranna sesja |

Raport z przebiegu nocnego nie jest deliverable, więc nie zaśmieca katalogu output. Noc, która zostawia tylko ślad w `.night/` i nic w katalogu wiedzy, nie wyprodukowała wiedzy, tylko pracę.

## Podział pracy: co robi człowiek, co robi asystent

Właściciel repo ma dwie rzeczy do zrobienia w całym cyklu: powiedzieć „uzbrój noc", co znaczy „na dziś skończyłem, od tej minuty pracuj", i zablokować usypianie maszyny przed snem. Reszta należy do asystenta, łącznie z wyborem zadań, briefami, promptem workera, założeniem harmonogramu i porannym raportem.

| Moment | On | Asystent |
|---|---|---|
| Wieczór, start | mówi „uzbrój noc" | wybieram kandydatów testem kwalifikacji, pokazuję listę: zadanie, co wyprodukuje, gdzie wyląduje, koszt zewnętrzny |
| Wieczór, bramka | jedno słowo: GO albo wykreśla pozycje | piszę briefy, wypełniam kolejkę, zakładam harmonogramy, przechodzę bramki |
| Wieczór, koniec | blokuje usypianie, zostawia maszynę na zasilaniu | weryfikuję asercję przeciw uśpieniu i okno tokenów, wypisuję jednym akapitem: co uzbrojone, ile zadań, do której godziny pracuje które konto |
| Noc | śpi | workery równolegle, po jednym zadaniu naraz, rozdzielone dzierżawą zasobu |
| Rano | pyta „co zrobiła noc" | zbieram, weryfikuję dysk, oddaję 5-8 linii i najwyżej jedną decyzję |

Prompt workera jest napisany raz i leży w `worker-prompt.md`. Człowiek go nie pisze i nie wkleja niczego do harmonogramu. Jedyne, co może chcieć zobaczyć, to lista zadań przed GO.

## Tryb A — `arm` (wieczorem, przy człowieku)

### A1. Zbierz kandydatów
Źródła: własna lista zadań, niedomknięte pozycje z briefu poprzedniej nocy, plan dnia.

**Test kwalifikacji nocnej — wszystkie cztery muszą być spełnione:**
1. Istnieje rozstrzygnięcie, którego agent musiałby zgadnąć? → NIE nocą.
2. Wymaga kliknięcia człowieka (logowanie, panel, sekret, zgoda)? → NIE nocą.
3. Klasa dozwolona nocą (Z4 pliku ograniczeń): research, recon, synteza, drafty bez wysyłki, narzędzia z testami, uzupełnianie trackerów z istniejących danych, higiena baz.
4. Wynik da się zweryfikować plikiem na dysku.

Kolejność w kolejce = priorytet: **domykanie rozpoczętego przed startowaniem nowego**, potem ciężkie i odblokowujące pipeline przed lekkimi. Nie przypisujesz zadań do godzin — worker bierze pierwsze kwalifikujące się.

### A2. Napisz brief per zadanie
`.night/briefs/<slug>.md`, i to jest jedyne miejsce, gdzie zadanie ma kontekst. Szablon: `.night/briefs/_TEMPLATE.md`. Obowiązkowe sekcje:

```markdown
# <tytuł>
RESOURCES: db:crm api:scraper        <- bez tej linii `add` odrzuci zadanie
## Po co to jest
## Dane wejściowe (ścieżki, komendy, zakres liczbowy)
## Krok po kroku (komendy do odpalenia, w kolejności)
## Definicja skończenia (co MUSI być na dysku)   <- bez tej sekcji `add` odrzuci zadanie
## Limity (koszt zewnętrzny z sufitem, czas, czego nie ruszać)
## Czego NIE robić w tym zadaniu
```

Twardo: każdy brief podaje **komendę**, nie intencję. „Zresearchuj firmy" nie jest briefem. Brief to lista wywołań w kolejności, z zakresem liczbowym i z tym, co ma stanąć na dysku.

### A3. Wstaw do kolejki
```bash
bash .night/night-run.sh add <slug> "<tytuł>"     # odmówi bez briefu, bez RESOURCES i bez definicji skończenia
bash .night/night-run.sh status
```

### A4. Uzbrój harmonogram, startujący NATYCHMIAST

„Uzbrój noc" znaczy „na dziś skończyłem", więc praca rusza od razu, o której by nie było, a nie o wpisanej na sztywno godzinie. Cadence służy tylko do restartu po śmierci sesji.

Zacznij od jednego workera. Drugi dodawaj wyłącznie wtedy, gdy masz zadania z rozłącznymi zasobami i niezależne uprawnienia do jego uruchomienia.

Wariant z Paseo (`paseo schedule create`):
```bash
P="$(pwd)"

paseo schedule create --name "noc-primary" --run-now \
  --cron "*/40 * * * *" --timezone Europe/Warsaw \
  --provider codex-main/gpt-5.6-terra --mode auto-review --thinking medium \
  --cwd "$P" --expires-in 10h \
  "$(sed 's/KONTO/primary/' "$P/.codex/skills/night-run/worker-prompt.md")"

bash .night/night-run.sh armed 2
```

`--run-now` odpala pierwszy bieg w chwili założenia. Kolejne co 40 minut podnoszą workera, który zginął (limit, błąd sieci, pad sesji); bieg, który zastaje swoje konto przy pracy, kończy się jednym wywołaniem komendy i nie kosztuje prawie nic.

**Dlaczego cutoff jest w silniku, a nie w harmonogramie:** harmonogram tylko podnosi świeże workery. `claim` odmawia nowych zadań po `NIGHT_WIN_END_PRIMARY` dla konta głównego i po `NIGHT_WIN_END_OTHER` dla pozostałych. Ustaw cutoffs konserwatywnie pod swój plan poranny; nie rekonstruujemy limitów providera z lokalnych transkryptów.

**Model:** `gpt-5.6-terra` z `medium` jest punktem startowym: wystarczająco mocny dla pracy wykonawczej bez kosztu modeli frontier.
**Tryb:** `auto-review` obsługuje kwalifikujące się zgody automatycznie. Nie używaj `full-access`, dopóki ograniczenia w `constraints.md` nie odzwierciedlają realnego repozytorium.

### A4b. Jak dwa workery nie wchodzą sobie w drogę

Wyłączność siedzi na poziomie zadania i zasobu. Trzy zamki, wszystkie na dysku:

1. **Transakcja wyboru zadania.** `claim` wchodzi pod krótką blokadę katalogiem (milisekundy), wybiera zadanie i zwalnia ją. Dwa równoległe `claim` nigdy nie dostaną tego samego zadania ani nie nadpiszą sobie kolejki.
2. **Jedno zadanie na konto.** Konto z żywą dzierżawą dostaje ZAJĘTE, dopóki nie domknie tego, co trzyma.
3. **Dzierżawa na zasobie.** Każdy brief deklaruje `RESOURCES:` i `claim` nie wyda zadania, którego zasób trzyma drugi worker. Gdy wszystkie wolne zadania są zablokowane zasobem, komenda zwraca ZABLOKOWANE i worker kończy turę.

Nazwy zasobów są umowne, ale muszą być spójne między briefami: `db:<nazwa>`, `api:<nazwa>`, ścieżka katalogu, nazwa trackera. Zadanie bez linii `RESOURCES:` nie wejdzie do kolejki.

**Kolejność zadań ma drugie znaczenie:** zadania dzielące ten sam zasób ustawiaj obok siebie świadomie, bo pójdą szeregowo. Zadania na różnych zasobach ustawiaj naprzemiennie, żeby oba konta miały co robić od pierwszej minuty.

### A5. Sprawdź, czy maszyna nie zaśnie
Sen maszyny to najczęstsza przyczyna nocy bez ani jednego biegu.

```bash
pmset -g assertions | grep -iE 'PreventUserIdleSystemSleep|PreventSystemSleep'   # macOS
```

Asercji brak → powiedz wprost jednym zdaniem, że blokada snu nie działa i noc się nie odbędzie, zanim uznasz uzbrojenie za zamknięte. Zapasowo na macOS: `nohup caffeinate -dimsu -t 36000 >/dev/null 2>&1 &`. Na Linuksie: `systemd-inhibit --what=idle:sleep --why="night-run" sleep 10h &`. Warunek fizyczny w obu wariantach: zasilanie podłączone, klapa otwarta.

### A6. Sprawdź cutoff
```bash
bash .night/night-run.sh status
```
Jeśli cutoff konta głównego jest zbyt późny dla porannej sesji, ustaw wcześniejszy `NIGHT_WIN_END_PRIMARY` w `.night/config.sh` przed uzbrojeniem.

### A7. Bramka wyjścia
```bash
python3 .night/gates.py new night-run
python3 .night/gates.py check night-run
```
Uzbrojenie bez zielonej bramki nie jest uzbrojeniem.

## Tryb B — worker (leci sam, nocą)

Prompt workera: `worker-prompt.md` obok tego pliku. Nie improwizuj jego treści przy tworzeniu harmonogramu, wklejaj plik.

Szkielet biegu: `claim` → (PUSTO/ZAJĘTE/ZABLOKOWANE/BUDŻET/STOP/POZA OKNEM = koniec tury bez pracy) → wykonanie z zapisem przyrostowym → raport → `done` z listą plików → następny `claim`.

## Tryb C — zbiórka (rano)

```bash
bash .night/night-run.sh morning
```

Komenda bierze noc POPRZEDNIĄ, nie dobę bieżącą (granica doby nocnej to 6:00). Sama scala brief, jeśli go jeszcze nie ma. Trzy wyjścia: noc pracowała, noc uzbrojona bez ani jednego biegu (kod wyjścia 1), noc nieuzbrojona.

Potem, w tej kolejności:
1. **Zweryfikuj dysk, nie log.** Komendę `find` wypisuje `morning`. Status `done` już to sprawdził, ale raport dla człowieka potwierdzasz oglądając pliki. Sprawdź przy okazji, czy wiedza trafiła do katalogu wiedzy, a nie została w śladzie przebiegu.
2. **Sprawdź martwego człowieka.** Zero biegów przy zapisanym uzbrojeniu = defekt harmonogramu, nie spokojna noc. Kolejność diagnozy: blokada snu, daemon harmonogramu, logi harmonogramu.
3. **Oddaj 5-8 linii, nie brief w całości**: co zrobione z liczbą, co padło i dlaczego, jedna decyzja z rekomendacją i defaultem. Ścieżki klikalne.
4. **Zaksięguj** w swoim dzienniku; niedokończone zadania zostają `open` i przechodzą do następnej nocy same.
5. **Rozbrój:** usuń harmonogramy, jeśli nie wygasły same. Blokadę snu zdejmuje człowiek.

## Tryb D — awarie

| Objaw | Komenda |
|---|---|
| Człowiek budzi się i chce to zatrzymać | `bash .night/night-run.sh stop` (kolejne biegi kończą się bez pracy), potem `resume` |
| Bieg padł, zadanie wisi `claimed` | dzierżawa (90 min) zwalnia je sama; ręcznie `night-run.sh sweep` |
| Blokada została po padzie | `night-run.sh release` |
| Zadanie pada trzeci raz | `attempts` = 3 wyklucza je z kolejki, zostaje na rano do diagnozy |
| Chcesz wymusić bieg poza oknem | `claim <konto> --force` (tylko do testu) |

## Czego ten skill NIE robi

- Nie wysyła niczego do ludzi i nie publikuje treści (Z4).
- Nie dopisuje sobie zadań w nocy. Kolejkę uzbraja sesja z człowiekiem.
- Nie odpala porannych rutyn wymagających jego obecności.
- Nie tyka konfiguracji Codex, hooków ani cudzych harmonogramów.

## Changelog

- **v1.0 — port przenośny** — wersja niezależna od konkretnego repozytorium: ścieżki i konta z `.night/config.sh`, kolejka we własnym pliku zamiast we współdzielonej liście zadań, daty liczone przenośnie (macOS i Linux), bramki bez zależności zewnętrznych (`gates.py`), wariant harmonogramu bez Paseo. Zachowana cała mechanika: transakcja wyboru zadania, dzierżawa zadania i zasobu, `done` z weryfikacją plików, plik ograniczeń pinowany, scalanie porannego briefu, wykrywanie nocy bez ani jednego biegu.
