import type { FleetEvent, Summary, Vehicle } from './types';

/** Status of a vehicle on the map and in the list. */
export type Status = 'alarm' | 'trip' | 'parked' | 'offline';

/** Keep the summaries of the last windowMs (sorted by time, newest last). */
export function trimWindow(list: Summary[], nowMs: number, windowMs: number): Summary[] {
  const from = nowMs - windowMs;
  let i = 0;
  while (i < list.length && Date.parse(list[i]!.time) < from) i++;
  return i === 0 ? list : list.slice(i);
}

/** Insert in time order; a summary already present (same time) is ignored. */
export function insertSummary(list: Summary[], s: Summary): Summary[] {
  const t = Date.parse(s.time);
  const last = list[list.length - 1];
  if (!last || Date.parse(last.time) < t) return [...list, s];
  if (list.some((x) => Date.parse(x.time) === t)) return list;
  return [...list, s].sort((a, b) => Date.parse(a.time) - Date.parse(b.time));
}

/**
 * offline: no summary for offlineMs; alarm: a CRITICAL event in the last
 * alarmMs; trip: IN_TRIP or STOPPING; otherwise parked.
 */
export function status(
  last: Summary | undefined,
  events: FleetEvent[],
  nowMs: number,
  offlineMs: number,
  alarmMs: number,
): Status {
  if (!last || nowMs - Date.parse(last.time) > offlineMs) return 'offline';
  if (events.some((e) => e.severity === 'CRITICAL' && nowMs - Date.parse(e.time) < alarmMs)) return 'alarm';
  return last.trip_state === 'IN_TRIP' || last.trip_state === 'STOPPING' ? 'trip' : 'parked';
}

/** Link of a vehicle: over the driver's phone, over the module's modem (phone lost), none (offline). */
export type Link = 'phone' | 'lte' | 'none';

export function link(st: Status, last: Summary | undefined, vehicleLink: string | undefined): Link {
  if (st === 'offline') return 'none';
  return (last?.link ?? vehicleLink) === 'lte' ? 'lte' : 'phone';
}

/** Linear position between two fixes for the marker animation (t in 0..1). */
export function lerp(a: [number, number], b: [number, number], t: number): [number, number] {
  const k = Math.min(1, Math.max(0, t));
  return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k];
}

/** Standard gravity, m/s² (a physical constant, not a tunable). */
const G = 9.80665;

export interface DemoImu {
  vibration_g: number;
  smooth_windows: number;
  max_gap_ms: number;
}

/**
 * Accelerations of a module in demo mode, derived from its demo-route motion:
 * longitudinal = dv/dt, lateral = v·dθ/dt (moving average over smooth_windows),
 * with a ±vibration_g band that varies per window (deterministic, from the time).
 * The bench module does not move, so its own IMU reads about zero.
 */
export function demoImu(list: Summary[], cfg: DemoImu): Summary[] {
  const raw = list.map((s, i) => {
    const p = list[i - 1];
    const dt = p ? (Date.parse(s.time) - Date.parse(p.time)) / 1000 : 0;
    if (!p || dt <= 0 || dt * 1000 > cfg.max_gap_ms) return { lon: 0, lat: 0 };
    const dh = ((((s.heading_deg - p.heading_deg) % 360) + 540) % 360) - 180;
    return { lon: (s.speed_mps - p.speed_mps) / dt / G, lat: (s.speed_mps * ((dh * Math.PI) / 180)) / dt / G };
  });
  const n = cfg.smooth_windows;
  return list.map((s, i) => {
    const win = raw.slice(Math.max(0, i - n + 1), i + 1);
    const lon = win.reduce((a, r) => a + r.lon, 0) / win.length;
    const lat = win.reduce((a, r) => a + r.lat, 0) / win.length;
    const t = Date.parse(s.time) / 1000;
    const vib = (k: number) => cfg.vibration_g * (0.5 + 0.5 * Math.abs(Math.sin(t * k)));
    const [lo1, hi1, lo2, hi2] = [vib(1.7), vib(2.3), vib(3.1), vib(0.9)];
    return {
      ...s,
      a_long_mean: lon, a_long_min: lon - lo1, a_long_max: lon + hi1,
      a_lat_mean: lat, a_lat_min: lat - lo2, a_lat_max: lat + hi2,
      a_peak: Math.hypot(Math.max(Math.abs(lon - lo1), Math.abs(lon + hi1)), Math.max(Math.abs(lat - lo2), Math.abs(lat + hi2))),
    };
  });
}

/** The vehicle's name: make and model from the fleet registry, else its module's id. */
export function vehicleName(v: Pick<Vehicle, 'name' | 'device_id' | 'license_plate'> | undefined): string {
  if (!v) return '—';
  return v.license_plate ? v.name : v.device_id;
}

/** Short label for lists and the map: the registration plate, else the module's id. */
export function vehicleShort(v: Pick<Vehicle, 'device_id' | 'license_plate'> | undefined): string {
  if (!v) return '—';
  return v.license_plate ?? v.device_id;
}
