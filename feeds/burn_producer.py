#!/usr/bin/env python3
"""burn_producer — snapshot file -> "burn" feed snapshot.

Reads a burn-data.tsv (see consoles/burn.sh for the format) and publishes it
verbatim plus a parsed view. A month total is served only if the snapshot
carries one; otherwise null = UNMEASURED, and components are never summed.

Config: BURN_SRC (default ./burn-data.tsv beside this file),
        FEED_DATA_DIR / FEED_PUSH_SSH (see publish.py), BURN_TTL (default 3600)
"""
import os
import time

from publish import publish

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.environ.get("BURN_SRC", os.path.join(HERE, "burn-data.tsv"))
TTL = int(os.environ.get("BURN_TTL", "3600"))


def parse(text):
    head, _, tail = text.partition("\n==\n")
    kv = {}
    for line in head.splitlines():
        if "|" in line:
            k, v = line.split("|", 1)
            kv[k.strip()] = v.strip()
    components = []
    for line in tail.splitlines():
        if "|" in line:
            parts = [p.strip() for p in line.split("|")]
            components.append({"name": parts[0],
                               "amount": parts[1] if len(parts) > 1 else "",
                               "note": parts[2] if len(parts) > 2 else ""})
    return {
        "as_of": kv.get("as_of"),
        "trigger": kv.get("trigger"),
        "mtd_total": kv.get("mtd_total") or None,
        "basis": kv.get("basis"),
        "components": components,
        "tsv": text,
    }


def main():
    with open(SRC) as f:
        payload = parse(f.read())
    snap = {"produced_at": time.time(), "producer": "burn_producer",
            "ttl_seconds": TTL, "payload": payload}
    print(publish("burn", snap), "produced_at", snap["produced_at"])


if __name__ == "__main__":
    main()
