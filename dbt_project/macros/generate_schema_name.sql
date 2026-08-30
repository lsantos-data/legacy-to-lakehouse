{#-
  Override do padrão do dbt: por default o schema fica
  {{ target.schema }}_{{ custom_schema_name }} (ex.: main_marts).
  Aqui o +schema do dbt_project.yml é usado como está (staging / intermediate
  / marts), e só quando não há +schema cai no target.schema.
-#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {{ target.schema }}
    {%- else -%}
        {{ custom_schema_name | trim }}
    {%- endif -%}
{%- endmacro %}
