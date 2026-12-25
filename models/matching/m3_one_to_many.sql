-- Step 3: Which bank line pays several invoices at once, and which invoice was paid in parts?
with recursive lines as ({{ still_open('stg_bank_lines', 'line_id', ['m0_reversals', 'm1_exact', 'm2_tolerant']) }}),

entries as ({{ still_open('stg_ledger_entries', 'entry_id', ['m1_exact', 'm2_tolerant']) }}),

-- part payments: open lines with the same reference that add up to the invoice
parts as (
    select l.entry_id, list(b.line_id) as line_ids
    from entries as l
    inner join lines as b
        on l.account = b.account and l.reference = b.reference
        and b.value_date between l.posting_date and l.posting_date + interval {{ var('max_days_reference') }} day
    group by l.entry_id, l.amount
    having count(*) > 1 and sum(b.amount) = l.amount
),

-- collective payments: try combinations of two to six open invoices of the same customer
combinations as (
    select b.line_id, b.amount as target, [l.entry_id] as entry_ids, l.entry_id as last_entry, l.amount as total
    from lines as b
    inner join entries as l
        on b.account = l.account and b.payer = l.counterparty and b.reference is null
        and sign(b.amount) = sign(l.amount) and abs(l.amount) < abs(b.amount)
        and b.value_date between l.posting_date and l.posting_date + interval {{ var('max_days') }} day

    union all

    select c.line_id, c.target, list_append(c.entry_ids, l.entry_id), l.entry_id, c.total + l.amount
    from combinations as c
    inner join lines as b on c.line_id = b.line_id
    inner join entries as l
        on b.account = l.account and b.payer = l.counterparty and l.entry_id > c.last_entry
        and sign(b.amount) = sign(l.amount) and abs(c.total + l.amount) <= abs(c.target)
        and b.value_date between l.posting_date and l.posting_date + interval {{ var('max_days') }} day
    where len(c.entry_ids) < 6
),

solved as (
    select line_id, entry_ids
    from combinations
    where total = target
    qualify count(*) over (partition by line_id) = 1      -- two possible answers means no answer
)

select unnest(line_ids) as line_id, entry_id, 'invoice paid in parts' as rule from parts
union all
select line_id, unnest(entry_ids) as entry_id, 'one payment, several invoices' as rule
from solved
-- two payments that claim the same invoice are both left for a person
where line_id not in (
    select a.line_id from solved as a inner join solved as b on a.line_id <> b.line_id and list_has_any(a.entry_ids, b.entry_ids)
)
