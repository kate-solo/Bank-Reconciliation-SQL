-- Step 1: Same account, same reference, same amount, same day.
select
    b.line_id,
    l.entry_id,
    'reference, amount and day' as rule
from ({{ still_open('stg_bank_lines', 'line_id', ['m0_reversals']) }}) as b
inner join {{ ref('stg_ledger_entries') }} as l
    on b.account = l.account and b.reference = l.reference and b.amount = l.amount and b.value_date = l.posting_date
qualify row_number() over (partition by l.entry_id order by b.line_id) = 1
