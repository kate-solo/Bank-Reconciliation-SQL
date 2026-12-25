-- One row per bank line: matched in which step, or why it is still open.
with matched as (
    select line_id, min(step) as step, min(rule) as rule from {{ ref('fct_matches') }} group by line_id
),

open_lines as (
    select
        b.line_id,
        case
            when b.is_bank_own_booking then 'bank fee or interest, book it'
            when exists (
                select 1 from {{ ref('stg_bank_lines') }} as t inner join matched as m using (line_id)
                where t.account = b.account and t.amount = b.amount and t.description = b.description
                    and t.line_id <> b.line_id and abs(t.value_date - b.value_date) <= {{ var('max_days') }}
            ) then 'possible duplicate payment'
            when exists (
                select 1 from {{ ref('stg_ledger_entries') }} as l where l.account = b.account and l.reference = b.reference
            ) then 'reference known, amount or date differs'
            when exists (select 1 from {{ ref('stg_ledger_entries') }} as l where l.reference = b.reference) then 'reference belongs to another account'
            when exists (
                select 1 from {{ ref('stg_ledger_entries') }} as l
                where l.account = b.account and l.amount = b.amount and l.counterparty = b.payer
                    and abs(b.value_date - l.posting_date) <= 2 * {{ var('max_days') }}
            ) then 'several equal candidates'
            else 'nothing in the ledger fits'
        end as open_reason
    from {{ ref('stg_bank_lines') }} as b
    where b.line_id not in (select line_id from matched)
)

select
    b.line_id,
    b.account,
    b.value_date,
    b.amount,
    b.description,
    m.step,
    m.rule,
    m.line_id is not null as is_matched,
    o.open_reason
from {{ ref('stg_bank_lines') }} as b
left join matched as m using (line_id)
left join open_lines as o using (line_id)
