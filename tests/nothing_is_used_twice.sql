-- A bank line or invoice may be used by one step only; an invoice may have several lines only when it was paid in parts.
select line_id as id from {{ ref('fct_matches') }} group by line_id having count(distinct step) > 1
union all
select entry_id from {{ ref('fct_matches') }} where entry_id is not null group by entry_id
having count(*) > 1 and max(rule) <> 'invoice paid in parts'
