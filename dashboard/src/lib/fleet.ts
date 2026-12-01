import type { FleetEvent, Summary } from './types';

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

/** Linear position between two fixes for the marker animation (t in 0..1). */
export function lerp(a: [number, number], b: [number, number], t: number): [number, number] {
  const k = Math.min(1, Math.max(0, t));
  return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k];
}
