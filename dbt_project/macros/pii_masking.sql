{#
    Fase 7 — masking na camada Gold.

    O Dynamic Data Masking do SQL Server (sql/fase7_data_masking.sql) so
    protege quem consulta o SQL Server DIRETO. Uma vez que o pymssql
    extrai a coluna real pro Bronze (Fase 1), o dado chega em texto
    puro no Parquet — a mascara nao "viaja" com a extracao. Por isso a
    mascara precisa ser reaplicada aqui, na camada que a maioria dos
    consumidores realmente le (Gold).

    Uso: {{ mask_email('email_address') }}, {{ mask_name('first_name') }}
#}

{% macro mask_email(column_name) %}
    case
        when {{ column_name }} is null then null
        else regexp_replace({{ column_name }}, '(^.)(.*)(@.*$)', '\1***\3')
    end
{% endmacro %}

{% macro mask_name(column_name) %}
    case
        when {{ column_name }} is null then null
        when length({{ column_name }}) <= 1 then {{ column_name }}
        else left({{ column_name }}, 1) || repeat('*', length({{ column_name }}) - 1)
    end
{% endmacro %}
