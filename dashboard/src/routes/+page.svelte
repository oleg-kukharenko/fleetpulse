<script lang="ts">
  import { onDestroy, onMount } from 'svelte';
  import AlertsPanel from '#lib/AlertsPanel.svelte';
  import FleetMap from '#lib/FleetMap.svelte';
  import Toasts from '#lib/Toasts.svelte';
  import VehiclePanel from '#lib/VehiclePanel.svelte';
  import { severityColor, statusColor } from '#lib/colors.ts';
  import { Fleet } from '#lib/fleet.svelte.ts';

  const fleet = new Fleet();
  onMount(() => void fleet.start());
  onDestroy(() => fleet.stop());

  const statuses = $derived(fleet.list.map((v) => fleet.statusOf(v.id)));
  const online = $derived(statuses.filter((s) => s !== 'offline').length);
  const inTrip = $derived(statuses.filter((s) => s === 'trip' || s === 'alarm').length);
  const openAlerts = $derived(fleet.alerts.length);
  const critical = $derived(fleet.alerts.filter((a) => a.severity === 'CRITICAL').length);
  const nameOf = (id: string) => {
    const v = fleet.vehicles[id];
    return v ? (v.is_simulated ? v.device_id : 'Real module') : '…';
  };
</script>

<Toasts {fleet} />
<div class="flex h-screen flex-col">
  <header class="flex items-center gap-4 border-b border-line px-4 py-2">
    <img src="/favicon.svg" alt="" class="h-7 w-7" />
    <h1 class="text-xl font-semibold"><span class="text-text-2">Fleet</span><span class="text-primary">Pulse</span></h1>
    <div class="ml-4 flex gap-3 text-sm">
      <span class="rounded bg-tile px-3 py-1">Online <b>{online}</b>/{fleet.list.length}</span>
      <span class="rounded bg-tile px-3 py-1">In trip <b>{inTrip}</b></span>
      <span class="rounded bg-tile px-3 py-1" style={critical ? 'color:var(--fp-alarm)' : ''}>Alerts <b>{openAlerts}</b>{#if critical} · critical <b>{critical}</b>{/if}</span>
    </div>
    <span class="ml-auto text-xs" style="color:{fleet.connected ? 'var(--fp-primary)' : 'var(--fp-alarm)'}">
      {fleet.connected ? '● live' : '○ reconnecting'}
    </span>
  </header>

  <main class="grid min-h-0 flex-1 grid-cols-1 md:grid-cols-[1fr_440px]">
    <div class="min-h-[50vh]"><FleetMap {fleet} /></div>
    <aside class="flex min-h-0 flex-col gap-3 overflow-auto border-l border-line p-3">
      {#if fleet.selected}
        <VehiclePanel {fleet} id={fleet.selected} />
      {/if}
      <AlertsPanel {fleet} />
      <section>
        <h2 class="mb-1 text-xs font-semibold tracking-wide text-hint">FLEET</h2>
        <ul>
          {#each fleet.list as v (v.id)}
            {@const st = fleet.statusOf(v.id)}
            {@const s = fleet.last[v.id]}
            <li>
              <button data-vehicle={v.device_id} class="flex w-full items-center gap-2 rounded px-2 py-1 text-left hover:bg-pale"
                class:bg-pale={fleet.selected === v.id} onclick={() => fleet.select(v.id)}>
                <span class="inline-block h-2.5 w-2.5 rounded-full" style="background:{statusColor[st]}"></span>
                <span class="font-medium">{v.is_simulated ? v.device_id : 'Real module'}</span>
                {#if v.is_simulated}<span class="text-xs text-hint">SIM</span>{/if}
                <span class="ml-auto text-sm text-text-2">
                  {s ? `${s.trip_state.replace('_', ' ').toLowerCase()} · ${(s.speed_mps * 3.6).toFixed(0)} km/h` : st}
                </span>
              </button>
            </li>
          {/each}
        </ul>
      </section>
      <section>
        <h2 class="mb-1 text-xs font-semibold tracking-wide text-hint">LIVE EVENTS</h2>
        <ul class="text-sm">
          {#each fleet.recent as e (e.id)}
            <li class="flex gap-2">
              <span style="color:{severityColor(e.severity)}">●</span>
              <span class="text-hint">{new Date(e.time).toLocaleTimeString()}</span>
              <button class="hover:underline" onclick={() => fleet.select(e.vehicle_id)}>{nameOf(e.vehicle_id)}</button>
              <span>{e.type}</span>
            </li>
          {:else}
            <li class="text-hint">Waiting for events…</li>
          {/each}
        </ul>
      </section>
    </aside>
  </main>
</div>
