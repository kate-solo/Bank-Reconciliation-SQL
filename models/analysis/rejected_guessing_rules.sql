-- Should "several equal candidates" be guessed instead of left to a person? Two common guesses, tested against the right answers.
with lines as (
    select
        b.line_id, b.account, b.amount, b.value_date, s.payer,
        row_number() over (partition by b.account, b.amount, s.payer order by b.value_date, b.line_id) as turn
    from {{ ref('fct_bank_lines') }} as b
    inner join {{ ref('stg_bank_lines') }} as s using (line_id)
    where b.open_reason = 'several equal candidates' and s.reference is null
),

entries as (
    select
        entry_id, account, amount, counterparty, posting_date,
        row_number() over (partition by account, amount, counterparty order by posting_date, entry_id) as turn
    from {{ ref('fct_ledger_entries') }}
    where not is_matched
),

guesses as (
    select 'oldest invoice first' as guess, l.line_id, e.entry_id
    from lines as l
    inner join entries as e on l.account = e.account and l.amount = e.amount and l.payer = e.counterparty and l.turn = e.turn

    union all

    select 'closest earlier invoice', l.line_id, e.entry_id
    from lines as l
    asof join entries as e on l.account = e.account and l.amount = e.amount and l.payer = e.counterparty and l.value_date >= e.posting_date
)

select
    g.guess,
    count(*) as extra_lines_matched,
    count(*) filter (where a.entry_id is distinct from g.entry_id) as extra_lines_wrong,
    extra_lines_wrong / extra_lines_matched as wrong_rate
from guesses as g
left join {{ source('raw', 'right_answers') }} as a using (line_id)
group by g.guess
