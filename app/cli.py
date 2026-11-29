"""Small helper for talking to the API from inside the cluster.

Run it in the client Pod, which already has the image:
  kubectl -n "$NS" exec deploy/client -- python cli.py info
  kubectl -n "$NS" exec deploy/client -- python cli.py add "Great lecture"
  kubectl -n "$NS" exec deploy/client -- python cli.py list
  kubectl -n "$NS" exec deploy/client -- python cli.py watch /api/feedback
  kubectl -n "$NS" exec deploy/client -- python cli.py tcp postgres 5432
"""

import json
import os
import socket
import sys
import time
import urllib.error
import urllib.request

BASE = os.getenv("API_URL", "http://api")


def request(path, data=None):
    body = json.dumps(data).encode() if data is not None else None
    req = urllib.request.Request(BASE + path, data=body, method="POST" if body else "GET",
                                 headers={"Content-Type": "application/json", "Connection": "close"})
    try:
        with urllib.request.urlopen(req, timeout=5) as resp:
            return resp.status, json.loads(resp.read() or b"{}")
    except urllib.error.HTTPError as exc:
        return exc.code, json.loads(exc.read() or b"{}")
    except Exception as exc:
        return type(exc).__name__, {}


def main(args):
    cmd = args[0] if args else "help"
    if cmd == "info":
        print(json.dumps(request("/api/info")[1], indent=2))
    elif cmd == "get" and len(args) == 2:
        status, body = request(args[1])
        print(status, json.dumps(body))
    elif cmd == "add" and len(args) == 2:
        status, body = request("/api/feedback", {"text": args[1]})
        print(status, json.dumps(body))
    elif cmd == "list":
        status, body = request("/api/feedback")
        if status != 200:
            print(status, json.dumps(body))
            return 1
        for r in body["records"]:
            print(f"#{r['id']:<4} {r['created_at'][:19]}  {r['text']}  (via {r['created_by']})")
        print(f"({len(body['records'])} records, served by {body['served_by']})")
    elif cmd == "watch" and len(args) >= 2:
        interval = float(args[2]) if len(args) > 2 else 1.0
        while True:
            start = time.perf_counter()
            status, body = request(args[1])
            ms = (time.perf_counter() - start) * 1000
            detail = body.get("detail", "") if isinstance(body, dict) else ""
            print(f"{time.strftime('%H:%M:%S')} {status} {ms:5.0f}ms {detail}", flush=True)
            time.sleep(interval)
    elif cmd == "tcp" and len(args) == 3:
        try:
            with socket.create_connection((args[1], int(args[2])), timeout=3):
                print(f"OPEN: TCP connection to {args[1]}:{args[2]} succeeded")
        except OSError as exc:
            print(f"BLOCKED/FAILED: {args[1]}:{args[2]}: {exc}")
            return 1
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
