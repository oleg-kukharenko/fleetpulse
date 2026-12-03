import { dashboard } from './gen/config';
import { insertSummary, link, status, trimWindow, type Link, type Status } from './fleet';
import type { Alert, AppRelease, Driver, DriverBoard, FleetEvent, Insight, Summary, Vehicle, WsMessage } from './types';

export type Tab = 'fleet' | 'vehicle' | 'drivers' | 'alerts';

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
  alerts = $state<Alert[]>([]); // open alerts, newest first
  toasts = $state<Alert[]>([]);
  now = $state(Date.now());
  tab = $state<Tab>('fleet');
  insights = $state<Insight[]>([]);
  release = $state<AppRelease | null>(null);
  board = $state<DriverBoard | null>(null);
  selectedDriver = $state<string | null>(null);

  #ws: WebSocket | null = null;
  #timer: ReturnType<typeof setInterval> | null = null;
  #driversTimer: ReturnType<typeof setInterval> | null = null;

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

  linkOf(id: string): Link {
    return link(this.statusOf(id), this.last[id], this.vehicles[id]?.link);
  }

  async start(): Promise<void> {
    await this.loadVehicles();
    await this.loadAlerts();
    void this.loadInsights();
    void this.loadRelease();
    void this.loadDrivers();
    this.#driversTimer = setInterval(() => void this.loadDrivers(), dashboard.api.drivers_poll_ms);
    this.#connect();
    this.#timer = setInterval(() => (this.now = Date.now()), 1000);
  }

  stop(): void {
    if (this.#timer) clearInterval(this.#timer);
    if (this.#driversTimer) clearInterval(this.#driversTimer);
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

  async loadAlerts(): Promise<void> {
    const r = await fetch(`${dashboard.api.alerts_path}?open=1`);
    if (r.ok) this.alerts = ((await r.json()) as { alerts: Alert[] }).alerts;
  }

  async loadInsights(): Promise<void> {
    const r = await fetch(dashboard.api.insights_path);
    if (r.ok) this.insights = ((await r.json()) as { insights: Insight[] }).insights;
  }

  async loadRelease(): Promise<void> {
    const r = await fetch(dashboard.api.app_version_path);
    this.release = r.ok ? ((await r.json()) as AppRelease) : null;
  }

  async loadDrivers(): Promise<void> {
    const r = await fetch(dashboard.api.drivers_path);
    if (r.ok) this.board = (await r.json()) as DriverBoard;
  }

  driver(id: string | undefined): Driver | undefined {
    return id ? this.board?.drivers.find((d) => d.id === id) : undefined;
  }

  /** Who drives the vehicle: the latest summary's driver (live), else the list's. */
  driverOf(vehicleId: string): Driver | undefined {
    return this.driver(this.last[vehicleId]?.driver_id ?? this.vehicles[vehicleId]?.driver_id);
  }

  /** Show a driver's card. */
  openDriver(id: string): void {
    this.selectedDriver = id;
    this.tab = 'drivers';
  }

  insightsOf(id: string): Insight[] {
    return this.insights.filter((i) => i.vehicle_id === id);
  }

  /** Select a vehicle and show its page. */
  open(id: string): void {
    void this.select(id);
    this.tab = 'vehicle';
  }

  /** Acknowledge (admin); returns an error text or null. */
  async ack(id: string, password?: string): Promise<string | null> {
    const r = await fetch(`${dashboard.api.alerts_path}/${id}/ack`, {
      method: 'POST',
      headers: password ? { 'X-Admin-Password': password } : {},
    });
    if (r.status === 401) return 'unauthorized';
    if (!r.ok) return `Acknowledge failed: HTTP ${r.status}`;
    this.alerts = this.alerts.filter((a) => a.id !== id);
    return null;
  }

  dismissToast(id: string): void {
    this.toasts = this.toasts.filter((t) => t.id !== id);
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
    if (m.type === 'alert') {
      const a = m.data;
      this.alerts = [a, ...this.alerts];
      this.toasts = [a, ...this.toasts].slice(0, dashboard.alerts.max_toasts);
      setTimeout(() => this.dismissToast(a.id), dashboard.alerts.toast_ms);
      return;
    }
    if (m.type === 'alert_update') {
      if (m.data.acked_at) this.alerts = this.alerts.filter((a) => a.id !== m.data.id);
      return;
    }
    if (m.type === 'insight') {
      const i = m.data;
      this.insights = [i, ...this.insights.filter((x) => !(x.vehicle_id === i.vehicle_id && x.kind === i.kind))];
      return;
    }
    if (m.type === 'summary') {
      const s = m.data;
      if (!this.vehicles[s.vehicle_id]) void this.loadVehicles(); // a new vehicle registered
      const prev = this.last[s.vehicle_id];
      if (!prev || Date.parse(prev.time) <= Date.parse(s.time)) this.last[s.vehicle_id] = s;
      const w = insertSummary(this.windows[s.vehicle_id] ?? [], s);
      this.windows[s.vehicle_id] = trimWindow(w, Date.now(), dashboard.chart.window_ms);
    } else if (m.type === 'event') {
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
    trip_state: v.trip_state ?? 'IDLE', ignition: false, calibrated: false, demo_mode: false, link: v.link,
    driver_id: v.driver_id,
  };
}
