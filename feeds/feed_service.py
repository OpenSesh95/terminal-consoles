#!/usr/bin/env python3
"""feed_service — serves producer snapshots to the terminal consoles.

Stdlib only. Producers write snapshot files atomically into the data dir;
this service only reads them. External pulls happen at the producers, on
their own cadence — consumers never touch a source system directly.

Snapshot file shape (written by producers):
  {"produced_at": <epoch>, "producer": "<name>", "ttl_seconds": <int>,
   "payload": {...}}

Endpoints:
  GET /suite/health          per-snapshot age/producer/ttl
  GET /suite/<name>          envelope + payload (name in FEED_ENDPOINTS)

Config (environment):
  FEED_HOST       bind address   (default 127.0.0.1 — set deliberately)
  FEED_PORT       bind port      (default 8795)
  FEED_DATA_DIR   snapshot dir   (default ./data beside this file)
  FEED_ENDPOINTS  comma list     (default wire,agenda,burn)
  FEED_SERVED_BY  label in responses (default hostname)
"""
import json
import os
import socket
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.environ.get("FEED_DATA_DIR", os.path.join(HERE, "data"))
HOST = os.environ.get("FEED_HOST", "127.0.0.1")
PORT = int(os.environ.get("FEED_PORT", "8795"))
ENDPOINTS = tuple(
    e.strip() for e in os.environ.get("FEED_ENDPOINTS", "wire,agenda,burn").split(",") if e.strip()
)
SERVED_BY = os.environ.get("FEED_SERVED_BY", socket.gethostname())
STARTED = time.time()


def load_snapshot(name):
    # name is allow-listed by the handler; basename is belt-and-braces.
    path = os.path.join(DATA, os.path.basename(name) + ".json")
    with open(path) as f:
        return json.load(f)


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):  # keep the journal quiet; health carries state
        pass

    def _send(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        t0 = time.perf_counter()
        path = self.path.split("?")[0].rstrip("/")
        now = time.time()
        if path == "/suite/health":
            snaps = {}
            for name in ENDPOINTS:
                try:
                    snap = load_snapshot(name)
                    snaps[name] = {
                        "produced_at": snap.get("produced_at"),
                        "age_s": round(now - float(snap.get("produced_at", 0)), 1),
                        "producer": snap.get("producer"),
                        "ttl_seconds": snap.get("ttl_seconds"),
                    }
                except Exception as e:
                    snaps[name] = {"error": type(e).__name__}
            self._send(200, {
                "endpoint": "health", "served_by": SERVED_BY,
                "served_at": now, "uptime_s": round(now - STARTED, 1),
                "snapshots": snaps,
                "serve_ms": round((time.perf_counter() - t0) * 1000, 2),
            })
            return
        if path.startswith("/suite/") and path.split("/")[-1] in ENDPOINTS:
            name = path.split("/")[-1]
            try:
                snap = load_snapshot(name)
            except FileNotFoundError:
                self._send(404, {"error": "no snapshot", "endpoint": name})
                return
            except Exception as e:
                self._send(500, {"error": type(e).__name__, "endpoint": name})
                return
            self._send(200, {
                "endpoint": name, "served_by": SERVED_BY, "served_at": now,
                "serve_ms": round((time.perf_counter() - t0) * 1000, 2),
                "produced_at": snap.get("produced_at"),
                "producer": snap.get("producer"),
                "ttl_seconds": snap.get("ttl_seconds"),
                "snapshot_age_s": round(now - float(snap.get("produced_at", 0)), 1),
                "payload": snap.get("payload"),
            })
            return
        self._send(404, {"error": "unknown path", "path": path})


if __name__ == "__main__":
    os.makedirs(DATA, exist_ok=True)
    print(f"feed_service on {HOST}:{PORT} data={DATA} endpoints={ENDPOINTS}")
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()
