<script lang="ts">
  import type { Bus } from './types';

  let { bus, vin }: { bus?: Bus; vin?: string } = $props();
  const LAMPS: [string, number][] = [['MIL', 6], ['red stop', 4], ['amber', 2], ['protect', 0]];
  const fmt = (v: number | undefined, digits: number, unit: string) =>
    v === undefined ? '—' : `${v.toLocaleString(undefined, { maximumFractionDigits: digits, minimumFractionDigits: digits })} ${unit}`;
  const lamps = $derived(LAMPS.filter(([, sh]) => (((bus?.dm1_lamps ?? 0) >> sh) & 3) === 1).map(([n]) => n));
  const cells = $derived<[string, string][]>(
    bus
      ? [
          ['Engine', fmt(bus.engine_rpm, 0, 'rpm')],
          ['Speed', fmt(bus.speed_kmh, 1, 'km/h')],
          ['Coolant', fmt(bus.coolant_c, 0, '°C')],
          ['Fuel rate', fmt(bus.fuel_rate_lph, 1, 'L/h')],
          ['Engine hours', fmt(bus.engine_hours, 1, 'h')],
          ['Fuel used', fmt(bus.fuel_used_l, 0, 'L')],
          ['Odometer', fmt(bus.odometer_km, 1, 'km')],
          ['Bus', `${bus.frames_per_s ?? 0} fr/s`],
        ]
      : [],
  );
</script>

<h3 class="mt-2 text-xs font-semibold tracking-wide text-hint">
  VEHICLE BUS (J1939 · bus adapter){#if vin ?? bus?.vin} · VIN {vin ?? bus?.vin}{/if}
</h3>
{#if bus}
  <div class="grid grid-cols-4 gap-x-3 gap-y-1 text-sm">
    {#each cells as [k, v] (k)}
      <div><div class="text-xs text-hint">{k}</div><div class="font-semibold">{v}</div></div>
    {/each}
  </div>
  {#if bus.active_dtcs}
    <p class="mt-1 text-sm font-semibold" style="color:var(--fp-alarm)">
      {bus.active_dtcs} active fault code{bus.active_dtcs === 1 ? '' : 's'} (DM1){#if lamps.length} · lamps: {lamps.join(', ')}{/if}
    </p>
  {/if}
{:else}
  <p class="text-sm text-hint">No bus adapter on this vehicle</p>
{/if}
