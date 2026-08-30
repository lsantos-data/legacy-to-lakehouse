"""
Utilitario de medicao pro benchmark Pandas vs PySpark.
"""
import threading
import time

import psutil


class MemoryWatcher:
    """
    Amostra o RSS do processo atual em intervalos curtos, num thread
    separado, e guarda o pico observado. Nao e um profiler de precisao
    (nao isola so a operacao medida de outras alocacoes do processo),
    mas basta pra comparar a ordem de grandeza entre Pandas e PySpark
    rodando a MESMA transformacao — e por isso cada benchmark roda como
    processo separado, pra nao vazar memoria residual de um pro outro.
    """

    def __init__(self, interval: float = 0.2):
        self.interval = interval
        self._peak_rss = 0
        self._stop = threading.Event()
        self._thread = None
        self._process = psutil.Process()

    def _watch(self):
        while not self._stop.is_set():
            rss = self._process.memory_info().rss
            self._peak_rss = max(self._peak_rss, rss)
            time.sleep(self.interval)

    def __enter__(self):
        self._thread = threading.Thread(target=self._watch, daemon=True)
        self._thread.start()
        return self

    def __exit__(self, *exc):
        self._stop.set()
        self._thread.join()

    @property
    def peak_mb(self) -> float:
        return self._peak_rss / (1024 * 1024)
