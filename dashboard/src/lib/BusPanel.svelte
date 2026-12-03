<script lang="ts">
  import type { Bus } from './types';

  /** Vehicle bus values from the bus adapter (J1939 / OBD-II): only what the bus reported. */
  let { bus, vin }: { bus?: Bus; vin?: string } = $props();
  const LAMPS: [string, number][] = [['MIL', 6], ['red stop', 4], ['amber', 2], ['protect', 0]];
  const fmt = (v: number | undefined, digits: number) =>
    v === undefined ? '—' : v.toLocaleString(undefined, { maximumFractionDigits: digits, minimumFractionDigits: digits });
  const lamps = $derived(LAMPS.filter(([, sh]) => (((bus?.dm1_lamps ?? 0) >> sh) & 3) === 1).map(([n]) => n));
  const cells = $derived<[string, string, string][]>(
    bus
      ? [
          ['Engine', fmt(bus.engine_rpm, 0), 'rpm'],
          ['Speed', fmt(bus.speed_kmh, 0), 'km/h'],
          ['Coolant', fmt(bus.coolant_c, 0), '°C'],
          ['Fuel rate', fmt(bus.fuel_rate_lph, 1), 'L/h'],
          ['Engine hours', fmt(bus.engine_hours, 1), 'h'],
          ['Fuel used', fmt(bus.fuel_used_l, 0), 'L'],
          ['Odometer', fmt(bus.odometer_km, 0), 'km'],
          ['Bus load', `${bus.frames_per_s ?? 0}`, 'fr/s'],
        ]
      : [],
  );
</script>

{#if bus}
  <div class="kv">
    {#each cells as [k, v, u] (k)}
      <div><div class="k">{k}</div><div class="v">{v} <small>{u}</small></div></div>
    {/each}
  </div>
  <p class="mt-3 text-sm text-text-2">
    VIN <b class="text-text">{vin ?? bus.vin ?? '—'}</b>
    {#if bus.active_dtcs}
      · <b style="color:var(--fp-alarm)">{bus.active_dtcs} active fault code{bus.active_dtcs === 1 ? '' : 's'}</b>
      {#if lamps.length}· lamps: {lamps.join(', ')}{/if}
    {:else}
      · no active fault codes
    {/if}
  </p>
{:else}
  <p class="text-hint">No bus adapter on this vehicle — its values appear here when one is fitted.</p>
{/if}
