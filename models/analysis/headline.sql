-- How much of the bank statement is matched without a person, and how often is the match wrong?
select
    count(*) as bank_lines,
    count(*) filter (where verdict like 'matched%') as matched_lines,
    count(*) filter (where verdict = 'matched, wrong') as wrong_lines,
    count(*) filter (where verdict = 'left open, had an answer') as missed_lines,
    count(*) filter (where verdict = 'left open, right') as rightly_open_lines,
    matched_lines / bank_lines as match_rate,
    wrong_lines / matched_lines as wrong_rate
from {{ ref('line_check') }}
