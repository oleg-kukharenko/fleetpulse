<script lang="ts">
  import '../app.css';
  import { applyTheme } from '#lib/theme.ts';

  let { children } = $props();
  applyTheme();
</script>

{@render children()}
