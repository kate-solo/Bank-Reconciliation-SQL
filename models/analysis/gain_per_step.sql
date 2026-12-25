-- What does each step add, and what does it cost in wrong matches?
select
    step,
    rule,
    count(*) as lines_matched,
    count(*) filter (where verdict = 'matched, wrong') as lines_wrong,
    count(*) / (select count(*) from {{ ref('line_check') }}) as share_of_statement,
    sum(count(*)) over (order by step, rule) / (select count(*) from {{ ref('line_check') }}) as running_share
from {{ ref('line_check') }}
where step is not null
group by step, rule
