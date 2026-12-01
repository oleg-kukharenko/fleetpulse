import { dashboard } from './gen/config';
import { insertSummary, status, trimWindow, type Status } from './fleet';
import type { FleetEvent, Summary, Vehicle, WsMessage } from './types';

/**
 * Live state of the fleet: vehicles from the REST API, then summaries and
 * events from /api/v1/ws. The selected vehicle's chart window is loaded from
 * the history endpoints and kept up to date by the same stream.
 */
export class Fleet {
  vehicles = $state<Record<string, Vehicle>>({});
  last = $state<Record<string, Summary>>({});
  windows = $state<Record<string, Summary[]>>({});
  vehicleEvents = $state<Record<string, FleetEvent[]>>({});
  recent = $state<FleetEvent[]>([]);
  selected = $state<string | null>(null);
  connected = $state(false);
  now = $state(Date.now());

  #ws: WebSocket | null = null;
  #timer: ReturnType<typeof setInterval> | null = null;

  list = $derived(
    Object.values(this.vehicles).sort(
      (a, b) => Number(a.is_simulated) - Number(b.is_simulated) || a.name.localeCompare(b.name),
    ),
  );

  statusOf(id: string): Status {
    return status(
      this.last[id],
      this.vehicleEvents[id] ?? [],
      this.now,
      dashboard.fleet.offline_after_ms,
      dashboard.fleet.alarm_ms,
    );
  }

  async start(): Promise<void> {
    await this.loadVehicles();
    this.#connect();
    this.#timer = setInterval(() => (this.now = Date.now()), 1000);
  }

  stop(): void {
    if (this.#timer) clearInterval(this.#timer);
    this.#ws?.close();
  }

  async loadVehicles(): Promise<void> {
    const r = await fetch(dashboard.api.vehicles_path);
    if (!r.ok) return;
    const body = (await r.json()) as { vehicles: Vehicle[] };
    const next: Record<string, Vehicle> = {};
    for (const v of body.vehicles) {
      next[v.id] = v;
      // Until the stream brings a summary: the last known state from the API.
      if (!this.last[v.id] && v.last_seen_at && v.position) this.last[v.id] = seed(v);
    }
    this.vehicles = next;
  }

  async select(id: string | null): Promise<void> {
    this.selected = id;
    if (!id) return;
    const since = new Date(Date.now() - dashboard.chart.window_ms).toISOString();
    const base = `${dashboard.api.vehicles_path}/${id}`;
    const [s, e] = await Promise.all([
      fetch(`${base}/summaries?since=${encodeURIComponent(since)}`).then((r) => r.json()),
      fetch(`${base}/events?since=${encodeURIComponent(since)}`).then((r) => r.json()),
    ]);
    let w = this.windows[id] ?? [];
    for (const x of (s as { summaries: Summary[] }).summaries) w = insertSummary(w, x);
    this.windows[id] = trimWindow(w, Date.now(), dashboard.chart.window_ms);
    const known = new Set((this.vehicleEvents[id] ?? []).map((x) => x.id));
    const loaded = (e as { events: FleetEvent[] }).events.filter((x) => !known.has(x.id));
    this.vehicleEvents[id] = [...loaded, ...(this.vehicleEvents[id] ?? [])].sort(
      (a, b) => Date.parse(a.time) - Date.parse(b.time),
    );
  }

  #connect(): void {
    const proto = location.protocol === 'https:' ? 'wss' : 'ws';
    const ws = new WebSocket(`${proto}://${location.host}${dashboard.api.ws_path}`);
    this.#ws = ws;
    ws.onopen = () => (this.connected = true);
    ws.onclose = () => {
      this.connected = false;
      setTimeout(() => this.#connect(), dashboard.api.ws_reconnect_ms);
    };
    ws.onmessage = (m) => this.#onMessage(JSON.parse(m.data as string) as WsMessage);
  }

  #onMessage(m: WsMessage): void {
    if (m.type === 'summary') {
      const s = m.data;
      if (!this.vehicles[s.vehicle_id]) void this.loadVehicles(); // a new vehicle registered
      const prev = this.last[s.vehicle_id];
      if (!prev || Date.parse(prev.time) <= Date.parse(s.time)) this.last[s.vehicle_id] = s;
      const w = insertSummary(this.windows[s.vehicle_id] ?? [], s);
      this.windows[s.vehicle_id] = trimWindow(w, Date.now(), dashboard.chart.window_ms);
    } else {
      const e = m.data;
      const list = this.vehicleEvents[e.vehicle_id] ?? [];
      this.vehicleEvents[e.vehicle_id] = [...list, e].filter(
        (x) => Date.now() - Date.parse(x.time) < dashboard.chart.window_ms,
      );
      this.recent = [e, ...this.recent].slice(0, dashboard.fleet.recent_events);
    }
  }
}

/** A placeholder summary from the vehicle list (position, trip state, last contact). */
function seed(v: Vehicle): Summary {
  return {
    vehicle_id: v.id, time: v.last_seen_at!, lat: v.position?.lat, lon: v.position?.lon,
    speed_mps: v.position?.speed_mps ?? 0, heading_deg: 0, gps_simulated: v.position?.simulated ?? false,
    a_long_min: 0, a_long_max: 0, a_long_mean: 0, a_lat_min: 0, a_lat_max: 0, a_lat_mean: 0, a_peak: 0,
    trip_state: v.trip_state ?? 'IDLE', ignition: false, calibrated: false, demo_mode: false,
  };
}
