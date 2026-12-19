# The pattern — producer → feed file → dumb terminal view

Every console in this suite follows one contract. It exists so a screen can
stay open all day, cost nothing at rest, and never lie about freshness.

## The shape

1. **Three parts.** A *producer* reads the source of truth (a calendar, a
   billing snapshot, a monitor's `live.json`) on its own cadence and writes
   a snapshot. A tiny *feed service* serves snapshot files over HTTP. A
   *console* is a dumb terminal view: it pulls the snapshot, renders one
   screen, and knows nothing about the source system.
2. **Snapshot envelope.** Every snapshot is
   `{"produced_at", "producer", "ttl_seconds", "payload"}`, written
   atomically (tmp file, then rename) so readers never see a half-write.
   The service wraps it with `served_at`, `snapshot_age_s` and `serve_ms`.
3. **Data contract.** The producer/operator side writes data files. A
   console writes only its own outbox (`<app>-outbox.jsonl`, one JSON
   object per act: `ts · target · action · note · via=terminal`) for an
   external sync to apply. Read-only instruments (gauges) omit the outbox,
   and say so in their header comment. Nothing else on disk is written by
   a console.
4. **Zero model tokens at rest.** A console is bash + local files + one
   HTTP pull. It never calls a model or a paid API. Rendering costs
   nothing; existing costs nothing.
5. **Freshness is printed, never implied.** Every screen carries the
   snapshot's age and where it came from (feed round-trip, or cache
   fallback, said out loud). A value with no readable source prints
   **UNMEASURED** with the missing source named — never an invented
   number, and components are never summed into a total nobody measured.

## Rendering rules

- **Width:** designed at 80 columns, legible at ~50. No line over the
  live width budget (`tput cols`, clamped 40–100); secondary fields drop
  first at narrow width; one fact per line.
- **One screen, no prose.** Header (the instrument) · body (the facts) ·
  one footer line (keys + detach). Times always carry their timezone.
- **Refresh:** passive re-render on a timer (30–60s) + `r` on demand.
  Slow sources render from a cache file with its age printed; the fetch
  runs in the background, never blocking the pane.
- **`--once`:** every console renders a single frame and exits — for
  smoke tests, screenshots, and piping into other tools.

## Interaction rules

- Number → action letter → optional note: the same keys mean the same
  thing in every console that writes.
- The confirm line names the target before the act writes to the outbox.
- An act and its effect are visibly separated: acted items show
  ◐ pending-sync until the external sync applies them.
- `p` = passive display · Ctrl-B, D detaches; the console keeps running
  in its tmux window.

## Adding a console

1. Write the producer: source → snapshot envelope → publish (local data
   dir, or ssh push to the feed host).
2. Add the endpoint name to `FEED_ENDPOINTS`.
3. Write the view: `fetch_feed <name>`, convert the payload to a local
   cache, render one screen, print freshness, `--once` supported.
4. Add a window + menu pick in `launch.sh`.
5. Verify at 100 columns and 50 columns before it ships.

## Guardrails

Consoles write only their own outbox files · no sends, posts or purchases
from a console · no sudo · a console that cannot read its source prints
UNMEASURED and keeps rendering · the feed service binds loopback unless
you deliberately set `FEED_HOST`, and serves only allow-listed snapshot
names.
