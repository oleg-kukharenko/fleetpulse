<script lang="ts">
  import { linkColor } from './colors';
  import type { Link } from './fleet';

  /** The link to the driver's phone: a phone glyph, crossed out while the module uploads over its modem. */
  let { link, compact = false }: { link: Link; compact?: boolean } = $props();
  const TEXT: Record<Link, [string, string]> = {
    phone: ['Phone', "Linked to the driver's phone: data over the phone"],
    lte: ['Phone lost · LTE', "No link to the driver's phone: the module uploads over its own LTE modem"],
    none: ['No link', 'No data from the vehicle'],
  };
</script>

<span class="inline-flex items-center gap-1 whitespace-nowrap text-sm" style="color:{linkColor[link]}" title={TEXT[link][1]}>
  <svg viewBox="0 0 16 16" class="h-4 w-4" fill="none" stroke="currentColor" stroke-width="1.5" aria-hidden="true">
    <rect x="4.5" y="1.5" width="7" height="13" rx="1.5" />
    <line x1="7" y1="12.2" x2="9" y2="12.2" />
    {#if link !== 'phone'}<line x1="2" y1="14" x2="14" y2="2" />{/if}
  </svg>
  {#if !compact || link !== 'phone'}<span>{compact && link === 'lte' ? 'LTE' : TEXT[link][0]}</span>{/if}
</span>
