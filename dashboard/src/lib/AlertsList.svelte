<script lang="ts">
  import { severityColor } from './colors';
  import { vehicleShort } from './fleet';
  import type { Fleet } from './fleet.svelte';
  import Plate from './Plate.svelte';

  /** Open alerts: compact (title, vehicle, time, Ack) or full (with description and recommendation). */
  let { fleet, compact = false }: { fleet: Fleet; compact?: boolean } = $props();
  let error = $state<string | null>(null);
  let expanded = $state<string | null>(null);

  // Ack goes straight through; only a server that requires the admin
  // password (alerts.ack_requires_admin) makes the dashboard ask for it.
  async function ack(id: string): Promise<void> {
    error = await fleet.ack(id);
    if (error !== 'unauthorized') return;
    const pw = prompt('Admin password to acknowledge alerts');
    error = pw ? await fleet.ack(id, pw) : null;
    if (error === 'unauthorized') error = 'Wrong admin password';
  }
  const vehicle = (id?: string) => (id ? fleet.vehicles[id] : undefined);
  const time = (iso?: string) => (iso ? new Date(iso).toLocaleTimeString() : '');
</script>

{#if error}<p class="mb-2 text-sm" style="color:var(--fp-alarm)">{error}</p>{/if}
<table class="tbl" class:tbl-fixed={compact}>
  {#if compact}<colgroup><col style="width:6.5rem" /><col style="width:7.5rem" /><col /><col style="width:4.5rem" /></colgroup>{/if}
  <thead>
    <tr>
      <th>Time</th><th>Vehicle</th><th>Alert</th>
      {#if !compact}<th>Severity</th>{/if}
      <th></th>
    </tr>
  </thead>
  <tbody>
    {#each fleet.alerts as a (a.id)}
      <tr class="click" onclick={() => (compact ? a.vehicle_id && fleet.open(a.vehicle_id) : (expanded = expanded === a.id ? null : a.id))}>
        <td class="whitespace-nowrap text-text-2">{time(a.created_at)}</td>
        <td class="whitespace-nowrap" title={vehicleShort(vehicle(a.vehicle_id))}><Plate plate={vehicle(a.vehicle_id)?.license_plate} /></td>
        <td class:truncate={compact} title={compact ? a.message : undefined}>
          <span class="mr-1.5 inline-block h-2 w-2 rounded-full align-middle" style="background:{severityColor(a.severity ?? '')}"></span>
          <span class="font-medium">{a.title ?? a.rule}</span>
          {#if !compact}<span class="text-text-2"> — {a.message}</span>{/if}
          {#if !compact && expanded === a.id}
            <div class="mt-1.5 text-sm text-text-2">
              {#if a.description}<p><b class="text-text">What it means.</b> {a.description}</p>{/if}
              {#if a.recommendation}<p class="mt-1"><b class="text-text">Recommendation.</b> {a.recommendation}</p>{/if}
            </div>
          {/if}
        </td>
        {#if !compact}<td style="color:{severityColor(a.severity ?? '')}">{a.severity}</td>{/if}
        <td><button class="btn" onclick={(e) => { e.stopPropagation(); void ack(a.id); }}>Ack</button></td>
      </tr>
    {:else}
      <tr><td colspan="5" class="text-hint">No open alerts</td></tr>
    {/each}
  </tbody>
</table>
