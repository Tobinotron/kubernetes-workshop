"""Bounded CPU load generator (Lab 3).

Sends RATE requests per second to /api/work?ms=WORK_MS for DURATION seconds,
then exits. Open loop: the rate stays constant even when the API slows down,
so rising latency is visible instead of hidden.

CPU demand on the API is roughly RATE * WORK_MS / 1000 cores, plus overhead.
"""

import os
import statistics
import threading
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime

BASE = os.getenv("API_URL", "http://api")
RATE = float(os.getenv("RATE", "5"))
WORK_MS = int(os.getenv("WORK_MS", "30"))
DURATION = float(os.getenv("DURATION", "240"))
TIMEOUT = float(os.getenv("TIMEOUT", "5"))
SUMMARY_EVERY = float(os.getenv("SUMMARY_EVERY", "10"))
MAX_IN_FLIGHT = int(os.getenv("MAX_IN_FLIGHT", "50"))

URL = f"{BASE}/api/work?ms={WORK_MS}"
lock = threading.Lock()
window = {"ok": 0, "failed": 0, "latencies": [], "pods": set()}


def one_request():
    start = time.perf_counter()
    try:
        req = urllib.request.Request(URL, headers={"Connection": "close"})
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            pod = resp.headers.get("X-Served-By", "-")
            ok = resp.status == 200
    except (urllib.error.URLError, OSError):
        pod, ok = "-", False
    ms = (time.perf_counter() - start) * 1000
    with lock:
        window["ok" if ok else "failed"] += 1
        window["latencies"].append(ms)
        window["pods"].add(pod)


def summary(elapsed):
    with lock:
        lat = window["latencies"]
        ok, failed, pods = window["ok"], window["failed"], len(window["pods"] - {"-"})
        window.update(ok=0, failed=0, latencies=[], pods=set())
    if not lat:
        return
    p95 = statistics.quantiles(lat, n=20)[-1] if len(lat) >= 2 else lat[0]
    print(f"{datetime.now():%H:%M:%S} t={elapsed:4.0f}s ok={ok} failed={failed} "
          f"p50={statistics.median(lat):.0f}ms p95={p95:.0f}ms pods_seen={pods}", flush=True)


def main():
    print(f"loadgen: {RATE} req/s to {URL} for {DURATION:.0f}s "
          f"(about {RATE * WORK_MS:.0f}m CPU of work)", flush=True)
    start = next_summary = time.time()
    in_flight = threading.BoundedSemaphore(MAX_IN_FLIGHT)
    skipped = 0

    def run():
        try:
            one_request()
        finally:
            in_flight.release()

    with ThreadPoolExecutor(max_workers=MAX_IN_FLIGHT) as pool:
        n = 0
        while (now := time.time()) - start < DURATION:
            if in_flight.acquire(blocking=False):
                pool.submit(run)
            else:
                skipped += 1  # API too slow: don't pile up unbounded requests
            n += 1
            if now >= next_summary + SUMMARY_EVERY:
                summary(now - start)
                next_summary = now
            time.sleep(max(0.0, start + n / RATE - time.time()))
    summary(time.time() - start)
    print(f"loadgen: done after {DURATION:.0f}s, skipped={skipped}", flush=True)


if __name__ == "__main__":
    main()
