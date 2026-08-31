# Setup do ambiente — passo a passo

> **Estado: projeto completo (10 fases).** Este documento é o passo a passo
> de setup do ambiente e da carga de dados de origem — o resto do projeto
> (Bronze → Silver → Gold, testes, governança, tuning) roda em cima dele.
> Para o histórico de decisões fase a fase, ver `progresso.md`.
>
> Referência do ambiente validado na Fase 0: Docker Desktop 4.88 + WSL2,
> stack de pé (9 containers healthy), AdventureWorks2022 restaurado
> (`Sales.SalesOrderHeader` = 31.465) e Olist carregado no MySQL
> (`orders` = 99.441), buckets `bronze/silver/gold` no MinIO.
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
- Python 3.12+ local (o script de carga do MySQL e o dbt rodam no host;
  o venv de qualidade/Great Expectations exige 3.12 especificamente)
- Conta gratuita no Kaggle (para baixar o Olist)

## 2. Preparar as variáveis de ambiente
```bash
cp .env.example .env
```
Edite o `.env`:
- Troque as senhas de exemplo (`troque_esta_senha` etc.).
- **`FERNET_KEY` é obrigatória e o placeholder não é uma chave válida** —
  o Airflow não sobe sem uma chave Fernet de verdade. Gere e cole:
  ```bash
  python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())"
  ```
- `AIRFLOW__API_AUTH__JWT_SECRET` — qualquer string longa aleatória.

## 3. Infra do Airflow — já está no repo
Não escrevemos a infra do Airflow na mão: o `docker-compose.yaml` deste
repositório é o oficial do Airflow 3.3.1 **já commitado**, com o bloco de
customização da Fase 2 aplicado por cima (procure por `customização
data-eng-portfolio / Fase 2` no arquivo — são as env vars `MSSQL_HOST`,
`MINIO_ROOT_USER`, `_PIP_ADDITIONAL_REQUIREMENTS` etc. injetadas no
`x-airflow-common`). O `docker-compose.override.yml` (os serviços MySQL,
SQL Server e MinIO) é somado automaticamente por cima.

**Não baixe o compose de novo** — um `curl -LfO` da versão oficial
sobrescreve o arquivo e apaga o bloco de customização, e aí os containers
do Airflow perdem as variáveis que o código `ingestion/` das DAGs precisa.

```bash
mkdir -p ./logs ./plugins ./config   # ./dags já vem no repo
```

> Se um dia quiser sincronizar com uma versão mais nova do Airflow: baixe o
> compose oficial dessa versão, e **reaplique o bloco marcado** (`customização
> data-eng-portfolio / Fase 2`) antes de subir. Versões em
> https://airflow.apache.org/docs/apache-airflow/stable/

## 4. Inicializar o Airflow
O serviço de inicialização é o `airflow-init` (já definido no
`docker-compose.yaml` do repo). Rode-o primeiro, só no 1º boot:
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

## Carga de dados de origem

Os dois bancos de origem sobem **vazios** — os arquivos de dado não estão
no repositório (`sources/` é gitignored: o `.bak` do AdventureWorks é
grande e o dataset Olist é licenciado CC BY-NC). Sem esta seção o pipeline
não tem o que extrair. São dois passos: restaurar o AdventureWorks (passo
6) e carregar o Olist (passo 7).

> Os comandos abaixo leem senhas do `.env` (`$MSSQL_SA_PASSWORD`,
> `$MYSQL_ROOT_PASSWORD`). Carregue o `.env` no shell antes — bash:
> `set -a && source .env && set +a`.

### 6. Restaurar o AdventureWorks no SQL Server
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

### 7. Carregar o Olist no MySQL
1. Baixe o dataset em https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce
2. Extraia os CSVs em `./sources/olist_csv/`
3. Rode:
```bash
pip install pandas sqlalchemy pymysql python-dotenv
python scripts/load_olist_to_mysql.py --csv-dir ./sources/olist_csv
```

### 8. Validar
```bash
# SQL Server
docker compose exec sqlserver /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C \
  -Q "USE AdventureWorks2022; SELECT COUNT(*) FROM Sales.SalesOrderHeader;"

# MySQL
docker compose exec mysql mysql -u root -p"$MYSQL_ROOT_PASSWORD" -e "USE olist; SELECT COUNT(*) FROM orders;"
```

Com isso o ambiente está reproduzível e de pé, com os dois bancos de
origem populados — o pipeline (Airflow → Bronze → dbt → Gold) já tem o
que processar.
