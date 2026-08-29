# config.sh — jedyne miejsce, w którym zestaw trzeba dopasować do siebie.
# Wczytywany przez night-run.sh. Wszystko da się nadpisać zmienną środowiskową.

# --- Konta modelu ------------------------------------------------------------
# Nazwy workerów. Jedno konto działa: zostaw samo "primary". Dodawaj workerów
# tylko wtedy, gdy zadania mają rozłączne zasoby.
NIGHT_ACCOUNTS="${NIGHT_ACCOUNTS:-primary secondary}"

# Konto, którego poranna sesja jest chroniona. Cutoff jest konserwatywny i
# celowo niezależny od sposobu, w jaki provider liczy limity.
NIGHT_PRIMARY="${NIGHT_PRIMARY:-primary}"
NIGHT_WIN_END_PRIMARY="${NIGHT_WIN_END_PRIMARY:-0230}"

# Godzina, o której kończą pracę pozostałe konta (HHMM, bez dwukropka).
NIGHT_WIN_END_OTHER="${NIGHT_WIN_END_OTHER:-0630}"

# --- Gdzie ląduje wynik ------------------------------------------------------
# Trzy różne miejsca, bo trzy różne rzeczy. Ścieżki względne wobec katalogu projektu.
NIGHT_KNOWLEDGE_DIR="${NIGHT_KNOWLEDGE_DIR:-knowledge}"   # wiedza trwała, realny produkt nocy
NIGHT_OUTPUT_DIR="${NIGHT_OUTPUT_DIR:-output}"            # deliverable do wyjęcia raz
# ślad przebiegu zostaje w NIGHT_HOME/reports, nie zaśmieca powyższych

# --- Limity ------------------------------------------------------------------
NIGHT_LEASE_MIN="${NIGHT_LEASE_MIN:-90}"      # dzierżawa zadania w minutach
NIGHT_MAX_RUNS="${NIGHT_MAX_RUNS:-24}"        # sufit zajęć na noc dla wszystkich kont razem
NIGHT_MAX_ATTEMPTS="${NIGHT_MAX_ATTEMPTS:-3}" # po tylu porażkach zadanie wypada z kolejki
NIGHT_TX_WAIT="${NIGHT_TX_WAIT:-10}"          # sekundy czekania na transakcję wyboru zadania
