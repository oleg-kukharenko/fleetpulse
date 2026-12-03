<script lang="ts">
  import { dashboard } from './gen/config';
  import type { Driver } from './types';

  /** A driver's round avatar: the photo from the API, or the initials on the pale disc. */
  let { driver, size = 32 }: { driver: Driver | undefined; size?: number } = $props();
  const initials = $derived(
    (driver?.name ?? '?')
      .split(/\s+/)
      .filter(Boolean)
      .map((p, i, a) => (i === 0 || i === a.length - 1 ? p[0] : ''))
      .join('')
      .toUpperCase(),
  );
  // the photo that failed to load (by URL): another driver's photo is tried afresh
  let failedSrc = $state('');
  const src = $derived(driver?.has_photo ? dashboard.api.driver_photo_path.replace('{id}', driver.id) : '');
</script>

<span
  class="inline-flex shrink-0 items-center justify-center overflow-hidden rounded-full font-semibold"
  style="width:{size}px;height:{size}px;background:var(--fp-pale);color:var(--fp-primary);font-size:{Math.round(size * 0.38)}px"
  title={driver?.name ?? ''}
>
  {#if src && src !== failedSrc}
    <img {src} alt={driver?.name} class="h-full w-full object-cover" onerror={() => (failedSrc = src)} />
  {:else}
    {initials}
  {/if}
</span>
