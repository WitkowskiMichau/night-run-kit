# config.sh — the only file that needs adapting for your environment.
# Loaded by night-run.sh. Every setting can be overridden with an environment variable.

# --- Model accounts -----------------------------------------------------------
# Worker names. One account works: leave only "primary". Add workers only when
# their tasks have disjoint resources.
NIGHT_ACCOUNTS="${NIGHT_ACCOUNTS:-primary secondary}"

# The account whose morning session is protected. The cutoff is deliberately
# conservative and independent of how a provider accounts for its limits.
NIGHT_PRIMARY="${NIGHT_PRIMARY:-primary}"
NIGHT_WIN_END_PRIMARY="${NIGHT_WIN_END_PRIMARY:-0230}"

# Time at which other accounts stop starting new work (HHMM, no colon).
NIGHT_WIN_END_OTHER="${NIGHT_WIN_END_OTHER:-0630}"

# --- Result locations ---------------------------------------------------------
# Three distinct locations for three distinct things. Paths are relative to the project directory.
NIGHT_KNOWLEDGE_DIR="${NIGHT_KNOWLEDGE_DIR:-knowledge}"  # durable knowledge: the real output of the night
NIGHT_OUTPUT_DIR="${NIGHT_OUTPUT_DIR:-output}"            # a one-off deliverable to use
# execution traces stay in NIGHT_HOME/reports, outside those directories

# --- Limits -------------------------------------------------------------------
NIGHT_LEASE_MIN="${NIGHT_LEASE_MIN:-90}"      # task lease in minutes
NIGHT_MAX_RUNS="${NIGHT_MAX_RUNS:-24}"        # total run ceiling for all accounts per night
NIGHT_MAX_ATTEMPTS="${NIGHT_MAX_ATTEMPTS:-3}" # a task leaves the queue after this many failed attempts
NIGHT_TX_WAIT="${NIGHT_TX_WAIT:-10}"          # seconds to wait for the task-selection transaction
