# <one-sentence task title>
RESOURCES: <resource> <resource>

The `RESOURCES` line is mandatory. List every database, API, and directory this task writes to. Names are conventional but must be consistent across briefs: `db:crm`, `api:scraper`, `knowledge/sales`, `tracker:okr`. Tasks sharing a resource run serially.

## Why this matters
In one or two sentences, say what changes if this task succeeds. Without this, a worker cannot distinguish valuable work from decoration and will optimize the wrong thing.

## Inputs
File paths, read commands, and numerical scope (number of items, time period, threshold).

## Step by step
1. <komenda>
2. <komenda>
3. <komenda>

Commands, not intentions. “Research companies” is not a step. “For each of the 12 companies in file X, run Y and save Z” is.

## Definition of done
Mandatory section. List the files that MUST be created, with paths. This is what `night-run.sh done` verifies and what a claim of “done” cannot bypass.

- `<path/to/file.md>` — required content
- `<path/to/another.csv>` — minimum row count

## Limits
- time: <total minutes>
- external cost: <paid API-call ceiling, hard limit>
- do not touch: <files, directories, branches>

## Do NOT do this task
List foreseeable temptations: expanding scope, fixing adjacent files, or opportunistic refactoring. Without this section, a worker treats proximity as an invitation.
