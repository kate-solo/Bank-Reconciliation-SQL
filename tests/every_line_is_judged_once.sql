-- Matched, missed and rightly open lines must add up to the whole statement.
select * from {{ ref('headline') }}
where matched_lines + missed_lines + rightly_open_lines <> (select count(*) from {{ ref('stg_bank_lines') }})
