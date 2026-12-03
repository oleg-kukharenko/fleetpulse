# ADR 0003 — `boot_id` and server-side clock anchors

- Status: accepted (changes the protocol of spec v1.2 §6.13 and schema §8.3)
- Date: 2026-11-30

## Context

The device has no RTC: records carry `uptime_ms`, and the gateway supplies
`clock_offset_ms = epoch − uptime` per batch. The original design had two
defects:

1. Summaries were deduplicated by `UNIQUE (vehicle_id, time)` with
   `time = uptime + clock_offset_ms`. Every reconnect sends a new
   `CMD_TIME_SYNC`, and the offset differs by milliseconds. A replayed
   summary gets a different `time` and is stored twice: at-least-once
   delivery breaks idempotency.
2. The flash outbox (P1) replays records from a previous boot. Their uptime
   belongs to that boot, while the batch offset belongs to the current one,
   so their time is wrong.

## Decision

- The device keeps `boot_id`, a counter in NVS incremented on every boot
  (scoped by `seq_epoch`). It is a field of `Summary` (21), `Event` (14) and
  `DeviceInfo` (9). `TelemetryBatch.boot_id` (8) names the boot that
  `clock_offset_ms` belongs to.
- The server keeps a clock anchor per `(vehicle_id, seq_epoch, boot_id)` in
  table `clock_anchors(offset_ms, source, created_at)`. The first value seen
  is stored (`INSERT … ON CONFLICT DO NOTHING`) and never changes; every
  record of that boot gets `time = uptime_ms + anchor.offset_ms`.
  `source = gateway` when the batch carries an offset for that boot;
  `source = estimated` when records of a boot arrive without one
  (`received_at − max uptime of that boot in the batch`), so the UI can mark
  approximate times.
- Summary identity becomes `(vehicle_id, seq_epoch, summary_seq)`; the
  hypertable constraint is `UNIQUE (vehicle_id, seq_epoch, summary_seq, time)`
  (Timescale requires the partitioning column). Because `time` is
  deterministic per record, a replay produces the identical key.
- Events keep `UNIQUE (vehicle_id, seq_epoch, device_seq)`; their time uses
  the same anchor.

## Consequences

- Replays and reconnects cannot create duplicates; timestamps are stable.
- An estimated anchor stays estimated (first value wins) — accepted for a
  demo; a later GPS-UTC anchor from the device is a possible refinement.
- One NVS write per boot.
