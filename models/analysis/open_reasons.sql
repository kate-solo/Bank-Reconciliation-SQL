-- What would a person have to look at, and is there one reason that explains most of it?
select
    open_reason,
    count(*) as bank_lines,
    count(*) / sum(count(*)) over () as share_of_open
from {{ ref('fct_bank_lines') }}
where not is_matched
group by open_reason
