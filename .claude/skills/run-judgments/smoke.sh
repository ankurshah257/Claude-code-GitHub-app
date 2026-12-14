#!/usr/bin/env bash
# Smoke-drive the judgments CLI against the live open S3 corpus.
#
#   .claude/skills/run-judgments/smoke.sh            # ~30 s: tests + small scan + small digest
#   SINCE=2026-11-01 BOMBAY=1 .claude/skills/run-judgments/smoke.sh   # also the Bombay digest (~25 s more)
#   ESTIMATE=1 .claude/skills/run-judgments/smoke.sh # also `summarize --estimate` (~4.5 min, spends nothing)
#
# Never calls `summarize` without --estimate, so it cannot spend money.
# Writes only to $WORK (default /tmp/judgments-smoke); never to ./judgments.db.
set -euo pipefail

cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
PY=${PY:-/tmp/venv/bin/python}
WORK=${WORK:-/tmp/judgments-smoke}
SINCE=${SINCE:-2026-11-01}
mkdir -p "$WORK"
rm -f "$WORK"/scan.db "$WORK"/digest.db

step() { printf '\n=== %s ===\n' "$*"; }
J() { "$PY" -m judgments "$@"; }

step "unit tests (no network)"
"$PY" -m unittest discover -s tests 2>&1 | tail -3

step "scan supreme 2024, 5 judgments (fetches 5 PDFs)"
J --db "$WORK/scan.db" scan supreme --from 2024 --to 2024 --limit 5
J --db "$WORK/scan.db" civil --limit 5
J --db "$WORK/scan.db" civil --csv --limit 3 > "$WORK/civil.csv"
test "$(wc -l < "$WORK/civil.csv")" -ge 2 || { echo "FAIL: civil.csv empty"; exit 1; }
J --db "$WORK/scan.db" review

courts=supreme
[ "${BOMBAY:-0}" = 1 ] && courts=both
step "digest since $SINCE, court=$courts"
J --db "$WORK/digest.db" digest --since "$SINCE" --court "$courts"
J --db "$WORK/digest.db" acts
J --db "$WORK/digest.db" import-holdings data/holdings.csv
J --db "$WORK/digest.db" export-holdings "$WORK/holdings.csv"

if [ "${ESTIMATE:-0}" = 1 ]; then
  step "summarize --estimate (prices only, spends nothing)"
  J --db "$WORK/digest.db" summarize --estimate
fi

step "OK - outputs in $WORK"
ls -la "$WORK"
