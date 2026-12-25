-- Step 4: Same amount, but the reference or name is misspelled: is there one clearly best candidate?
with lines as ({{ still_open('stg_bank_lines', 'line_id', ['m0_reversals', 'm1_exact', 'm2_tolerant', 'm3_one_to_many']) }}),

entries as ({{ still_open('stg_ledger_entries', 'entry_id', ['m1_exact', 'm2_tolerant', 'm3_one_to_many']) }}),

scored as (
    select
        b.line_id,
        l.entry_id,
        jaro_winkler_similarity(b.payer, l.counterparty) as name_score,
        damerau_levenshtein(b.reference, l.reference) as reference_typos,
        case when b.reference is null then name_score else (name_score + 1 - reference_typos / 6) / 2 end as score
    from lines as b
    inner join entries as l
        on b.account = l.account and b.amount = l.amount
        and b.value_date between l.posting_date and l.posting_date + interval {{ var('max_days') }} day
    where name_score >= 0.9 and coalesce(reference_typos, 0) <= 1
),

compared as (
    select
        *,
        score - coalesce(lead(score) over (partition by line_id order by score desc), 0) as lead_for_line,
        score - coalesce(lead(score) over (partition by entry_id order by score desc), 0) as lead_for_entry,
        row_number() over (partition by line_id order by score desc) as rank_for_line,
        row_number() over (partition by entry_id order by score desc) as rank_for_entry
    from scored
)

select line_id, entry_id, 'similar text, same amount' as rule
from compared
where rank_for_line = 1 and rank_for_entry = 1 and lead_for_line >= 0.03 and lead_for_entry >= 0.03
