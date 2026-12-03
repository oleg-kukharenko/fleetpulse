<script lang="ts">
  import DriverAvatar from './DriverAvatar.svelte';
  import { vehicleName } from './fleet';
  import type { Fleet } from './fleet.svelte';
  import Plate from './Plate.svelte';
  import type { Driver } from './types';

  /** The driver's card: who they are, their record and their driving now and over the period. */
  let { fleet, driver }: { fleet: Fleet; driver: Driver } = $props();
  const board = $derived(fleet.board);
  const vehicle = $derived(driver.vehicle_id ? fleet.vehicles[driver.vehicle_id] : undefined);
  const nf = (v: number, d = 0) => v.toLocaleString('en-GB', { maximumFractionDigits: d, minimumFractionDigits: d });
  const hm = (h: number) => `${Math.floor(h)} h ${String(Math.round((h % 1) * 60)).padStart(2, '0')} min`;
  const since = (iso?: string) => (iso ? new Date(iso).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }) : '—');
  const tenure = (iso?: string) => {
    if (!iso) return '';
    const m = Math.max(0, Math.round((fleet.now - Date.parse(iso)) / (30.44 * 24 * 3600 * 1000)));
    return m < 12 ? `${m} mo` : `${Math.floor(m / 12)} y ${m % 12} mo`;
  };
  const scoreColor = (s: number) => (s >= 80 ? 'var(--fp-primary)' : s >= 50 ? 'var(--fp-warn)' : 'var(--fp-alarm)');
  const TYPES: [string, string][] = [
    ['HARSH_BRAKING', 'Harsh braking'],
    ['HARSH_ACCEL', 'Harsh acceleration'],
    ['HARSH_CORNERING', 'Harsh cornering'],
    ['IMPACT', 'Impact'],
  ];
</script>

<div class="flex h-full min-h-0 flex-col gap-4">
  <div class="flex items-center gap-4">
    <DriverAvatar {driver} size={84} />
    <div class="min-w-0">
      <div class="truncate text-2xl font-semibold">{driver.name}</div>
      <div class="text-text-2">
        {driver.phone ?? ''}{#if driver.is_simulated}<span class="ml-2 text-xs text-hint">SIM</span>{/if}
      </div>
      <div class="mt-1 text-sm">
        {#if vehicle}
          <span class="pill">Driving now</span>
        {:else}
          <span class="pill muted">Off duty{driver.last_seen_at ? ` · last drove ${since(driver.last_seen_at)}` : ''}</span>
        {/if}
      </div>
    </div>
    <div class="ml-auto text-right">
      <div class="text-4xl font-bold" style="color:{driver.low_data ? 'var(--fp-hint)' : scoreColor(driver.score)}">{driver.low_data ? '—' : nf(driver.score)}</div>
      <div class="text-xs text-hint">{driver.low_data ? 'not enough driving yet' : `score, last ${board?.period_days ?? ''} days`}</div>
    </div>
  </div>

  {#if vehicle}
    <button class="tile flex w-full items-center gap-4 text-left" title="Open the vehicle" onclick={() => fleet.open(vehicle.id)}>
      <Plate plate={vehicle.license_plate} size="lg" />
      <span class="min-w-0">
        <span class="block text-lg font-semibold">{vehicleName(vehicle)}</span>
        <span class="block text-sm text-text-2">VIN <span class="font-mono text-text">{vehicle.vin ?? '—'}</span>{#if vehicle.is_simulated}<span class="ml-2 text-xs text-hint">SIM</span>{/if}</span>
      </span>
      <span class="ml-auto text-sm" style="color:var(--fp-primary)">Open ›</span>
    </button>
  {/if}

  <div class="grid grid-cols-2 gap-3 xl:grid-cols-3">
    <div class="tile"><div class="k">Driving experience</div><div class="v">{driver.experience_years ?? '—'} years</div><div class="h">licence since {driver.licensed_since ?? '—'}</div></div>
    <div class="tile"><div class="k">With the company</div><div class="v">{tenure(driver.hired_on)}</div><div class="h">since {since(driver.hired_on)}</div></div>
    <div class="tile"><div class="k">Road incidents</div><div class="v" style:color={driver.incidents.total ? 'var(--fp-alarm)' : ''}>{driver.incidents.total}</div><div class="h">{driver.incidents.on_record} on record · {driver.incidents.detected} detected</div></div>
    <div class="tile"><div class="k">This shift · time driving</div><div class="v">{hm(driver.shift.hours)}</div><div class="h">last {board?.shift_hours ?? ''} h</div></div>
    <div class="tile"><div class="k">This shift · distance</div><div class="v">{nf(driver.shift.km, 1)} km</div><div class="h">from GPS speed</div></div>
    <div class="tile"><div class="k">Total mileage</div><div class="v">{nf(driver.total_km)} km</div><div class="h">since joining the company</div></div>
  </div>

  <div class="min-h-0">
    <div class="mb-1 text-sm font-semibold" style="color:var(--fp-primary)">Statistics · last {board?.period_days ?? ''} days</div>
    <table class="tbl">
      <tbody>
        <tr><td class="text-text-2">Time driving</td><td class="num">{hm(driver.hours)}</td><td class="text-text-2">Distance</td><td class="num">{nf(driver.km, 1)} km</td></tr>
        {#each TYPES as [t, label], i (t)}
          {#if i % 2 === 0}
            <tr>
              <td class="text-text-2">{label}</td><td class="num">{driver.events[t] ?? 0}</td>
              <td class="text-text-2">{TYPES[i + 1]?.[1] ?? ''}</td><td class="num">{TYPES[i + 1] ? (driver.events[TYPES[i + 1]![0]] ?? 0) : ''}</td>
            </tr>
          {/if}
        {/each}
        <tr><td class="text-text-2">Penalty points</td><td class="num">{nf(driver.penalty)}</td><td class="text-text-2">Events per hour</td><td class="num">{driver.hours > 0 ? nf(Object.values(driver.events).reduce((a, b) => a + b, 0) / driver.hours, 1) : '—'}</td></tr>
      </tbody>
    </table>
    {#if board}<p class="mt-2 text-xs text-hint">{board.formula} · weights {Object.entries(board.weights).map(([k, w]) => `${k.replace('HARSH_', '').toLowerCase()} ${w}`).join(', ')}</p>{/if}
  </div>
</div>

<style>
  .tile { background: var(--fp-tile); border-radius: 14px; padding: 0.6rem 0.8rem; }
  .k { font-size: 0.8rem; color: var(--fp-text-2); }
  .v { font-size: 1.35rem; font-weight: 600; line-height: 1.3; }
  .h { font-size: 0.75rem; color: var(--fp-hint); }
</style>
