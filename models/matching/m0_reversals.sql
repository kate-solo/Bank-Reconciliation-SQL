-- Step 0: Which payments bounced? A reversal is paired with the last equal and opposite line before it, so it cannot settle an invoice.
with pairs as (
    select
        r.line_id as reversal_id,
        p.line_id as payment_id,
        row_number() over (partition by r.line_id order by (p.reference = r.reference) desc nulls last, p.value_date desc, p.line_id) as choice_for_reversal,
        row_number() over (partition by p.line_id order by (p.reference = r.reference) desc nulls last, r.value_date, r.line_id) as choice_for_payment
    from {{ ref('stg_bank_lines') }} as r
    inner join {{ ref('stg_bank_lines') }} as p
        on r.account = p.account
        and r.amount = -p.amount
        and r.payer = p.payer
        and coalesce(r.reference, p.reference, '') = coalesce(p.reference, '')
        and p.value_date between r.value_date - interval {{ var('max_days') }} day and r.value_date
    where r.is_reversal and not p.is_reversal
)

select unnest([reversal_id, payment_id]) as line_id, null::varchar as entry_id, 'reversal pair' as rule
from pairs
where choice_for_reversal = 1 and choice_for_payment = 1
