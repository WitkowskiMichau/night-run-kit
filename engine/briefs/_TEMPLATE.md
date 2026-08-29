# <tytuł zadania jednym zdaniem>
RESOURCES: <zasób> <zasób>

Linia RESOURCES jest obowiązkowa. Wypisz każdą bazę, każde API i każdy katalog, do którego
to zadanie pisze. Nazwy umowne, ale spójne między briefami: `db:crm`, `api:scraper`,
`knowledge/sales`, `tracker:okr`. Dwa zadania z tym samym zasobem pójdą szeregowo.

## Po co to jest
Jedno-dwa zdania: co się zmieni, gdy to zadanie się uda. Bez tego worker nie odróżni
rzeczy ważnej od ozdobnej i zoptymalizuje nie to co trzeba.

## Dane wejściowe
Ścieżki do plików, komendy do odczytu, zakres liczbowy (ile pozycji, jaki okres, jaki próg).

## Krok po kroku
1. <komenda>
2. <komenda>
3. <komenda>

Komendy, nie intencje. „Zresearchuj firmy" nie jest krokiem. „Dla każdej z 12 firm z pliku X
odpal Y i zapisz Z" jest.

## Definicja skończenia
Sekcja obowiązkowa. Wypisz pliki, które MUSZĄ powstać, ze ścieżkami. To jest to,
co sprawdzi `night-run.sh done` i czego nie da się obejść deklaracją „zrobione".

- `<ścieżka/do/pliku.md>` — co ma w środku
- `<ścieżka/do/drugiego.csv>` — ile wierszy minimum

## Limity
- czas: <ile minut na całość>
- koszt zewnętrzny: <ile wywołań płatnego API, sufit twardy>
- czego nie ruszać: <pliki, katalogi, gałęzie>

## Czego NIE robić w tym zadaniu
Wypisz pokusy, które widzisz z góry: rozszerzenie zakresu, poprawianie sąsiednich plików,
„przy okazji" refaktor. Worker bez tej sekcji potraktuje sąsiedztwo jako zaproszenie.
