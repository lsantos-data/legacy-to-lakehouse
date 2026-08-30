# Benchmark: Pandas vs PySpark — `geolocation` do Olist

Mesma transformação nos dois: ler N parquet locais → `drop_duplicates` por
`(zip_code_prefix, lat, lng)` → média de lat/lng + contagem por prefixo de CEP.

Máquina: Windows 10, 8 GB RAM. Dados baixados do MinIO pro disco local **uma vez**
(`download_geolocation_bronze.py`) — isola processamento de I/O de rede.
Cada benchmark roda como **processo Python separado** (memória residual não vaza
de um pro outro).

## Resultado (2026-08-30)

| | linhas lidas | após dedup | resultado | tempo | pico RSS (processo Python) |
|---|---|---|---|---|---|
| **Pandas** 3.0.3 | 6.000.978 | 720.154 | 19.015 | **19,85s** | **557 MB** |
| **PySpark** 4.2.0 `local[*]` | 6.000.978 | 720.154 | 19.015 | **66,00s** | **96 MB** |

Contagens idênticas → a transformação é a mesma, comparação válida.

## Leitura dos números

**Pandas é ~3,3× mais rápido aqui — e isso é o esperado, não um problema.**
Em ~6M linhas o overhead do Spark local (subir a JVM, agendar tasks, serializar
entre JVM e Python) domina o tempo total. O `benchmark_pyspark.py` ainda força
**3 actions** (`df.count()`, `dedup.count()`, `result.count()`) sem `.cache()` —
de propósito: cachear pra "ganhar do Pandas" mascararia o comportamento real.
Cada action re-lê os parquet e re-processa.

**A memória não é comparação direta.** O `MemoryWatcher` mede só o RSS do
processo Python. O Pandas carrega o DataFrame de 6M linhas nesse processo (557 MB).
O PySpark faz o trabalho pesado em **JVMs executoras separadas** que não entram
na conta — os 96 MB são só o driver Python. Spark distribui e derrama pra disco;
Pandas precisa de tudo na RAM de uma vez.

## Quando usar cada um (a conclusão da fase)

- **Pandas**: dados que cabem confortavelmente na RAM de uma máquina
  (até dezenas de milhões de linhas, dependendo da largura). Menos partes móveis,
  mais rápido, mais fácil de debugar. É o caso da maioria das tabelas deste projeto.
- **PySpark**: quando os dados **não cabem** em uma máquina, quando o processamento
  precisa ser distribuído em cluster, ou quando já se está num ecossistema Spark
  (EMR/Glue/Databricks). O ponto de virada não é "linhas" e sim "cabe na RAM?".
  O overhead fixo do Spark só se paga em volume grande o suficiente pra amortizá-lo.

## Nota de compatibilidade

PySpark 4.2 emite `FutureWarning: PySpark does not yet fully support pandas >= 3.0.0`.
O projeto usa pandas 3.0.3 (dbt/ingestion funcionam nele). O benchmark PySpark
não converte pra pandas, então o warning é inócuo aqui — mas registrado.
