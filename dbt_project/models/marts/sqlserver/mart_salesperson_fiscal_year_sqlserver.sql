-- Mart: vendas por vendedor e ano fiscal do AdventureWorks.
--
-- A view legada (Sales.vSalesPersonSalesByFiscalYears) usa PIVOT —
-- cada ano fiscal vira uma COLUNA (2011, 2012, 2013...). Isso e um
-- anti-padrao pra um stack analitico moderno: o schema muda toda vez
-- que um ano novo entra, e ferramenta de BI (Looker/PowerBI/Tableau)
-- ja faz pivot na hora de exibir sem precisar que o dado chegue assim.
-- Por isso este mart fica em formato LONGO/TIDY (uma linha por
-- vendedor + ano fiscal) — e uma decisao de modelagem, nao so uma
-- traducao mecanica da view.
--
-- Ano fiscal do AdventureWorks comeca em julho (regra real da empresa
-- fictícia): FY rotulado pelo ano em que TERMINA, entao um pedido de
-- agosto/2013 cai no FY2014.
--
-- Pedidos sem vendedor (sales_person_id nulo — pedidos online,
-- self-service) sao excluidos de proposito: este mart mede
-- performance de PESSOA, nao tem o que atribuir a um vendedor que nao
-- existe no pedido.

with orders as (
    select
        sales_order_id,
        order_date,
        total_due_amount,
        sales_person_id,
        case
            when extract(month from order_date) >= 7
                then extract(year from order_date) + 1
            else extract(year from order_date)
        end as fiscal_year
    from {{ ref('stg_sqlserver__sales_salesorderheader') }}
    where sales_person_id is not null
),

salesperson_names as (
    select
        business_entity_id,
        {{ mask_name('first_name') }} || ' ' || {{ mask_name('last_name') }} as salesperson_name
    from {{ ref('stg_sqlserver__person_person') }}
)

select
    o.sales_person_id,
    n.salesperson_name,
    o.fiscal_year,
    count(distinct o.sales_order_id) as n_pedidos,
    sum(o.total_due_amount) as total_vendas
from orders o
left join salesperson_names n on n.business_entity_id = o.sales_person_id
group by o.sales_person_id, n.salesperson_name, o.fiscal_year
