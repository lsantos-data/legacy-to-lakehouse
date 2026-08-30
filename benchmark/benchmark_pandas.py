"""
Benchmark Pandas: le todos os parquet locais de geolocation, deduplica e
agrega lat/lng medios por prefixo de CEP.

Rode benchmark_pyspark.py separadamente (processo novo) pra comparar —
nao dá pra rodar os dois no mesmo processo Python sem contaminar a
medicao de memoria.

Uso:
    python -m benchmark.download_geolocation_bronze   (uma vez, antes)
    python -m benchmark.benchmark_pandas
"""
import time
from pathlib import Path

import pandas as pd

from benchmark.common import MemoryWatcher

LOCAL_DIR = Path("benchmark/data/geolocation")


def main():
    files = sorted(LOCAL_DIR.glob("*.parquet"))
    if not files:
        raise SystemExit(
            "Nenhum parquet local encontrado. Rode primeiro: "
            "python -m benchmark.download_geolocation_bronze"
        )

    with MemoryWatcher() as mem:
        start = time.perf_counter()

        df = pd.concat((pd.read_parquet(f) for f in files), ignore_index=True)

        dedup = df.drop_duplicates(
            subset=["geolocation_zip_code_prefix", "geolocation_lat", "geolocation_lng"]
        )

        result = (
            dedup.groupby("geolocation_zip_code_prefix")
            .agg(
                avg_lat=("geolocation_lat", "mean"),
                avg_lng=("geolocation_lng", "mean"),
                n_points=("geolocation_lat", "size"),
            )
            .reset_index()
        )

        elapsed = time.perf_counter() - start

    print("\nPandas")
    print(f"  linhas brutas lidas:      {len(df):,}")
    print(f"  linhas apos dedup:        {len(dedup):,}")
    print(f"  linhas no resultado:      {len(result):,}")
    print(f"  tempo:                    {elapsed:.2f}s")
    print(f"  pico de memoria (RSS):    {mem.peak_mb:.1f} MB")


if __name__ == "__main__":
    main()
