-- Money check: both sides of a match must be equal, except where the rule itself explains the gap (a known fee or an exchange rate).
with sides as (
    select m.line_id, m.rule, b.amount as bank_amount, sum(l.amount) as ledger_amount, count(*) as entries
    from {{ ref('fct_matches') }} as m
    inner join {{ ref('stg_bank_lines') }} as b using (line_id)
    inner join {{ ref('stg_ledger_entries') }} as l using (entry_id)
    where m.rule not in ('invoice paid in parts', 'reference, amount less a known fee', 'reference, exchange rate')
    group by all
)

select line_id::varchar as id, bank_amount, ledger_amount from sides where bank_amount <> ledger_amount
union all
select entry_id, sum(b.amount), any_value(l.amount)
from {{ ref('fct_matches') }} as m
inner join {{ ref('stg_bank_lines') }} as b using (line_id)
inner join {{ ref('stg_ledger_entries') }} as l using (entry_id)
where m.rule = 'invoice paid in parts'
group by entry_id
having sum(b.amount) <> any_value(l.amount)
