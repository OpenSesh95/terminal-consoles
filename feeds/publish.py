"""publish — how a producer snapshot reaches the feed service's data dir.

Two modes, chosen by environment:
  FEED_DATA_DIR   write <name>.json there directly (same host as the service)
  FEED_PUSH_SSH   ssh target (alias from ~/.ssh/config); the snapshot is
                  streamed over ssh and renamed into place atomically in
                  FEED_REMOTE_DIR (default ~/suite-feeds/data) on that host.
FEED_PUSH_SSH wins when both are set. Writes are always tmp-then-rename, so
the service never reads a half-written snapshot.
"""
import json
import os
import subprocess
import sys


def publish(name, snapshot):
    data = json.dumps(snapshot)
    target = os.environ.get("FEED_PUSH_SSH")
    if target:
        remote_dir = os.environ.get("FEED_REMOTE_DIR", "~/suite-feeds/data")
        remote = (f"mkdir -p {remote_dir} && cat > {remote_dir}/{name}.json.tmp "
                  f"&& mv {remote_dir}/{name}.json.tmp {remote_dir}/{name}.json")
        p = subprocess.run(
            ["ssh", "-o", "BatchMode=yes", target, remote],
            input=data.encode(), capture_output=True, timeout=60)
        if p.returncode != 0:
            sys.stderr.write(p.stderr.decode()[-500:])
            raise SystemExit(1)
        return f"pushed {name} via ssh {target}"
    here = os.path.dirname(os.path.abspath(__file__))
    data_dir = os.environ.get("FEED_DATA_DIR", os.path.join(here, "data"))
    os.makedirs(data_dir, exist_ok=True)
    tmp = os.path.join(data_dir, name + ".json.tmp")
    with open(tmp, "w") as f:
        f.write(data)
    os.replace(tmp, os.path.join(data_dir, name + ".json"))
    return f"wrote {name} to {data_dir}"
