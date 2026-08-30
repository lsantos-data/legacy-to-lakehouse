"""
Benchmark PySpark: MESMA transformacao de benchmark_pandas.py (dedup +
media de lat/lng por prefixo de CEP), rodando em modo local (local[*]).

Nota sobre lazy evaluation: sem os .count() explicitos abaixo, o Spark
so monta o plano de execucao e nao processa nada de verdade — o tempo
medido ficaria perto de zero e a comparacao seria enganosa. Forcar
execucao com .count() e a forma padrao de medir tempo real em Spark.

Uso:
    python -m benchmark.download_geolocation_bronze   (uma vez, antes)
    python -m benchmark.benchmark_pyspark
"""
import time
from pathlib import Path

from pyspark.sql import SparkSession
from pyspark.sql import functions as F

from benchmark.common import MemoryWatcher

LOCAL_DIR = Path("benchmark/data/geolocation")


def main():
    files = sorted(str(f) for f in LOCAL_DIR.glob("*.parquet"))
    if not files:
        raise SystemExit(
            "Nenhum parquet local encontrado. Rode primeiro: "
            "python -m benchmark.download_geolocation_bronze"
        )

    spark = (
        SparkSession.builder.appName("geolocation-benchmark")
        .master("local[*]")
        .config("spark.driver.memory", "2g")
        .getOrCreate()
    )
    spark.sparkContext.setLogLevel("WARN")

    with MemoryWatcher() as mem:
        start = time.perf_counter()

        df = spark.read.parquet(*files)

        dedup = df.dropDuplicates(
            ["geolocation_zip_code_prefix", "geolocation_lat", "geolocation_lng"]
        )

        result = dedup.groupBy("geolocation_zip_code_prefix").agg(
            F.avg("geolocation_lat").alias("avg_lat"),
            F.avg("geolocation_lng").alias("avg_lng"),
            F.count("geolocation_lat").alias("n_points"),
        )

        raw_count = df.count()
        dedup_count = dedup.count()
        result_count = result.count()

        elapsed = time.perf_counter() - start

    print("\nPySpark (local[*])")
    print(f"  linhas brutas lidas:      {raw_count:,}")
    print(f"  linhas apos dedup:        {dedup_count:,}")
    print(f"  linhas no resultado:      {result_count:,}")
    print(f"  tempo:                    {elapsed:.2f}s")
    print(f"  pico de memoria (RSS):    {mem.peak_mb:.1f} MB")

    spark.stop()


if __name__ == "__main__":
    main()
