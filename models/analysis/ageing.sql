-- What is still open at year end, for which reason, how old is it, and how much money is it in euros?
with open_items as (
    select 'bank' as side, open_reason, account, amount, date '{{ var("statement_end") }}' - value_date as days_open
    from {{ ref('fct_bank_lines') }} where not is_matched
    union all
    select 'ledger', open_reason, account, amount, days_open
    from {{ ref('fct_ledger_entries') }} where not is_matched
)

select
    o.side,
    o.open_reason,
    count(*) as items,
    count(*) filter (where days_open <= 30) as days_0_30,
    count(*) filter (where days_open between 31 and 60) as days_31_60,
    count(*) filter (where days_open between 61 and 90) as days_61_90,
    count(*) filter (where days_open > 90) as days_over_90,
    round(sum(abs(o.amount) * r.eur_per_unit)) as amount_eur
from open_items as o
inner join {{ source('raw', 'exchange_rates') }} as r on r.currency = o.account and r.rate_date = date '{{ var("statement_end") }}'
group by o.side, o.open_reason
