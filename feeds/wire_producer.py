#!/usr/bin/env python3
"""wire_producer — a monitor's live.json -> "wire" feed snapshot.

Reads the monitor daemon's own live.json (shape: {"generated_at": ...,
"feeds": [{"id", "status", "as_of", "items": [...]}, ...]}) and publishes it.
Anything the monitor does not structure is served as UNMEASURED — never
invented downstream.

Config: WIRE_SRC (path to live.json, required),
        FEED_DATA_DIR / FEED_PUSH_SSH (see publish.py), WIRE_TTL (default 120)
"""
import json
import os
import sys
import time

from publish import publish

TTL = int(os.environ.get("WIRE_TTL", "120"))


def main():
    src = os.environ.get("WIRE_SRC")
    if not src:
        sys.stderr.write("WIRE_SRC is not set (path to the monitor live.json)\n")
        raise SystemExit(2)
    with open(src) as f:
        live = json.load(f)
    snap = {
        "produced_at": time.time(),
        "producer": "wire_producer",
        "ttl_seconds": TTL,
        "payload": {"live": live, "digest": "UNMEASURED"},
    }
    print(publish("wire", snap), "produced_at", snap["produced_at"])


if __name__ == "__main__":
    main()
