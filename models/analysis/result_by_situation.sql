-- Which kinds of difference do the rules handle, and which do they leave to a person?
select
    situation,
    count(*) as bank_lines,
    count(*) filter (where verdict = 'matched, right') as matched_right,
    count(*) filter (where verdict = 'matched, wrong') as matched_wrong,
    count(*) filter (where verdict = 'left open, had an answer') as left_open_had_answer,
    count(*) filter (where verdict = 'left open, right') as left_open_right
from {{ ref('line_check') }}
group by situation
