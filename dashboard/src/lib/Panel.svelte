<script lang="ts">
  import type { Snippet } from 'svelte';

  /** A dashboard panel: pale title bar (title, hint, actions), a body that scrolls inside. */
  let {
    title,
    hint = '',
    flush = false,
    class: cls = '',
    actions,
    children,
  }: { title: string; hint?: string; flush?: boolean; class?: string; actions?: Snippet; children: Snippet } = $props();
</script>

<section class="panel {cls}">
  <header class="panel-head">
    <h2>{title}</h2>
    {#if hint}<span class="hint">{hint}</span>{/if}
    {#if actions}<div class="ml-auto flex items-center gap-2">{@render actions()}</div>{/if}
  </header>
  <div class="panel-body" class:flush>{@render children()}</div>
</section>
