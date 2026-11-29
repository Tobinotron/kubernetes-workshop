"""In-cluster traffic client.

Sends a request to the Service every INTERVAL seconds, each on a NEW TCP
connection, and prints one line per request plus a summary every SUMMARY_EVERY
seconds. Read it with:  kubectl -n "$NS" logs -f deploy/client
"""

import json
import os
import statistics
import time
import urllib.error
import urllib.request
from collections import Counter
from datetime import datetime

URL = os.getenv("TARGET_URL", "http://api/api/info")
INTERVAL = float(os.getenv("INTERVAL", "0.5"))
TIMEOUT = float(os.getenv("TIMEOUT", "2"))
SUMMARY_EVERY = float(os.getenv("SUMMARY_EVERY", "10"))
QUIET = os.getenv("QUIET", "false").lower() == "true"  # only print summaries


def one_request():
    start = time.perf_counter()
    req = urllib.request.Request(URL, headers={"Connection": "close"})
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            body = json.loads(resp.read() or b"{}")
            status = resp.status
    except urllib.error.HTTPError as exc:
        status, body = exc.code, {}
    except Exception as exc:  # timeout, connection refused, DNS failure, ...
        status, body = type(exc).__name__, {}
    ms = (time.perf_counter() - start) * 1000
    return status, ms, body.get("version", "-"), body.get("pod", "-")


def main():
    print(f"client: target={URL} interval={INTERVAL}s timeout={TIMEOUT}s", flush=True)
    window_start = time.time()
    pods, versions, statuses, latencies = Counter(), Counter(), Counter(), []
    while True:
        status, ms, version, pod = one_request()
        pods[pod] += 1
        versions[version] += 1
        statuses[str(status)] += 1
        latencies.append(ms)
        if not QUIET:
            ts = datetime.now().strftime("%H:%M:%S")
            print(f"{ts} status={status} latency={ms:6.0f}ms version={version} pod={pod}", flush=True)

        if time.time() - window_start >= SUMMARY_EVERY:
            total = sum(statuses.values())
            ok = statuses.get("200", 0)
            p95 = statistics.quantiles(latencies, n=20)[-1] if len(latencies) >= 2 else latencies[0]
            print(
                f"--- last {SUMMARY_EVERY:.0f}s: {total} requests, {total - ok} failed, "
                f"p50={statistics.median(latencies):.0f}ms p95={p95:.0f}ms\n"
                f"    status:   {dict(statuses)}\n"
                f"    versions: {dict(versions)}\n"
                f"    pods:     {dict(pods)}",
                flush=True,
            )
            window_start = time.time()
            pods, versions, statuses, latencies = Counter(), Counter(), Counter(), []
        time.sleep(INTERVAL)


if __name__ == "__main__":
    main()
