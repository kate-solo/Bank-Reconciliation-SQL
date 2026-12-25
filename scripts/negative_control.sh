#!/bin/bash
# 1. New error types must stay open. 2. Damaged data must make a test FAIL. 3. No matching rule may read the answer file.
set -uo pipefail
cd "$(dirname "$0")/.."
export RECON_DB=data/negative_control.duckdb
bad=0
run_case() { # name, SQL that damages the raw data, test, expected result
    rm -f "$RECON_DB"* target/run_results.json
    RECON_UNKNOWN=1 python ingest/generate.py >/dev/null
    python -c "import duckdb,sys; duckdb.connect('$RECON_DB').execute(sys.argv[1])" "$2"
    dbt build --profiles-dir . --vars '{unknown: true}' >/dev/null 2>&1
    got=$(python -c "
import json
r=[x['status'] for x in json.load(open('target/run_results.json'))['results'] if '.$3' in x['unique_id']]
print(r[0] if r else 'not run')")
    if [ "$got" = "$4" ]; then echo "ok   $1: $3 = $got"; else echo "BAD  $1: $3 = $got, expected $4"; bad=1; fi
}
run_case "300 errors of three unknown types" "select 1" unknown_errors_stay_open pass
run_case "answers shuffled among 500 lines" "update raw.right_answers as a set entry_id = s.other from (select line_id, lead(entry_id) over (order by line_id) as other
    from raw.right_answers where situation = 'none' order by line_id limit 500) as s where a.line_id = s.line_id" wrong_matches_stay_rare fail
run_case "ledger entries booked twice" "insert into raw.ledger_entries select * from raw.ledger_entries limit 200" unique_stg_ledger_entries_entry_id fail
if grep -rlE "right_answers" models/staging/*.sql models/matching models/marts; then echo "BAD  a rule reads the answer file"; bad=1; else echo "ok   no matching rule reads the answer file"; fi
rm -f "$RECON_DB"*
exit $bad
