#!/bin/bash
# Is the result luck? Repeat the whole run on 20 other data sets and keep one line per set.
set -euo pipefail
cd "$(dirname "$0")/.."
export RECON_DB=data/stability.duckdb
echo "data_set,bank_lines,matched_lines,wrong_lines,match_rate,wrong_rate,shortcut_match_rate,shortcut_wrong_rate" > results/stability.csv
for seed in $(seq 101 120); do
    rm -f "$RECON_DB"*
    RECON_SEED=$seed python ingest/generate.py >/dev/null
    dbt build --profiles-dir . --exclude-resource-type test >/dev/null
    python -c "
import duckdb
print($seed, *duckdb.connect('$RECON_DB', read_only=True).execute('''
    select h.bank_lines, h.matched_lines, h.wrong_lines, h.match_rate, h.wrong_rate, b.match_rate, b.wrong_rate
    from headline as h cross join baseline_amount_and_date as b''').fetchone(), sep=',')" >> results/stability.csv
done
rm -f "$RECON_DB"*
