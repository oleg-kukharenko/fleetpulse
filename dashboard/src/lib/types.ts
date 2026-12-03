/** API contract of the backend (internal/live, internal/httpx). */
export interface Summary {
  vehicle_id: string;
  time: string;
  lat?: number;
  lon?: number;
  speed_mps: number;
  heading_deg: number;
  gps_simulated: boolean;
  a_long_min: number;
  a_long_max: number;
  a_long_mean: number;
  a_lat_min: number;
  a_lat_max: number;
  a_lat_mean: number;
  a_peak: number;
  trip_state: string;
  ignition: boolean;
  calibrated: boolean;
  demo_mode: boolean;
  bus?: Bus;
  link?: 'phone' | 'lte'; // the channel of the batch: the driver's phone or the module's modem
  driver_id?: string;
}

/** Vehicle bus data from the bus adapter (J1939); only the values the bus reported. */
export interface Bus {
  engine_rpm?: number;
  speed_kmh?: number;
  coolant_c?: number;
  fuel_rate_lph?: number;
  engine_hours?: number;
  fuel_used_l?: number;
  odometer_km?: number;
  frames_per_s?: number;
  active_dtcs?: number;
  dm1_lamps?: number;
  vin?: string;
}

export interface FleetEvent {
  id: string;
  vehicle_id: string;
  time: string;
  type: string;
  severity: 'INFO' | 'WARN' | 'CRITICAL' | string;
  peak_g?: number;
  injected: boolean;
}

export interface Vehicle {
  id: string;
  name: string;
  device_id: string;
  license_plate?: string;
  is_simulated: boolean;
  online: boolean;
  last_seen_at?: string;
  trip_state?: string;
  demo_mode?: boolean;
  link?: 'phone' | 'lte'; // the channel of the last upload
  driver_id?: string; // driver of the latest summary
  driver_name?: string;
  position?: { lat: number; lon: number; speed_mps?: number; simulated: boolean };
  vin?: string;
  bus?: Bus;
}

export interface Alert {
  id: string;
  created_at?: string;
  vehicle_id?: string;
  device_id?: string;
  is_simulated?: boolean;
  event_id?: string;
  rule?: string;
  severity?: string;
  message?: string;
  title?: string;
  description?: string;
  recommendation?: string;
  acked_at?: string;
}

export type WsMessage =
  | { type: 'summary'; data: Summary }
  | { type: 'event'; data: FleetEvent }
  | { type: 'alert'; data: Alert }
  | { type: 'alert_update'; data: Alert }
  | { type: 'insight'; data: Insight };

/** A prediction for one vehicle (internal/insights). */
export interface Insight {
  vehicle_id: string;
  device_id: string;
  is_simulated: boolean;
  kind: 'risk_trend' | 'incident_risk' | 'anomaly' | string;
  severity: 'INFO' | 'WARN' | 'CRITICAL' | string;
  value: number;
  message: string;
  computed_at: string;
}

/** version.json of the latest driver app release. */
export interface AppRelease {
  version: string;
  build: number;
  apk_url: string; // served by the API
}

/** A driver: the card and the leaderboard row (GET /api/v1/drivers). */
export interface Driver {
  id: string;
  name: string;
  phone?: string;
  is_simulated: boolean;
  licensed_since?: number;
  experience_years?: number;
  hired_on?: string;
  has_photo: boolean;
  hours: number; // in a trip, over the period
  km: number;
  events: Record<string, number>;
  penalty: number;
  score: number;
  low_data: boolean;
  shift: { hours: number; km: number };
  total_km: number;
  incidents: { total: number; on_record: number; detected: number };
  vehicle_id?: string; // driving now
  last_seen_at?: string;
}

export interface DriverBoard {
  period_days: number;
  shift_hours: number;
  formula: string;
  weights: Record<string, number>;
  drivers: Driver[];
}
