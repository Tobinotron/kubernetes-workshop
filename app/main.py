"""Campus Feedback API.

A deliberately small app whose only job is to make Kubernetes behaviour visible:
  * every response says which version and which Pod served it
  * health endpoints can be broken on purpose (per container, via files in /tmp)
  * a bounded CPU endpoint drives autoscaling
  * feedback records live in PostgreSQL, so persistence can be tested
"""

import logging
import os
import socket
import time
import uuid
from contextlib import contextmanager

import psycopg
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field

# --- configuration --------------------------------------------------------
# Baked into the image at build time (see Dockerfile build args).
VERSION = os.getenv("APP_VERSION", "dev")
FAULT = os.getenv("APP_FAULT", "")  # "never-ready" => readiness never succeeds
COLOR = os.getenv("APP_COLOR", "#2563eb")

# Injected by Kubernetes (downward API, ConfigMap, Secret).
POD_NAME = os.getenv("POD_NAME", socket.gethostname())
POD_UID = os.getenv("POD_UID", "unknown")
NODE_NAME = os.getenv("NODE_NAME", "unknown")
BANNER = os.getenv("BANNER", "Welcome to Campus Feedback")
STARTUP_DELAY = float(os.getenv("STARTUP_DELAY_SECONDS", "0"))

DB_DSN = (
    f"host={os.getenv('DB_HOST', 'postgres')} "
    f"port={os.getenv('DB_PORT', '5432')} "
    f"dbname={os.getenv('DB_NAME', 'feedback')} "
    f"user={os.getenv('DB_USER', 'feedback')} "
    f"password={os.getenv('DB_PASSWORD', '')} "
    "connect_timeout=2"
)

# Files used to break probes for ONE container on purpose:
#   kubectl exec <pod> -- touch /tmp/fail-readiness
# They live in the container's writable layer, so a container restart
# (new container from the same image) starts without them.
FAIL_READINESS_FILE = "/tmp/fail-readiness"
FAIL_LIVENESS_FILE = "/tmp/fail-liveness"

MAX_WORK_MS = 1000
MAX_ALLOC_MB = 512

# A new ID per container start. Same Pod + new container => new CONTAINER_ID.
CONTAINER_ID = uuid.uuid4().hex[:8]
STARTED_AT = time.time()

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("campus")

app = FastAPI(title="Campus Feedback", version=VERSION)


def identity() -> dict:
    return {
        "version": VERSION,
        "pod": POD_NAME,
        "pod_uid": POD_UID,
        "node": NODE_NAME,
        "container_id": CONTAINER_ID,
        "uptime_seconds": round(time.time() - STARTED_AT, 1),
    }


@app.middleware("http")
async def add_identity_and_log(request: Request, call_next):
    start = time.perf_counter()
    response = await call_next(request)
    response.headers["X-Served-By"] = POD_NAME
    response.headers["X-App-Version"] = VERSION
    if not request.url.path.startswith("/healthz"):
        ms = (time.perf_counter() - start) * 1000
        log.info("%s %s -> %s in %.0fms", request.method, request.url.path, response.status_code, ms)
    return response


log.info("starting version=%s pod=%s container=%s startup_delay=%ss fault=%r",
         VERSION, POD_NAME, CONTAINER_ID, STARTUP_DELAY, FAULT or None)


# --- database -------------------------------------------------------------
@contextmanager
def db():
    # One short-lived connection per request: simple, and it reconnects on its own
    # after the database Pod is replaced.
    try:
        conn = psycopg.connect(DB_DSN, autocommit=True)
    except psycopg.OperationalError as exc:
        log.warning("database unavailable: %s", str(exc).strip().splitlines()[0])
        raise HTTPException(503, detail=f"database unavailable (served by {POD_NAME})")
    try:
        conn.execute(
            """CREATE TABLE IF NOT EXISTS feedback (
                   id         SERIAL PRIMARY KEY,
                   text       TEXT NOT NULL,
                   created_by TEXT NOT NULL,
                   created_at TIMESTAMPTZ NOT NULL DEFAULT now())"""
        )
        yield conn
    finally:
        conn.close()


class FeedbackIn(BaseModel):
    text: str = Field(min_length=1, max_length=500)


# --- API ------------------------------------------------------------------
@app.get("/api/info")
def info():
    return {**identity(), "banner": BANNER}


@app.get("/api/feedback")
def list_feedback():
    with db() as conn:
        rows = conn.execute(
            "SELECT id, text, created_by, created_at FROM feedback ORDER BY id DESC LIMIT 50"
        ).fetchall()
    return {
        "served_by": POD_NAME,
        "records": [
            {"id": r[0], "text": r[1], "created_by": r[2], "created_at": r[3].isoformat()}
            for r in rows
        ],
    }


