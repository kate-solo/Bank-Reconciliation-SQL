-- Every link the rules made, with the step that made it. A line paying three invoices has three rows.
{% for step, model in [(0, 'm0_reversals'), (1, 'm1_exact'), (2, 'm2_tolerant'), (3, 'm3_one_to_many'), (4, 'm4_similar_text')] %}
select {{ step }} as step, rule, line_id, entry_id from {{ ref(model) }}
{{ 'union all' if not loop.last }}
{% endfor %}
