<script lang="ts">
  import { brand } from './gen/config';
  import { severityColor } from './colors';
  import type { Fleet } from './fleet.svelte';

  let { fleet }: { fleet: Fleet } = $props();
</script>

<div class="pointer-events-none fixed top-16 left-1/2 z-[1000] flex -translate-x-1/2 flex-col gap-2">
  {#each fleet.toasts as t (t.id)}
    <button
      class="pointer-events-auto min-w-80 rounded-lg bg-white px-4 py-3 text-left shadow-lg"
      style="border-left:{brand.shape.alert_border_px * 2}px solid {severityColor(t.severity ?? '')}"
      onclick={() => {
        if (t.vehicle_id) fleet.select(t.vehicle_id);
        fleet.dismissToast(t.id);
      }}
    >
      <span class="block text-xs font-semibold tracking-wide" style="color:{severityColor(t.severity ?? '')}">
        {t.severity} ALERT
      </span>
      <span class="font-medium">{t.message}</span>
    </button>
  {/each}
</div>
