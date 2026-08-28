# Ajustes de ambiente para 7,9 GB de RAM

> **Status: PROPOSTA — nada foi aplicado ainda.** A arquitetura lógica não muda
> (mesmas fontes, mesmo Medallion, mesmo Airflow+dbt). Muda só o *executor* do
> Airflow e os limites de memória por container.

## Por que

O `docker-compose.yaml` oficial do Airflow 3.3.1 usa **CeleryExecutor**, que
sobe `redis` + `airflow-worker` além de `postgres`, `apiserver`, `scheduler`,
`dag-processor` e `triggerer`. Somando o `override` deste projeto (SQL Server
2022, MySQL 8.4, MinIO), são ~12 containers. O SQL Server sozinho, sem limite,
tenta reservar ~80% da RAM da VM do WSL2. Em 7,9 GB isso trava a máquina.

## Mudança 1 — LocalExecutor (remove `airflow-worker`)

Com `AIRFLOW__CORE__EXECUTOR=LocalExecutor` o `scheduler` executa as tasks
in-process. Não precisa de `airflow-worker`. O `redis` continua subindo (é
~15 MB, e o `depends_on` do compose oficial espera por ele) mas fica ocioso.

Para portar pra Celery de novo (ou pra nuvem) é só remover esses overrides —
por isso ficam no override, não no compose oficial.

## Mudança 2 — teto de memória por container + tuning

| Serviço | `mem_limit` | Extra |
|---|---|---|
| sqlserver | 2560m | `MSSQL_MEMORY_LIMIT_MB=2048` |
| mysql | 768m | `--innodb-buffer-pool-size=256M --performance-schema=OFF` |
| minio | 512m | — |
| postgres | 384m | — |
| redis | 128m | — |
| airflow-apiserver | 768m | — |
| airflow-scheduler | 1024m | — |
| airflow-dag-processor | 640m | — |
| airflow-triggerer | 512m | — |

Também `AIRFLOW__CORE__LOAD_EXAMPLES=false` (menos DAGs = menos CPU/RAM no
scheduler e no dag-processor, e a UI fica limpa pro portfólio).

Uso real esperado: ~4–4,5 GB. Os `mem_limit` são só teto de segurança.

## Mudança 3 — limitar a VM do WSL2

Criar `C:\Users\caios\.wslconfig`:

```ini
[wsl2]
memory=6GB
swap=4GB
processors=4
```

E em Docker Desktop → Settings → Resources, confirmar CPUs=4.

> Se aparecer container reiniciando em loop (OOMKilled em `docker ps`), suba o
> `memory` pra 6.5GB **ou** baixe `MSSQL_MEMORY_LIMIT_MB` pra 1536.

## Como fica o `docker-compose.override.yml` (proposto)

```yaml
services:
  mysql:
    image: mysql:8.4
    container_name: mysql_olist
    restart: unless-stopped
    command: ["--innodb-buffer-pool-size=256M", "--performance-schema=OFF"]
    mem_limit: 768m
    environment:
      MYSQL_ROOT_PASSWORD: ${MYSQL_ROOT_PASSWORD}
      MYSQL_DATABASE: ${MYSQL_DATABASE}
      MYSQL_USER: ${MYSQL_USER}
      MYSQL_PASSWORD: ${MYSQL_PASSWORD}
    ports:
      - "3306:3306"
    volumes:
      - mysql_data:/var/lib/mysql
    healthcheck:
      test: ["CMD", "mysqladmin", "ping", "-h", "localhost"]
      interval: 10s
      timeout: 5s
      retries: 5

  sqlserver:
    image: mcr.microsoft.com/mssql/server:2022-latest
    container_name: sqlserver_adventureworks
    restart: unless-stopped
    mem_limit: 2560m
    environment:
      ACCEPT_EULA: "Y"
      MSSQL_SA_PASSWORD: ${MSSQL_SA_PASSWORD}
      MSSQL_PID: Developer
      MSSQL_MEMORY_LIMIT_MB: "2048"
    ports:
      - "1433:1433"
    volumes:
      - sqlserver_data:/var/opt/mssql
      - ./sources/sqlserver_backup:/var/opt/mssql/backup

  minio:
    image: minio/minio:latest
    container_name: minio_datalake
    restart: unless-stopped
    mem_limit: 512m
    command: server /data --console-address ":9001"
    environment:
      MINIO_ROOT_USER: ${MINIO_ROOT_USER}
      MINIO_ROOT_PASSWORD: ${MINIO_ROOT_PASSWORD}
    ports:
      - "9000:9000"
      - "9001:9001"
    volumes:
      - minio_data:/data
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:9000/minio/health/live"]
      interval: 10s
      timeout: 5s
      retries: 5

  minio-init:
    image: minio/mc:latest
    container_name: minio_bucket_init
    depends_on:
      - minio
    environment:
      MINIO_ROOT_USER: ${MINIO_ROOT_USER}
      MINIO_ROOT_PASSWORD: ${MINIO_ROOT_PASSWORD}
    entrypoint: >
      /bin/sh -c "
      until (mc alias set local http://minio:9000 $${MINIO_ROOT_USER} $${MINIO_ROOT_PASSWORD}) do echo 'aguardando o minio...'; sleep 2; done;
      mc mb -p local/bronze;
      mc mb -p local/silver;
      mc mb -p local/gold;
      exit 0;
      "

  # ---- Ajustes no stack oficial do Airflow (8 GB de RAM) ----
  postgres:
    mem_limit: 384m

  redis:
    mem_limit: 128m

  airflow-worker:
    # LocalExecutor nao usa worker Celery; so sobe com --profile celery
    profiles: ["celery"]

  airflow-apiserver:
    mem_limit: 768m
    environment:
      AIRFLOW__CORE__EXECUTOR: LocalExecutor
      AIRFLOW__CORE__LOAD_EXAMPLES: "false"

  airflow-scheduler:
    mem_limit: 1024m
    environment:
      AIRFLOW__CORE__EXECUTOR: LocalExecutor
      AIRFLOW__CORE__LOAD_EXAMPLES: "false"

  airflow-dag-processor:
    mem_limit: 640m
    environment:
      AIRFLOW__CORE__EXECUTOR: LocalExecutor
      AIRFLOW__CORE__LOAD_EXAMPLES: "false"

  airflow-triggerer:
    mem_limit: 512m
    environment:
      AIRFLOW__CORE__EXECUTOR: LocalExecutor
      AIRFLOW__CORE__LOAD_EXAMPLES: "false"

  airflow-init:
    environment:
      AIRFLOW__CORE__EXECUTOR: LocalExecutor
      AIRFLOW__CORE__LOAD_EXAMPLES: "false"

volumes:
  mysql_data:
  sqlserver_data:
  minio_data:
```

> Observação: `environment:` em override **soma** com o do compose oficial
> (merge por chave), então só as 2 chaves acima são sobrescritas; o resto
> (`AIRFLOW__DATABASE__SQL_ALCHEMY_CONN` etc.) continua vindo do
> `x-airflow-common`.
