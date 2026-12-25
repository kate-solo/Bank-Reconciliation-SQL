-- One row per ledger entry: settled in which step, or why it is still open and for how long.
with matched as (
    select entry_id, min(step) as step from {{ ref('fct_matches') }} where entry_id is not null group by entry_id
)

select
    l.entry_id,
    l.account,
    l.posting_date,
    l.amount,
    l.counterparty,
    m.step,
    m.entry_id is not null as is_matched,
    case
        when m.entry_id is not null then null
        when exists (
            select 1 from {{ ref('fct_bank_lines') }} as b inner join {{ ref('stg_bank_lines') }} as s using (line_id)
            where s.reference = l.reference and b.rule = 'reversal pair'
        ) then 'payment bounced, still unpaid'
        when exists (
            select 1 from {{ ref('stg_bank_lines') }} as s where s.reference = l.reference
        ) then 'reference seen on the bank, amount or date differs'
        when exists (
            select 1 from {{ ref('fct_bank_lines') }} as b inner join {{ ref('stg_bank_lines') }} as s using (line_id)
            where b.open_reason = 'several equal candidates' and s.account = l.account and s.amount = l.amount and s.payer = l.counterparty
        ) then 'several equal payments, needs a choice'
        when l.posting_date > date '{{ var("statement_end") }}' - interval {{ var('max_days') }} day then 'recent, probably on its way'
        else 'no payment found'
    end as open_reason,
    case when m.entry_id is null then date '{{ var("statement_end") }}' - l.posting_date end as days_open
from {{ ref('stg_ledger_entries') }} as l
left join matched as m using (entry_id)
