<script lang="ts">
  import { onDestroy, onMount } from 'svelte';
  import AlertsPage from '#lib/AlertsPage.svelte';
  import DriversPage from '#lib/DriversPage.svelte';
  import FleetPage from '#lib/FleetPage.svelte';
  import { vehicleName, vehicleShort } from '#lib/fleet.ts';
  import { Fleet, type Tab } from '#lib/fleet.svelte.ts';
  import { dashboard } from '#lib/gen/config.ts';
  import Toasts from '#lib/Toasts.svelte';
  import VehiclePage from '#lib/VehiclePage.svelte';

  const fleet = new Fleet();
  onMount(() => void fleet.start());
  onDestroy(() => fleet.stop());

  const TABS: [Tab, string][] = [['fleet', 'Fleet'], ['vehicle', 'Vehicle'], ['drivers', 'Drivers'], ['alerts', 'Alerts & Analytics']];
  const statuses = $derived(fleet.list.map((v) => fleet.statusOf(v.id)));
  const online = $derived(statuses.filter((s) => s !== 'offline').length);
  const inTrip = $derived(statuses.filter((s) => s === 'trip' || s === 'alarm').length);
  const phoneLost = $derived(fleet.list.filter((v) => fleet.linkOf(v.id) === 'lte').length);
  const critical = $derived(fleet.alerts.filter((a) => a.severity === 'CRITICAL').length);
  const clock = $derived(new Date(fleet.now).toLocaleTimeString([], { hour12: false }));
  let about: HTMLDialogElement;
</script>

<Toasts {fleet} />
<div class="flex h-screen min-h-0 flex-col">
  <header class="flex flex-wrap items-center gap-3 border-b px-4 py-2" style="border-color:var(--fp-soft-line)">
    <img src="/favicon.svg" alt="" class="h-10 w-10" />
    <h1 class="mr-2 text-2xl font-bold" style="color:var(--fp-text-2)">FleetPulse Dashboard</h1>
    <nav class="seg">
      {#each TABS as [t, label] (t)}
        <button class:on={fleet.tab === t} onclick={() => (fleet.tab = t)}>{label}</button>
      {/each}
    </nav>
    <select class="btn" value={fleet.selected ?? ''} onchange={(e) => fleet.open((e.currentTarget as HTMLSelectElement).value)}>
      <option value="" disabled>Choose a vehicle</option>
      {#each fleet.list as v (v.id)}
        <option value={v.id}>{vehicleShort(v)} · {vehicleName(v)}</option>
      {/each}
    </select>
    <span class="pill">Online {online}/{fleet.list.length}</span>
    <span class="pill">In trip {inTrip}</span>
    {#if phoneLost}<span class="pill warn" title="Vehicles without their driver's phone: data over the module's LTE modem">Phone lost {phoneLost} · LTE</span>{/if}
    <button class="pill" class:alarm={critical > 0} onclick={() => (fleet.tab = 'alerts')}>
      Alerts {fleet.alerts.length}{#if critical} · critical {critical}{/if}
    </button>
    <span class="pill" class:alarm={!fleet.connected}>{fleet.connected ? 'live' : 'reconnecting'}</span>
    <div class="ml-auto flex items-center gap-3">
      <button class="btn round" title="About" onclick={() => about.showModal()}>i</button>
      {#if fleet.release}
        <a class="btn primary" href={fleet.release.apk_url} title="Driver app, build {fleet.release.build}">⬇ App</a>
      {/if}
      <span class="clock">{clock}</span>
    </div>
  </header>

  <main class="min-h-0 flex-1">
    {#if fleet.tab === 'fleet'}
      <FleetPage {fleet} />
    {:else if fleet.tab === 'vehicle'}
      <VehiclePage {fleet} />
    {:else if fleet.tab === 'drivers'}
      <DriversPage {fleet} />
    {:else}
      <AlertsPage {fleet} />
    {/if}
  </main>
</div>

<dialog bind:this={about} class="m-auto max-w-lg rounded-lg p-0" style="border:1px solid var(--fp-soft-line)">
  <div class="panel-head"><h2>About FleetPulse</h2></div>
  <div class="space-y-2 p-4 text-sm text-text-2">
    <p>Driver-behaviour and vehicle telemetry for a small fleet: an on-board module (IMU, GPS), a bus adapter (OBD-II / J1939) and the driver's phone as the gateway, with LTE when the phone is gone.</p>
    <p><b class="text-text">Fleet</b> — the map, vehicles and open alerts. <b class="text-text">Vehicle</b> — the live acceleration chart, location, vehicle bus data, predictions and events. <b class="text-text">Drivers</b> — the leaderboard by driving score and each driver's card: record, this shift, mileage, statistics. <b class="text-text">Alerts &amp; Analytics</b> — every open alert with what it means and what to do, predictions for the whole fleet, live events.</p>
    <p>{fleet.list.filter((v) => !v.is_simulated).length} real and {fleet.list.filter((v) => v.is_simulated).length} simulated vehicles (SIM) on London streets; the drivers are fictional.</p>
    <form method="dialog" class="pt-2 text-right"><button class="btn primary">Close</button></form>
  </div>
</dialog>
