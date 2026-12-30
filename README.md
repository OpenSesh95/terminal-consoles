# Terminal Consoles

🎯 **TL;DR** — A suite of dumb, honest terminal screens (agenda · spend burn · monitor wire · node vitals · all-nodes) fed by tiny producer snapshots over a stdlib-only feed service. Producer → feed file → terminal view: consoles never touch a source system, cost nothing at rest, print their data's age on their face, and say **UNMEASURED** instead of inventing a number.

## 🖥️ The consoles · 5 screens + launcher
- **📅 agenda** — today + tomorrow on one screen; macOS Calendar producer, cache fallback with age printed.
- **🔥 burn** — month-to-date spend vs a review trigger, with dated components. No total in the snapshot → `UNMEASURED`; components are never summed.
- **📡 wire** — monitor lanes + live items + digest; reactions (ack · flag · deep-dive) write only its own outbox JSONL for an external sync to apply.
- **🧭 node-console** — this node's vitals: uptime, disk, memory, optional HTTP service checks, local inference models, agent list, log tail.
- **🌐 nodes** — every host on one screen via one-shot SSH vitals; a silent host prints `OFFLINE` with its role.
- **🚀 launch** — tmux menu: pick a number, land in that console; detach (Ctrl-B, D) and it keeps running.

## 🏗️ Architecture

Producers write snapshot envelopes into the feed data dir on their own cadence; `feed_service.py` serves only allow-listed names, and each console pulls its feed, prints the data's age, and falls back to its local cache when the feed is down.

```mermaid
flowchart LR
  subgraph Producers["⏱️ Producers (own cadence)"]
    A[Calendar via osascript<br/>agenda_producer.sh]
    B[burn-data.tsv<br/>burn_producer.py]
    C[monitor live.json<br/>wire_producer.py]
  end
  A -->|snapshot envelope<br/>tmp + rename| D[(feed data dir<br/>agenda · burn · wire .json)]
  B --> D
  C --> D
  D --> E[feed_service.py<br/>stdlib HTTP · allow-listed names]
  E -->|GET /suite/name<br/>age + rtt printed| F[📅 agenda]
  E --> G[🔥 burn]
  E --> H[📡 wire]
  H -->|reactions only| I[(wire-outbox.jsonl)]
  I -.->|external sync applies| J[your system of record]
```

- `feeds/agenda_producer.sh`, `feeds/burn_producer.py`, `feeds/wire_producer.py` — producers; `feeds/publish.py` writes tmp-then-rename locally or over `FEED_PUSH_SSH`
- `feeds/feed_service.py` — `GET /suite/<name>` and `/suite/health`, names limited to `FEED_ENDPOINTS`
- `consoles/lib.sh` `fetch_feed` — pull, envelope check, cache in `$CONSOLES_DIR`; `consoles/agenda.sh`, `burn.sh`, `wire.sh` render it
- `consoles/node-console.sh` and `consoles/nodes.sh` (one-shot SSH) read vitals directly, not through the feed; `consoles/launch.sh` is the tmux menu

The contract behind it — envelope shape, rendering rules, interaction grammar, guardrails — is [docs/PATTERN.md](docs/PATTERN.md).

## 🛡️ Safety model
- **Read-only by default** — gauges write nothing but their cache; the one writing console writes only its own outbox file. No sends, posts, or purchases from a console.
- **Loopback by default** — the feed service binds `127.0.0.1` unless you deliberately set `FEED_HOST`; it serves only allow-listed snapshot names (`FEED_ENDPOINTS`), never arbitrary paths.
- **No credentials anywhere** — configuration is environment-only (see `.env.example`); SSH pushes use your existing `~/.ssh/config` aliases in BatchMode.
- **Honesty rules are code, not vibes** — stale data announces its age, a down feed announces the cache fallback, missing values print `UNMEASURED`, and the smoke test asserts all three.
- **Sample data only** — `examples/` ships synthetic snapshots; `.gitignore` excludes live feeds, caches, and outboxes.

## 🚀 Usage

```bash
git clone https://github.com/OpenSesh95/terminal-consoles.git
cd terminal-consoles

# 1) try it with sample data (no setup, throwaway state)
bash tests/smoke.sh

# 2) run the feed service (loopback; set FEED_HOST deliberately to expose)
FEED_DATA_DIR=$PWD/feeds/data python3 feeds/feed_service.py &

# 3) publish snapshots from the samples, then look at the screens
BURN_SRC=examples/burn-data.tsv FEED_DATA_DIR=$PWD/feeds/data python3 feeds/burn_producer.py
WIRE_SRC=examples/live.json     FEED_DATA_DIR=$PWD/feeds/data python3 feeds/wire_producer.py
bash consoles/burn.sh --once     # one frame; drop --once for the live screen
bash consoles/wire.sh --once
bash consoles/node-console.sh --once

# 4) the full suite in tmux
bash consoles/launch.sh
```

**⚙️ Configuration** — environment only, all optional: `CONSOLES_DIR` (state dir, default `~/consoles`) · `TERMINAL_FEED_BASE` (default `http://127.0.0.1:8795`) · `FEED_HOST` / `FEED_PORT` / `FEED_DATA_DIR` / `FEED_ENDPOINTS` · producer push mode `FEED_PUSH_SSH=<ssh-alias>` + `FEED_REMOTE_DIR` (snapshot streamed over ssh, renamed into place atomically) · `NODES="web:frontend,db:database"` · `NODE_SERVICES="api=http://127.0.0.1:8080/health"`. See `.env.example` and each script's header.

**⏱️ Scheduling** — producers run on whatever timer you already trust: systemd units + timer in `feeds/systemd/`, cron, launchd, or the tmux loop in `feeds/agenda-producer-loop.sh` (macOS Calendar privacy consent is the reason that one exists). `feeds/loadtest.sh` measures the feed service under sustained + burst pulls.

**🧪 Tests** — end-to-end smoke in a throwaway environment: producers → feed service → every console renders `--once`, plus the honesty assertions (unmeasured total, announced cache fallback, traversal refused):

```bash
bash tests/smoke.sh   # SMOKE PASS
```

**📄 License** — Apache-2.0. See [LICENSE](LICENSE).
