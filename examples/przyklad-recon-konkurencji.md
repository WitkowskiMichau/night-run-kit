# Recon trzech konkurentów: co publikują i czym wygrywają w wyszukiwaniu
RESOURCES: api:web knowledge/market

## Po co to jest
Trzy firmy powtarzają się w odpowiedziach silników AI na nasze frazy, a nie wiemy, na czym
stoi ich przewaga. Bez tego planowanie treści na kolejny miesiąc jest zgadywaniem.

## Dane wejściowe
- lista firm: `knowledge/market/konkurenci.md`, sekcja „do reconu"
- frazy, na których wypadają: `knowledge/market/frazy.md`
- zakres: dokładnie 3 firmy, po maksymalnie 8 podstron każda

## Krok po kroku
1. Dla każdej z 3 firm pobierz stronę główną i mapę strony.
2. Wypisz do 8 podstron, które odpowiadają na frazy z `frazy.md`. Nie więcej.
3. Dla każdej podstrony zanotuj: tytuł, typ treści, jedno zdanie o tezie, datę publikacji jeśli jest.
4. Zbuduj tabelę porównawczą: firma × typ treści × liczba stron × najświeższa data.
5. Napisz sekcję „czym wygrywają", maksymalnie 5 punktów, każdy z linkiem do konkretnej strony.
6. Zapisz plik i dopiero potem domykaj zadanie.

## Definicja skończenia
- `knowledge/market/recon-konkurenci-<data>.md` — tabela porównawcza + sekcja „czym wygrywają" + lista źródeł z URL-ami
- `.night/reports/<noc>/recon-konkurencji.md` — raport z biegu w układzie z ograniczeń Z7b

## Limity
- czas: 60 minut
- koszt zewnętrzny: maksymalnie 30 pobrań stron, bez płatnych API
- czego nie ruszać: `knowledge/market/konkurenci.md` (tylko odczyt), niczego poza `knowledge/market/`

## Czego NIE robić w tym zadaniu
- nie pisać na tej podstawie draftu artykułu, to osobne zadanie
- nie rozszerzać listy firm poza te 3, nawet gdy po drodze wyjdzie czwarta
- nie oceniać naszych treści, tu chodzi wyłącznie o rozpoznanie cudzych
