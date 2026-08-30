{#
    Fase 7 — inventario de PII do projeto. Varre todos os models
    compilados (graph.nodes) procurando colunas com meta.pii = true e
    imprime uma tabela simples: model, coluna, tipo de PII, se ja esta
    mascarada nesse model.

    Uso:
        dbt run-operation pii_inventory
#}
{% macro pii_inventory() %}
    {% set rows = [] %}
    {% for node in graph.nodes.values() %}
        {% if node.resource_type == 'model' %}
            {% for column_name, column in node.columns.items() %}
                {% if column.meta.get('pii') %}
                    {% do rows.append({
                        'model': node.name,
                        'column': column_name,
                        'pii_type': column.meta.get('pii_type', '?'),
                        'masked': column.meta.get('masked', false)
                    }) %}
                {% endif %}
            {% endfor %}
        {% endif %}
    {% endfor %}

    {{ log('', info=true) }}
    {{ log('=== Inventario de PII ===', info=true) }}
    {% for row in rows %}
        {{ log(
            row.model ~ '.' ~ row.column ~
            '  [tipo=' ~ row.pii_type ~ ']' ~
            '  [mascarado=' ~ row.masked ~ ']',
            info=true
        ) }}
    {% endfor %}
    {{ log('Total: ' ~ rows | length ~ ' coluna(s) com PII.', info=true) }}
{% endmacro %}
