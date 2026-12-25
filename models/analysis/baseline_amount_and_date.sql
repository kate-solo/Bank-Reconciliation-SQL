-- What would the usual spreadsheet shortcut do: same amount, closest date within five days, no look at the text?
with pairs as (
    select
        b.line_id,
        l.entry_id,
        row_number() over (partition by b.line_id order by abs(b.value_date - l.posting_date), l.entry_id) as choice
    from {{ ref('stg_bank_lines') }} as b
    inner join {{ ref('stg_ledger_entries') }} as l
        on b.account = l.account and b.amount = l.amount and abs(b.value_date - l.posting_date) <= 5
)

select
    any_value(n.bank_lines) as bank_lines,
    count(*) as matched_lines,
    count(*) filter (where p.entry_id is distinct from a.entry_id) as wrong_lines,
    count(*) / any_value(n.bank_lines) as match_rate,
    wrong_lines / matched_lines as wrong_rate
from pairs as p
cross join (select count(*) as bank_lines from {{ ref('stg_bank_lines') }}) as n
left join {{ source('raw', 'right_answers') }} as a using (line_id)
where p.choice = 1
