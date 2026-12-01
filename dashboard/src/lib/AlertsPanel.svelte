<script lang="ts">
  import { brand } from './gen/config';
  import { severityColor } from './colors';
  import type { Fleet } from './fleet.svelte';

  let { fleet }: { fleet: Fleet } = $props();
  let error = $state<string | null>(null);
  let all = $state(false);
  const shown = 4;

  // Ack goes straight through; only a server that requires the admin
  // password (alerts.ack_requires_admin) makes the dashboard ask for it.
  async function ack(id: string): Promise<void> {
    error = await fleet.ack(id);
    if (error !== 'unauthorized') return;
    const pw = prompt('Admin password to acknowledge alerts');
    error = pw ? await fleet.ack(id, pw) : null;
    if (error === 'unauthorized') error = 'Wrong admin password';
  }
</script>

<section>
  <h2 class="mb-1 flex text-xs font-semibold tracking-wide text-hint">
    OPEN ALERTS · {fleet.alerts.length}
    {#if fleet.alerts.length > shown}
      <button class="ml-auto font-normal hover:underline" onclick={() => (all = !all)}>{all ? 'less' : 'all'}</button>
    {/if}
  </h2>
  {#if error}<p class="text-sm" style="color:var(--fp-alarm)">{error}</p>{/if}
  <ul class="flex flex-col gap-1">
    {#each fleet.alerts.slice(0, all ? 50 : shown) as a (a.id)}
      <li class="flex items-center gap-2 rounded bg-tile px-2 py-1 text-sm"
        style="border-left:{brand.shape.alert_border_px}px solid {severityColor(a.severity ?? '')}">
        <button class="min-w-0 flex-1 truncate text-left" title={a.message}
          onclick={() => a.vehicle_id && fleet.select(a.vehicle_id)}>
          {a.message}
        </button>
        <span class="text-xs text-hint">{a.created_at ? new Date(a.created_at).toLocaleTimeString() : ''}</span>
        <button class="rounded border border-line px-2 text-xs hover:bg-pale" onclick={() => ack(a.id)}>Ack</button>
      </li>
    {:else}
      <li class="text-sm text-hint">No open alerts</li>
    {/each}
  </ul>
</section>
