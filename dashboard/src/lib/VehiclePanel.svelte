<script lang="ts">
  import BusPanel from './BusPanel.svelte';
  import ImuChart from './ImuChart.svelte';
  import { severityColor, statusColor } from './colors';
  import type { Fleet } from './fleet.svelte';

  let { fleet, id }: { fleet: Fleet; id: string } = $props();
  const v = $derived(fleet.vehicles[id]);
  const s = $derived(fleet.last[id]);
  const st = $derived(fleet.statusOf(id));
  const events = $derived(fleet.vehicleEvents[id] ?? []);
</script>

<section class="rounded-lg border border-line bg-tile p-3">
  <header class="mb-2 flex items-center gap-2">
    <span class="inline-block h-3 w-3 rounded-full" style="background:{statusColor[st]}"></span>
    <h2 class="text-lg font-semibold">{v?.is_simulated ? v.device_id : 'Real module'}</h2>
    {#if v?.is_simulated}<span class="rounded bg-pale px-2 text-xs text-text-2">SIM</span>{/if}
    {#if s?.gps_simulated}<span class="rounded bg-pale px-2 text-xs text-text-2">SIM GPS</span>{/if}
    {#if s?.demo_mode}<span class="rounded px-2 text-xs text-white" style="background:var(--fp-warn)">DEMO</span>{/if}
    <button class="ml-auto text-sm text-hint hover:text-text" onclick={() => fleet.select(null)}>✕</button>
  </header>
  {#if s}
    <p class="mb-2 text-sm text-text-2">
      {s.trip_state.replace('_', ' ')} · {(s.speed_mps * 3.6).toFixed(0)} km/h ·
      ignition {s.ignition ? 'on' : 'off'} · {s.calibrated ? 'calibrated' : 'not calibrated'} ·
      peak {s.a_peak.toFixed(2)} g
    </p>
  {/if}
  <h3 class="text-xs font-semibold tracking-wide text-hint">ACCELERATION, g (IMU · each 1 s window: bar min–max, line mean)</h3>
  <ImuChart summaries={fleet.windows[id] ?? []} {events} />
  <BusPanel bus={s?.bus ?? v?.bus} vin={v?.vin} />
  <h3 class="mt-2 text-xs font-semibold tracking-wide text-hint">EVENTS</h3>
  <ul class="max-h-40 overflow-auto text-sm">
    {#each [...events].reverse().slice(0, 12) as e (e.id)}
      <li class="flex gap-2">
        <span style="color:{severityColor(e.severity)}">●</span>
        <span class="text-hint">{new Date(e.time).toLocaleTimeString()}</span>
        <span>{e.type}</span>
        {#if e.peak_g}<span class="text-text-2">{e.peak_g.toFixed(2)} g</span>{/if}
        {#if e.injected}<span class="text-xs text-hint">demo</span>{/if}
      </li>
    {:else}
      <li class="text-hint">No events in the window</li>
    {/each}
  </ul>
</section>
