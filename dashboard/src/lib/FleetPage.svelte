<script lang="ts">
  import AlertsList from './AlertsList.svelte';
  import { statusColor } from './colors';
  import { vehicleName } from './fleet';
  import type { Fleet } from './fleet.svelte';
  import FleetMap from './FleetMap.svelte';
  import DriverAvatar from './DriverAvatar.svelte';
  import LinkBadge from './LinkBadge.svelte';
  import Panel from './Panel.svelte';
  import Plate from './Plate.svelte';

  let { fleet }: { fleet: Fleet } = $props();
  const ago = (iso?: string) => {
    if (!iso) return '—';
    const s = Math.max(0, Math.round((fleet.now - Date.parse(iso)) / 1000));
    return s < 90 ? `${s} s ago` : `${Math.round(s / 60)} min ago`;
  };
</script>

<div class="grid h-full min-h-0 grid-cols-1 gap-4 p-4 lg:grid-cols-[1fr_720px] lg:grid-rows-[1.25fr_1fr]">
  <Panel title="Fleet map" hint="live positions · SIM = simulated · grey = offline · LTE = phone lost, data over the modem" class="lg:row-span-2" flush>
    <FleetMap {fleet} />
  </Panel>

  <Panel title="Vehicles" hint="open one for its chart, bus data and predictions">
    <table class="tbl">
      <thead><tr><th>Vehicle</th><th>Driver</th><th>Link</th><th>State</th><th>Last data</th><th></th></tr></thead>
      <tbody>
        {#each fleet.list as v (v.id)}
          {@const st = fleet.statusOf(v.id)}
          {@const s = fleet.last[v.id]}
          <tr class="click" class:sel={fleet.selected === v.id} data-vehicle={v.device_id} onclick={() => fleet.select(v.id)}>
            <td>
              <span class="flex items-center gap-2">
                <span class="inline-block h-2.5 w-2.5 shrink-0 rounded-full" style="background:{statusColor[st]}"></span>
                <span class="min-w-0">
                  <span class="flex items-center gap-1.5"><Plate plate={v.license_plate} />{#if !v.license_plate}<span class="font-medium">{v.device_id}</span>{/if}{#if v.is_simulated}<span class="text-xs text-hint">SIM</span>{/if}</span>
                  <span class="block whitespace-nowrap text-xs text-text-2">{vehicleName(v)}</span>
                </span>
              </span>
            </td>
            <td>
              {#if fleet.driverOf(v.id)}
                {@const d = fleet.driverOf(v.id)!}
                <button class="flex items-center gap-1.5 whitespace-nowrap" onclick={(e) => { e.stopPropagation(); fleet.openDriver(d.id); }}>
                  <DriverAvatar driver={d} size={24} /><span class="text-sm">{d.name}</span>
                </button>
              {:else}<span class="text-hint">—</span>{/if}
            </td>
            <td><LinkBadge link={fleet.linkOf(v.id)} compact /></td>
            <td class="whitespace-nowrap text-text-2">{s ? s.trip_state.replace('_', ' ').toLowerCase() : st}{#if s && s.speed_mps > 0} · <span class="text-text">{(s.speed_mps * 3.6).toFixed(0)} km/h</span>{/if}</td>
            <td class="text-text-2">{ago(s?.time)}</td>
            <td><button class="btn" onclick={(e) => { e.stopPropagation(); fleet.open(v.id); }}>Open ›</button></td>
          </tr>
        {/each}
      </tbody>
    </table>
  </Panel>

  <Panel title="Open alerts · {fleet.alerts.length}" hint="newest first">
    {#snippet actions()}<button class="btn primary" onclick={() => (fleet.tab = 'alerts')}>All alerts ›</button>{/snippet}
    <AlertsList {fleet} compact />
  </Panel>
</div>
