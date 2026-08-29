# night-run-kit — an AI night shift that leaves files, not promises

A local, file-backed queue engine for autonomous tasks run by fresh Paseo workers. It will not allow `done` until a non-empty artifact exists on disk. Reference test: `codex-main/gpt-5.6-terra`, `medium`, `auto-review`.

Install with one command:

```bash
bash install.sh /path/to/repository
```

## The problem it solves

An agent left with a list of overnight tasks tends to fail in three predictable ways:

1. **It delegates.** It starts subagents, finishes its own turn before they return, and reports success: a large token bill and no files.
2. **It forgets the rules.** Context compaction weakens soft instructions much more than hard constraints; after a few hours, the agent remembers the task but not the boundaries.
3. **It declares itself done.** A `done` status is a model claim, not evidence.

This kit moves all three controls from the prompt to disk. Exclusivity is an atomic directory lock. Constraints are a pinned file appended to every task and re-read before every write. Completion is a `done` command that refuses to close a task unless its declared files exist and are non-empty.

## What you get

```
.night/                    # engine, configuration, and state in one directory
  night-run.sh             # queue engine: claim / renew / done / fail / status / morning / brief
  gates.py                 # evidence-based acceptance gates
  config.sh                # accounts, result directories, and limits
  constraints.md           # pinned worker constraints appended to every task
  queue.tsv                # the task store; no database server required
  briefs/                  # one task brief per item, plus _TEMPLATE.md
  runs/, reports/          # execution trail and morning brief
  gates/templates/         # arming gate template
.codex/skills/night-run/   # skill: SKILL.md + worker-prompt.md
```

The queue is a TSV file protected by a short-lived directory lock, not a database service. Its state survives restarts, session crashes, and terminal closure.

## Requirements

| Requirement | Why | Without it |
|---|---|---|
| `bash`, `python3`, `awk` | engine, portable dates, gates | it will not start |
| Paseo with Codex access | overnight worker and scheduler | no fresh worker |
| Paseo scheduler | restarts a worker every 40 minutes | one run, then silence after a crash |
| `auto-review` | eligible approvals do not block workers | the night stops at the first approval |
| Sleep prevention | a scheduler needs a live machine | no runs |
| Power and an open lid | required by the above on laptops | the machine still sleeps |
| One or more workers | parallelism for disjoint resources | one worker runs serially |
| Knowledge and output directories | a place for useful work to land | artifacts end up only in execution traces |

Prevent sleep with macOS `caffeinate -dimsu -t 36000 &` or Caffeine. On Linux use `systemd-inhibit --what=idle:sleep --why="night-run" sleep 10h &`.

## Configure three things before the first night

1. **`.night/config.sh`**: worker names (`NIGHT_ACCOUNTS`), the primary account and its conservative cutoff (`NIGHT_WIN_END_PRIMARY`), plus knowledge and output directories.
2. **Section Z4 of `.night/constraints.md`**: actions agents must never take in your repository. The default is conservative—no messages, publishing, `git push`, or secret access—but it does not know your tools.
3. **Briefs**: a task without a brief cannot enter the queue. A brief contains ordered commands and a `Definition of done` listing the files that must exist. See `.night/examples/`.

## Overnight eligibility test

All four conditions must be true:

1. There is no decision the agent would have to guess.
2. The work needs no human click: login, dashboard, secret, or approval.
3. It is an allowed class: research, reconnaissance, synthesis, drafts that will not be sent, tested tooling, tracker updates from existing data, or database hygiene.
4. Its result can be verified as a file on disk.

If a task fails this test, doing it overnight costs more than doing it in the morning.

## Typical cycle

```bash
# evening
cp .night/briefs/_TEMPLATE.md .night/briefs/recon.md && $EDITOR .night/briefs/recon.md
bash .night/night-run.sh add recon "Recon three competitors"
bash .night/night-run.sh status
python3 .night/gates.py new night-run && python3 .night/gates.py check night-run
# schedules: see SKILL.md section A4 (Paseo)
bash .night/night-run.sh armed 2

# morning
bash .night/night-run.sh morning
```

If arming was recorded but no run occurred, `morning` prints `DEAD NIGHT` and exits with code 1. That is a scheduling defect, not a quiet night, and the kit deliberately does not hide it.

## Read in this order

1. `README.md`—requirements and daily cycle.
2. `.codex/skills/night-run/SKILL.md`—the complete operating procedure: qualification, briefs, schedules, morning, and failures.
3. `.night/constraints.md`—the rules that actually constrain a worker overnight.
4. The header of `.night/night-run.sh`—the three locks and queue columns.

## Smoke-test result

On 29 August 2026, Paseo launched a fresh `gpt-5.6-terra` worker using `medium` and `auto-review`. The run took 2 minutes 13 seconds, completed `claim -> renew -> done`, released its resource, and saved two non-empty artifacts: a durable note (6,758 B) and a run report (1,047 B, including `## Decision`). No approvals were pending and no paid external calls were made.

## License and origin

The kit was extracted from a private configuration and scrubbed of its content: account names, directories, constraints, and briefs are placeholders. Licensed under Apache-2.0.
