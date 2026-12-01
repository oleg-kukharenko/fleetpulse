import { describe, expect, it } from 'vitest';
import { insertSummary, lerp, status, trimWindow } from './fleet';
import type { FleetEvent, Summary } from './types';

const s = (t: number, trip = 'IN_TRIP'): Summary => ({
  vehicle_id: 'v', time: new Date(t).toISOString(), speed_mps: 10, heading_deg: 0, gps_simulated: false,
  a_long_min: 0, a_long_max: 0, a_long_mean: 0, a_lat_min: 0, a_lat_max: 0, a_lat_mean: 0, a_peak: 0,
  trip_state: trip, ignition: true, calibrated: true, demo_mode: false,
});
const ev = (t: number, severity: string): FleetEvent => ({
  id: 'e', vehicle_id: 'v', time: new Date(t).toISOString(), type: 'IMPACT', severity, injected: false,
});

describe('fleet', () => {
  it('trims the chart window', () => {
    const list = [s(1000), s(2000), s(3000)];
    expect(trimWindow(list, 3500, 2000).map((x) => Date.parse(x.time))).toEqual([2000, 3000]);
  });
  it('inserts in order and ignores duplicates', () => {
    let list = [s(1000), s(3000)];
    list = insertSummary(list, s(2000));
    list = insertSummary(list, s(2000));
    list = insertSummary(list, s(4000));
    expect(list.map((x) => Date.parse(x.time))).toEqual([1000, 2000, 3000, 4000]);
  });
  it('derives the status', () => {
    const now = 100_000;
    expect(status(undefined, [], now, 10_000, 30_000)).toBe('offline');
    expect(status(s(now - 20_000), [], now, 10_000, 30_000)).toBe('offline');
    expect(status(s(now - 1000), [ev(now - 5000, 'CRITICAL')], now, 10_000, 30_000)).toBe('alarm');
    expect(status(s(now - 1000), [ev(now - 5000, 'WARN')], now, 10_000, 30_000)).toBe('trip');
    expect(status(s(now - 1000, 'IDLE'), [], now, 10_000, 30_000)).toBe('parked');
  });
  it('interpolates positions', () => {
    expect(lerp([0, 0], [10, 20], 0.5)).toEqual([5, 10]);
    expect(lerp([0, 0], [10, 20], 2)).toEqual([10, 20]);
  });
});
