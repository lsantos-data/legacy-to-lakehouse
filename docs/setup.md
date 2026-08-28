# Setup do ambiente — passo a passo

> **Estado (2026-08-28): FASE 0 CONCLUÍDA.** Docker Desktop 4.88 + WSL2
> instalados, stack de pé (9 containers healthy), AdventureWorks2022 restaurado
> (`Sales.SalesOrderHeader` = 31.465) e Olist carregado no MySQL
> (`orders` = 99.441). Buckets `bronze/silver/gold` criados no MinIO.
>
> Desvios em relação ao passo a passo original (ver `docs/ajustes-ambiente-8gb.md`):
> - Airflow em **LocalExecutor** — **não** existe `airflow-worker` no `up`
>   padrão (redis sobe mas fica ocioso). `mem_limit` por container e
>   `MSSQL_MEMORY_LIMIT_MB=2048`. `.wslconfig` limita a VM a 6 GB.
> - Healthcheck dos serviços Airflow com `timeout: 30s` (o `airflow jobs
>   check` levava ~10s nesta CPU e falhava no timeout padrão).
> - Olist baixado via `kagglehub` (token `KGAT_` em `~/.kaggle/access_token`),
>   não pelo CLI `kaggle`.
> - Deps Python do `load_olist_to_mysql.py` num venv em `.venv/`
>   (`--system-site-packages`), não instaladas global.
> - Login da UI do Airflow: usuário `airflow` / senha `airflow` (definido no
>   `.env`).

## 1. Pré-requisitos
- Docker + Docker Compose instalados
- Python 3.10+ local (para o script de carga do MySQL)
- Conta gratuita no Kaggle (para baixar o Olist)

## 2. Preparar as variáveis de ambiente
```bash
cp .env.example .env
# edite o .env e troque as senhas de exemplo
```

## 3. Baixar o docker-compose oficial do Airflow
Não escrevemos a infra do Airflow na mão — usamos a que o próprio projeto
publica pra cada versão, e o `docker-compose.override.yml` (já criado neste
repositório) é somado automaticamente por cima dela.

```bash
curl -LfO 'https://airflow.apache.org/docs/apache-airflow/3.3.1/docker-compose.yaml'
mkdir -p ./dags ./logs ./plugins ./config
```

> Se quiser uma versão mais recente do Airflow, troque `3.3.1` na URL pela
> versão desejada em https://airflow.apache.org/docs/apache-airflow/stable/

## 4. Inicializar o Airflow
Abra o `docker-compose.yaml` baixado e confira o nome do serviço de
inicialização (normalmente `airflow-init`) e rode-o primeiro:
```bash
docker compose up airflow-init
```

## 5. Subir tudo
```bash
docker compose up -d
```
Isso sobe o Airflow completo + MySQL + SQL Server + MinIO (definidos no
override) na mesma rede Docker — os serviços já se enxergam pelos nomes
`mysql`, `sqlserver` e `minio`.

Verifique:
- Airflow UI: http://localhost:8080
- MinIO console: http://localhost:9001 (buckets `bronze`, `silver`, `gold`
  já devem existir, criados pelo serviço `minio-init`)

## 6. Restaurar o AdventureWorks no SQL Server
1. Baixe o `.bak` correspondente à sua versão em
   https://learn.microsoft.com/en-us/sql/samples/adventureworks-install-configure
2. Coloque o arquivo em `./sources/sqlserver_backup/`
3. Rode o `RESTORE FILELISTONLY` do `scripts/restore_adventureworks.sql`
   isolado primeiro, ajuste os nomes lógicos se necessário, depois rode o
   `RESTORE DATABASE`:
```bash
docker compose exec sqlserver /opt/mssql-tools18/bin/sqlcmd \
  -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C \
  -i /var/opt/mssql/backup/restore_adventureworks.sql
```
> Se o comando `sqlcmd` não existir nesse caminho, tente
> `/opt/mssql-tools/bin/sqlcmd` (varia por versão da imagem).

## 7. Carregar o Olist no MySQL
1. Baixe o dataset em https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce
2. Extraia os CSVs em `./sources/olist_csv/`
3. Rode:
```bash
pip install pandas sqlalchemy pymysql python-dotenv
python scripts/load_olist_to_mysql.py --csv-dir ./sources/olist_csv
```

## 8. Validar
```bash
# SQL Server
docker compose exec sqlserver /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C \
  -Q "USE AdventureWorks2022; SELECT COUNT(*) FROM Sales.SalesOrderHeader;"

# MySQL
docker compose exec mysql mysql -u root -p"$MYSQL_ROOT_PASSWORD" -e "USE olist; SELECT COUNT(*) FROM orders;"
```

Com isso a Fase 0 do roadmap está concluída: ambiente reproduzível de pé,
com os dois bancos de origem populados com dados reais.
