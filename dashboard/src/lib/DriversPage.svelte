<script lang="ts">
  import DriverAvatar from './DriverAvatar.svelte';
  import DriverCard from './DriverCard.svelte';
  import type { Fleet } from './fleet.svelte';
  import Panel from './Panel.svelte';
  import Plate from './Plate.svelte';

  let { fleet }: { fleet: Fleet } = $props();
  const board = $derived(fleet.board);
  const ranked = $derived(board?.drivers.filter((d) => !d.low_data) ?? []);
  const lowData = $derived(board?.drivers.filter((d) => d.low_data) ?? []);
  const selected = $derived(fleet.driver(fleet.selectedDriver ?? undefined) ?? ranked[0] ?? lowData[0]);
  const vehicle = (id?: string) => (id ? fleet.vehicles[id] : undefined);
  const scoreColor = (s: number) => (s >= 80 ? 'var(--fp-primary)' : s >= 50 ? 'var(--fp-warn)' : 'var(--fp-alarm)');
</script>

<div class="grid h-full min-h-0 grid-cols-1 gap-4 p-4 lg:grid-cols-[1.1fr_1fr]">
  <Panel title="Drivers" hint="score over the last {board?.period_days ?? ''} days · best first · click a driver for the card">
    <table class="tbl">
      <thead><tr><th>#</th><th>Driver</th><th>Score</th><th class="num">Hours</th><th class="num">Events</th><th>Now</th></tr></thead>
      <tbody>
        {#each ranked as d, i (d.id)}
          <tr class="click" class:sel={selected?.id === d.id} onclick={() => (fleet.selectedDriver = d.id)}>
            <td class="text-text-2">{i + 1}</td>
            <td><span class="flex items-center gap-2"><DriverAvatar driver={d} size={28} /><span class="font-medium">{d.name}</span>{#if d.is_simulated}<span class="text-xs text-hint">SIM</span>{/if}</span></td>
            <td style="min-width:8rem">
              <span class="flex items-center gap-2">
                <span class="h-2 flex-1 overflow-hidden rounded-full" style="background:var(--fp-tile)"><span class="block h-full rounded-full" style="width:{d.score}%;background:{scoreColor(d.score)}"></span></span>
                <span class="num w-9 text-right font-semibold" style="color:{scoreColor(d.score)}">{Math.round(d.score)}</span>
              </span>
            </td>
            <td class="num">{d.hours.toFixed(1)}</td>
            <td class="num">{Object.values(d.events).reduce((a, b) => a + b, 0)}</td>
            <td class="whitespace-nowrap text-text-2"><Plate plate={vehicle(d.vehicle_id)?.license_plate} /></td>
          </tr>
        {/each}
        {#if lowData.length}
          <tr><td colspan="6" class="pt-3 text-xs text-hint">Not enough driving yet (under 1 h in the period) — not ranked:</td></tr>
          {#each lowData as d (d.id)}
            <tr class="click" class:sel={selected?.id === d.id} onclick={() => (fleet.selectedDriver = d.id)}>
              <td></td>
              <td><span class="flex items-center gap-2"><DriverAvatar driver={d} size={28} /><span>{d.name}</span>{#if d.is_simulated}<span class="text-xs text-hint">SIM</span>{/if}</span></td>
              <td class="text-hint">—</td>
              <td class="num">{d.hours.toFixed(1)}</td>
              <td class="num">{Object.values(d.events).reduce((a, b) => a + b, 0)}</td>
              <td class="whitespace-nowrap text-text-2"><Plate plate={vehicle(d.vehicle_id)?.license_plate} /></td>
            </tr>
          {/each}
        {/if}
      </tbody>
    </table>
  </Panel>

  <Panel title="Driver card" hint="record, this shift, mileage, statistics">
    {#if selected}
      <DriverCard {fleet} driver={selected} />
    {:else}
      <p class="text-hint">No drivers yet.</p>
    {/if}
  </Panel>
</div>
