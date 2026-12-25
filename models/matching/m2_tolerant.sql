-- Step 2: Which differences have a normal explanation: some days in transit, a fee from the bank's price list, or an exchange rate?
with lines as ({{ still_open('stg_bank_lines', 'line_id', ['m0_reversals', 'm1_exact']) }}),

entries as ({{ still_open('stg_ledger_entries', 'entry_id', ['m1_exact']) }}),

candidates as (
    select
        b.line_id,
        l.entry_id,
        b.value_date,
        case
            when b.reference = l.reference and b.amount = l.amount then 'reference and amount, other day'
            when b.reference = l.reference and t.fee is not null then 'reference, amount less a known fee'
            when b.reference = l.reference and l.original_currency <> l.account
                and abs(b.amount / (l.original_amount * o.eur_per_unit / a.eur_per_unit) - 1) <= {{ var('fx_tolerance') }} then 'reference, exchange rate'
            when b.reference is null and b.payer = l.counterparty and b.amount = l.amount then 'name and amount, no reference'
        end as rule
    from lines as b
    inner join entries as l
        on b.account = l.account
        and b.value_date >= l.posting_date
        and (
            (b.reference = l.reference and b.value_date <= l.posting_date + interval {{ var('max_days_reference') }} day)
            or (
                b.reference is null and b.payer = l.counterparty and b.amount = l.amount
                and b.value_date <= l.posting_date + interval {{ var('max_days') }} day
            )
        )
    left join {{ ref('bank_tariff') }} as t on l.amount - b.amount = t.fee
    left join {{ source('raw', 'exchange_rates') }} as o on o.rate_date = b.value_date and o.currency = l.original_currency
    left join {{ source('raw', 'exchange_rates') }} as a on a.rate_date = b.value_date and a.currency = l.account
),

counted as (
    select
        *,
        count(*) over (partition by line_id) as entries_for_line,
        count(*) over (partition by entry_id, rule) as lines_for_entry
    from candidates
    where rule is not null
)

select line_id, entry_id, rule
from counted
where
    -- without a reference, accept only if there is exactly one possibility on both sides
    (rule <> 'name and amount, no reference' or (entries_for_line = 1 and lines_for_entry = 1))
-- the same payment twice: the first one settles the invoice, the second stays open
qualify row_number() over (partition by entry_id order by value_date, line_id) = 1
