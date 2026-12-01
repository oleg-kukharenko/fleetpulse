<script lang="ts">
  import { brand } from './gen/config';
  import { severityColor } from './colors';
  import type { Fleet } from './fleet.svelte';

  let { fleet }: { fleet: Fleet } = $props();
  let error = $state<string | null>(null);

  const PASSWORD_KEY = 'fleetpulse.admin';

  async function ack(id: string): Promise<void> {
    let pw: string | null = null;
    try {
      pw = sessionStorage.getItem(PASSWORD_KEY);
    } catch {
      pw = null;
    }
    pw ??= prompt('Admin password to acknowledge alerts');
    if (!pw) return;
    error = await fleet.ack(id, pw);
    try {
      if (error) sessionStorage.removeItem(PASSWORD_KEY);
      else sessionStorage.setItem(PASSWORD_KEY, pw);
    } catch {
      /* private mode: ask again next time */
    }
  }
</script>

<section>
  <h2 class="mb-1 text-xs font-semibold tracking-wide text-hint">OPEN ALERTS · {fleet.alerts.length}</h2>
  {#if error}<p class="text-sm" style="color:var(--fp-alarm)">{error}</p>{/if}
  <ul class="flex flex-col gap-1.5">
    {#each fleet.alerts.slice(0, 15) as a (a.id)}
      <li class="flex items-start gap-2 rounded bg-tile p-2 text-sm"
        style="border-left:{brand.shape.alert_border_px}px solid {severityColor(a.severity ?? '')}">
        <button class="flex-1 text-left" onclick={() => a.vehicle_id && fleet.select(a.vehicle_id)}>
          <span class="font-medium">{a.message}</span>
          {#if a.is_simulated}<span class="ml-1 text-xs text-hint">SIM</span>{/if}
          <span class="block text-xs text-hint">{a.rule} · {a.created_at ? new Date(a.created_at).toLocaleTimeString() : ''}</span>
        </button>
        <button class="rounded border border-line px-2 py-0.5 text-xs hover:bg-pale" onclick={() => ack(a.id)}>Ack</button>
      </li>
    {:else}
      <li class="text-sm text-hint">No open alerts</li>
    {/each}
  </ul>
</section>
