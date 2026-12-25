{# Bank lines or ledger entries that no earlier step has used. #}
{% macro still_open(relation, key, earlier) %}
    select * from {{ ref(relation) }}
    {% if earlier %}
    where {{ key }} not in (
        {% for m in earlier %}select {{ key }} from {{ ref(m) }} where {{ key }} is not null{{ ' union all ' if not loop.last }}{% endfor %}
    )
    {% endif %}
{% endmacro %}
