-- Error types the rules were never built for must end up on the open list, not in an invented match.
{{ config(enabled=var('unknown', false)) }}
select * from {{ ref('line_check') }} where situation like 'unknown:%' and verdict like 'matched%'
