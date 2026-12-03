import { brand } from './gen/config';
import type { Link, Status } from './fleet';

/** Map and list colour of a vehicle status (config/brand.yaml). */
export const statusColor: Record<Status, string> = {
  trip: brand.colors.primary,
  parked: brand.colors.primary_pale,
  alarm: brand.colors.alarm,
  offline: brand.colors.text_hint,
};

export const severityColor = (s: string): string =>
  s === 'CRITICAL' ? brand.state.critical : s === 'WARN' ? brand.state.warn : brand.state.info;

/** Colour of the link to the driver's phone: phone, modem (phone lost), none. */
export const linkColor: Record<Link, string> = {
  phone: brand.colors.primary,
  lte: brand.colors.warning,
  none: brand.colors.text_hint,
};
