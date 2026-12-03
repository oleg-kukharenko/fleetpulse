<script lang="ts">
  import AlertsList from './AlertsList.svelte';
  import { severityColor } from './colors';
  import { vehicleName } from './fleet';
  import type { Fleet } from './fleet.svelte';
  import Panel from './Panel.svelte';
  import Plate from './Plate.svelte';
  import type { Insight } from './types';

  let { fleet }: { fleet: Fleet } = $props();
  const vehicle = (id: string) => fleet.vehicles[id];
  const RANK: Record<string, number> = { CRITICAL: 0, WARN: 1, INFO: 2 };
  // One row per vehicle: the three predictions side by side, riskiest first.
  const rows = $derived.by(() => {
    const by: Record<string, Record<string, Insight>> = {};
    for (const i of fleet.insights) (by[i.vehicle_id] ??= {})[i.kind] = i;
    return Object.entries(by)
      .map(([id, k]) => ({ id, risk: k.incident_risk, trend: k.risk_trend, anomaly: k.anomaly }))
      .sort((a, b) => (RANK[a.risk?.severity ?? 'INFO'] ?? 3) - (RANK[b.risk?.severity ?? 'INFO'] ?? 3));
  });
</script>

<div class="grid h-full min-h-0 grid-cols-1 gap-4 p-4 lg:grid-cols-[1.5fr_1fr] lg:grid-rows-[1fr_1fr]">
  <Panel title="Open alerts · {fleet.alerts.length}" hint="click an alert for what it means and what to do · unacknowledged alerts expire" class="lg:row-span-2">
    <AlertsList {fleet} />
  </Panel>

  <Panel title="Predictions" hint="incident risk for the next 30 min, trend, comparison with the fleet">
    <table class="tbl">
      <thead><tr><th>Vehicle</th><th>Incident risk</th><th>Trend</th><th>Vs fleet</th></tr></thead>
      <tbody>
        {#each rows as r (r.id)}
          <tr class="click" onclick={() => fleet.open(r.id)}>
            <td class="whitespace-nowrap"><Plate plate={vehicle(r.id)?.license_plate} /><div class="text-xs text-text-2">{vehicleName(vehicle(r.id))}</div></td>
            {#each [r.risk, r.trend, r.anomaly] as i, n (n)}
              <td class="text-sm" title={i?.message ?? ''}>
                {#if i}<span style="color:{severityColor(i.severity)}">●</span> {i.message.split(':')[0]}{:else}—{/if}
              </td>
            {/each}
          </tr>
        {:else}
          <tr><td colspan="4" class="text-hint">No predictions yet</td></tr>
        {/each}
      </tbody>
    </table>
  </Panel>

  <Panel title="Live events" hint="the whole fleet, newest first">
    <table class="tbl">
      <tbody>
        {#each fleet.recent as e (e.id)}
          <tr class="click" onclick={() => fleet.open(e.vehicle_id)}>
            <td class="whitespace-nowrap text-text-2">{new Date(e.time).toLocaleTimeString()}</td>
            <td class="whitespace-nowrap"><Plate plate={vehicle(e.vehicle_id)?.license_plate} /></td>
            <td><span style="color:{severityColor(e.severity)}">●</span> {e.type.replaceAll('_', ' ').toLowerCase()}</td>
          </tr>
        {:else}
          <tr><td colspan="3" class="text-hint">Waiting for events…</td></tr>
        {/each}
      </tbody>
    </table>
  </Panel>
</div>
