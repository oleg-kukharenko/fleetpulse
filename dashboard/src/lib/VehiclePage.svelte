<script lang="ts">
  import BusPanel from './BusPanel.svelte';
  import { severityColor, statusColor } from './colors';
  import { demoImu, vehicleName } from './fleet';
  import type { Fleet } from './fleet.svelte';
  import FleetMap from './FleetMap.svelte';
  import ImuChart from './ImuChart.svelte';
  import DriverAvatar from './DriverAvatar.svelte';
  import LinkBadge from './LinkBadge.svelte';
  import Panel from './Panel.svelte';
  import Plate from './Plate.svelte';
  import { dashboard } from './gen/config';

  let { fleet }: { fleet: Fleet } = $props();
  const id = $derived(fleet.selected ?? fleet.list[0]?.id ?? null);
  $effect(() => {
    if (!fleet.selected && id) void fleet.select(id);
  });
  const v = $derived(id ? fleet.vehicles[id] : undefined);
  const s = $derived(id ? fleet.last[id] : undefined);
  const events = $derived(id ? (fleet.vehicleEvents[id] ?? []) : []);
  const insights = $derived(id ? fleet.insightsOf(id) : []);
  // A real module in demo mode stands on the bench: chart the accelerations of its demo route.
  const demo = $derived(!!v && !v.is_simulated && (s?.demo_mode ?? v.demo_mode ?? false) && dashboard.chart.demo_imu.enabled);
  const windows = $derived(id ? (fleet.windows[id] ?? []) : []);
  const chart = $derived(demo ? demoImu(windows, dashboard.chart.demo_imu) : windows);
  const KIND: Record<string, string> = { incident_risk: 'Incident risk', risk_trend: 'Risk trend', anomaly: 'Against the fleet' };
</script>

{#if !id || !v}
  <p class="p-6 text-hint">No vehicles yet.</p>
{:else}
  <div class="grid h-full min-h-0 grid-cols-1 gap-4 p-4 lg:grid-cols-[1.45fr_1fr] lg:grid-rows-[1.15fr_1fr]">
    <Panel title="Acceleration, g" hint="each 1 s window: bar min–max, line mean · dashed — events">
      {#snippet actions()}
        {#if fleet.driverOf(id)}
          {@const d = fleet.driverOf(id)!}
          <button class="flex items-center gap-1.5 whitespace-nowrap text-sm" title="Driver card" onclick={() => fleet.openDriver(d.id)}>
            <DriverAvatar driver={d} size={26} />{d.name}
          </button>
        {/if}
        <LinkBadge link={fleet.linkOf(id)} />
        <span class="pill" style="background:transparent;color:{statusColor[fleet.statusOf(id)]}">● {fleet.statusOf(id)}</span>
        {#if s}<span class="pill muted">{s.trip_state.replace('_', ' ').toLowerCase()} · {(s.speed_mps * 3.6).toFixed(0)} km/h · peak {s.a_peak.toFixed(2)} g</span>{/if}
      {/snippet}
      <ImuChart summaries={chart} {events} />
    </Panel>

    <Panel title="Location" hint={s?.gps_simulated ? 'demo route (simulated GPS)' : 'GPS'} flush>
      <FleetMap {fleet} />
    </Panel>

    <Panel title="Vehicle bus" hint="J1939 / OBD-II via the bus adapter">
      {#snippet actions()}
        <span class="flex items-center gap-2 whitespace-nowrap text-sm"><Plate plate={v.license_plate} />{vehicleName(v)}</span>
      {/snippet}
      <BusPanel bus={s?.bus ?? v.bus} vin={v.vin} />
    </Panel>

    <div class="grid min-h-0 grid-rows-[auto_1fr] gap-4">
      <Panel title="Predictions" hint="recomputed by the server every few seconds">
        <table class="tbl">
          <tbody>
            {#each insights as i (i.kind)}
              <tr>
                <td class="whitespace-nowrap text-text-2">{KIND[i.kind] ?? i.kind}</td>
                <td><span style="color:{severityColor(i.severity)}">●</span> {i.message}</td>
              </tr>
            {:else}
              <tr><td class="text-hint">No predictions yet</td></tr>
            {/each}
          </tbody>
        </table>
      </Panel>
      <Panel title="Events" hint="this vehicle, last minutes">
        <table class="tbl">
          <tbody>
            {#each [...events].reverse() as e (e.id)}
              <tr>
                <td class="whitespace-nowrap text-text-2">{new Date(e.time).toLocaleTimeString()}</td>
                <td><span style="color:{severityColor(e.severity)}">●</span> {e.type.replaceAll('_', ' ').toLowerCase()}</td>
                <td class="num">{e.peak_g ? `${e.peak_g.toFixed(2)} g` : ''}</td>
              </tr>
            {:else}
              <tr><td class="text-hint">No events in the window</td></tr>
            {/each}
          </tbody>
        </table>
      </Panel>
    </div>
  </div>
{/if}
