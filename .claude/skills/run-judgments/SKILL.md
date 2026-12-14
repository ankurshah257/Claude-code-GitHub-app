---
name: run-judgments
description: Run, smoke-test, or drive the Bombay HC / Supreme Court civil judgments scanner CLI (python -m judgments) - scan, build the act-wise digest, list civil judgments, estimate summarise cost, run the tests, or call the classifier directly.
---

# Run the judgments scanner

A Python command-line tool (`python -m judgments`) that reads the open S3
judgment datasets, classifies civil vs criminal, and stores results in SQLite.
There is no GUI or server: the agent path is **`smoke.sh`**, which drives the
real CLI against the live corpus, plus direct imports for internal changes.

Paths are relative to the repository root.

## Prerequisites

Python 3.11+ (3.13 verified) and outbound HTTPS to
`s3.ap-south-1.amazonaws.com` (anonymous, no credentials).

```bash
python3 -m venv /tmp/venv
/tmp/venv/bin/pip install -q -r requirements.txt
```

## Run (agent path)

```bash
.claude/skills/run-judgments/smoke.sh                  # ~10 s: tests, 5-judgment SC scan, SC digest
BOMBAY=1 .claude/skills/run-judgments/smoke.sh         # ~30 s: adds the Bombay digest across all 7 benches
ESTIMATE=1 .claude/skills/run-judgments/smoke.sh       # adds `summarize --estimate` (~4.5 min, spends nothing)
```

It runs `scan`, `civil` (text and `--csv`), `review`, `digest`, `acts`,
`import-holdings` and `export-holdings`, and exits non-zero on failure.
Outputs land in `/tmp/judgments-smoke/` (`scan.db`, `digest.db`, `civil.csv`,
`holdings.csv`). Env overrides: `PY` (interpreter, default `/tmp/venv/bin/python`),
`WORK` (output dir), `SINCE` (digest start date, default `2026-11-01`).

It never runs `summarize` without `--estimate`, so it cannot spend money.

Individual commands, all verified:

```bash
P="/tmp/venv/bin/python -m judgments --db /tmp/x.db"
$P scan supreme --from 2024 --to 2024 --limit 5
$P civil --limit 5
$P digest --since 2026-11-01            # both courts, ~25 s
$P acts
$P acts --act "Civil Procedure" --exact
$P summarize --estimate                 # ~4.5 min, prices only
```

## Direct invocation (most PRs touch these)

Classifier, act canonicalisation and headnote parsing are pure functions; no
network needed:

```bash
/tmp/venv/bin/python -c "
from judgments.classify import classify_high_court, classify_supreme_court
from judgments.acts import canonical
print(classify_high_court('Original','COMS').outcome)   # CIVIL
print(classify_high_court('Criminal','CRA').outcome)    # DISPUTED
print(canonical('Companies Act, 2013'))
print(classify_supreme_court('CIVIL APPELLATE JURISDICTION\nCivil Appeal No. 1 of 2024').outcome)"
```

## Test

```bash
/tmp/venv/bin/python -m unittest discover -s tests     # 111 tests, <1 s, no network
```

## Gotchas

- **Always pass `--db`.** The default is `./judgments.db` in the repo root
  (gitignored, but it accumulates).
- **`summarize --estimate` is slow even though it spends nothing**: it lists
  every Bombay bench's 2026 PDF partition first (~47k objects, ~4.5 min here).
- **`summarize` without `--estimate` calls the Anthropic API and may call the
  paid Indian Kanoon API.** Do not run it in a smoke test. Above 200
  judgments it refuses without `--yes`.
- **A narrow `--since` gives tiny numbers, which is correct.** From
  2026-11-01 the digest had 7 Bombay + 1 SC judgment; the README's 40k-scale
  figures are for `--since 2026-01-01`.
- **`import-holdings` reports `Restored 0` on a small digest.** It only fills
  rows already in the database, so holdings for uids outside your window are
  skipped. That is not a failure.
- **`digest` on Bombay downloads every bench's Parquet regardless of
  `--since`**; the date filter is applied after reading. Expect ~20 s even for
  a one-week window.
- **The SC scan fetches one PDF per judgment.** Always cap it with `--limit`
  or `--index-only`.
- **`.github/workflows/weekly-digest.yml` is manual-only by design** and
  spends money; do not add a schedule.

## Troubleshooting

- `ModuleNotFoundError: No module named 'pyarrow'` with system `python3`:
  dependencies are not installed system-wide. Use the venv above.
