<script lang="ts">
  /** A UK registration plate (front, white): the vehicle's identity in lists and cards. */
  let { plate, size = 'sm' }: { plate?: string; size?: 'sm' | 'lg' } = $props();
</script>

{#if plate}
  <span class="plate" class:lg={size === 'lg'}>{plate}</span>
{/if}

<style>
  .plate {
    display: inline-block;
    padding: 0 0.35rem;
    border: 1px solid var(--fp-text);
    border-radius: 3px;
    background: var(--fp-bg);
    color: var(--fp-text);
    font: 700 12px/1.45 'Arial Narrow', Arial, sans-serif;
    letter-spacing: 0.04em;
    white-space: nowrap;
  }
  .plate.lg {
    padding: 0.05rem 0.55rem;
    font-size: 17px;
  }
</style>
