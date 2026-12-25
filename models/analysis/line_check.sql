-- For every bank line: is the set of invoices the rules chose exactly the right one? Uses the answer file, which no matching model reads.
with chosen as (
    select line_id, coalesce(string_agg(entry_id, '+' order by entry_id), 'reversal pair') as answer from {{ ref('fct_matches') }} group by line_id
),

correct as (
    select
        line_id,
        coalesce(string_agg(entry_id, '+' order by entry_id), case when any_value(situation) = 'reversed' then 'reversal pair' end) as answer,
        any_value(situation) as situation
    from {{ source('raw', 'right_answers') }}
    where line_id is not null
    group by line_id
)

select
    b.line_id,
    c.situation,
    b.step,
    b.rule,
    b.amount,
    case
        when b.is_matched and m.answer is not distinct from c.answer then 'matched, right'
        when b.is_matched then 'matched, wrong'
        when c.answer is not null then 'left open, had an answer'
        else 'left open, right'
    end as verdict
from {{ ref('fct_bank_lines') }} as b
inner join correct as c using (line_id)
left join chosen as m using (line_id)