@app.post("/api/feedback", status_code=201)
def add_feedback(item: FeedbackIn):
    with db() as conn:
        row = conn.execute(
            "INSERT INTO feedback (text, created_by) VALUES (%s, %s) RETURNING id",
            (item.text, POD_NAME),
        ).fetchone()
    return {"id": row[0], "served_by": POD_NAME}


@app.get("/api/work")
def work(ms: int = 200):
    """Burn CPU for a bounded time. Used to drive the HorizontalPodAutoscaler."""
    ms = max(1, min(ms, MAX_WORK_MS))
    deadline = time.perf_counter() + ms / 1000
    n = 0
    while time.perf_counter() < deadline:
        n += 1
    return {"worked_ms": ms, "iterations": n, "pod": POD_NAME}


@app.get("/api/alloc")
def alloc(mb: int = 50):
    """Allocate memory briefly. Above the container's memory limit => OOMKilled.
    Instructor demonstration only (Lab 3)."""
    mb = max(1, min(mb, MAX_ALLOC_MB))
    data = b"x" * (mb * 1024 * 1024)  # bytes are written, so the memory is really used
    time.sleep(1)
    size = len(data)
    del data
    return {"allocated_mb": size // (1024 * 1024), "pod": POD_NAME}


# --- health ---------------------------------------------------------------
def started() -> bool:
    return time.time() - STARTED_AT >= STARTUP_DELAY


@app.get("/healthz/startup")
def startup_probe():
    if not started():
        raise HTTPException(503, detail="still starting")
    return {"status": "started"}


@app.get("/healthz/ready")
def readiness_probe():
    # Readiness answers: "should this Pod receive traffic right now?"
    if not started():
        raise HTTPException(503, detail="still starting")
    if FAULT == "never-ready":
        raise HTTPException(503, detail="not ready")
    if os.path.exists(FAIL_READINESS_FILE):
        raise HTTPException(503, detail="readiness disabled by operator")
    return {"status": "ready"}


@app.get("/healthz/live")
def liveness_probe():
    # Liveness answers: "is this process stuck beyond repair?" It must NOT depend on
    # the database: a DB outage would otherwise restart every API container.
    if os.path.exists(FAIL_LIVENESS_FILE):
        raise HTTPException(503, detail="liveness disabled by operator")
    return {"status": "alive"}


# --- browser page ---------------------------------------------------------
PAGE = """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Campus Feedback</title>
<style>
 body{font-family:system-ui,sans-serif;max-width:640px;margin:2rem auto;padding:0 1rem;color:#111}
 .banner{background:__COLOR__;color:#fff;padding:1rem;border-radius:8px;font-size:1.2rem}
 .meta{font-family:ui-monospace,monospace;font-size:.85rem;background:#f3f4f6;padding:.75rem;border-radius:8px;margin:1rem 0}
 form{display:flex;gap:.5rem} input{flex:1;padding:.5rem} button{padding:.5rem 1rem}
 li{margin:.25rem 0} small{color:#666}
</style></head><body>
<div class="banner">__BANNER__</div>
<div class="meta">version: __VERSION__<br>pod: __POD__<br>node: __NODE__<br>container: __CONTAINER__</div>
<form id="f"><input id="t" placeholder="Your feedback" maxlength="500" required><button>Send</button></form>
<p id="err" style="color:#b91c1c"></p>
<ul id="list"></ul>
<script>
async function load(){
  const r = await fetch('/api/feedback');
  if(!r.ok){ document.getElementById('err').textContent = 'Could not load records: HTTP ' + r.status; return; }
  const d = await r.json();
  document.getElementById('list').innerHTML = d.records.map(x =>
    `<li>#${x.id} ${x.text.replace(/</g,'&lt;')} <small>via ${x.created_by}</small></li>`).join('');
}
document.getElementById('f').onsubmit = async e => {
  e.preventDefault();
  const r = await fetch('/api/feedback', {method:'POST', headers:{'Content-Type':'application/json'},
    body: JSON.stringify({text: document.getElementById('t').value})});
  if(!r.ok){ document.getElementById('err').textContent = 'Save failed: HTTP ' + r.status; return; }
  document.getElementById('t').value=''; load();
};
load();
</script></body></html>"""


@app.get("/", response_class=HTMLResponse)
def index():
    html = PAGE
    for key, value in {
        "__COLOR__": COLOR, "__BANNER__": BANNER, "__VERSION__": VERSION,
        "__POD__": POD_NAME, "__NODE__": NODE_NAME, "__CONTAINER__": CONTAINER_ID,
    }.items():
        html = html.replace(key, value.replace("<", "&lt;"))
    return html
