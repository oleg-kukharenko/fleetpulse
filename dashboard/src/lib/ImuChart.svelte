<script lang="ts">
  import * as Plot from '@observablehq/plot';
  import { severityColor } from './colors';
  import { brand, dashboard } from './gen/config';
  import type { FleetEvent, Summary } from './types';

  let { summaries, events }: { summaries: Summary[]; events: FleetEvent[] } = $props();
  let el: HTMLDivElement;
  let width = $state(600);
  let height = $state(220);

  const lim = dashboard.chart.g_limit;
  const clip = (v: number) => Math.max(-lim, Math.min(lim, v));

  $effect(() => {
    const rows = summaries.map((s) => ({
      t: new Date(s.time),
      lonMin: clip(s.a_long_min), lonMax: clip(s.a_long_max), lonMean: clip(s.a_long_mean),
      latMin: clip(s.a_lat_min), latMax: clip(s.a_lat_max), latMean: clip(s.a_lat_mean),
      peak: s.a_peak,
    }));
    const detections = events
      .filter((e) => e.severity !== 'INFO')
      .map((e) => ({ t: new Date(e.time), color: severityColor(e.severity), label: e.type.replace('HARSH_', '') }));
    const plot = Plot.plot({
      width,
      height: Math.max(160, height - 8),
      marginLeft: 40,
      y: { domain: [-lim, lim], label: 'g', grid: true },
      x: { type: 'time', label: null },
      color: { legend: true, domain: ['longitudinal', 'lateral'], range: [brand.chart.series_primary, brand.chart.series_secondary] },
      marks: [
        Plot.ruleY([0], { stroke: brand.chart.grid }),
        // event markers under the data: a thin dashed line and the label on top
        Plot.ruleX(detections, { x: 't', stroke: 'color', strokeWidth: 1, strokeOpacity: 0.6, strokeDasharray: '3,3' }),
        Plot.text(detections, { x: 't', y: lim, text: 'label', fill: 'color', dy: -4, fontSize: 10, textAnchor: 'start', dx: 3 }),
        // one vertical min–max segment per 1 s window: a short peak stays visible at any zoom
        Plot.ruleX(rows, { x: 't', y1: 'lonMin', y2: 'lonMax', stroke: brand.chart.series_primary, strokeOpacity: 0.55, strokeWidth: 2 }),
        Plot.ruleX(rows, { x: 't', y1: 'latMin', y2: 'latMax', stroke: brand.chart.series_secondary, strokeOpacity: 0.7, strokeWidth: 2 }),
        Plot.lineY(rows, { x: 't', y: 'lonMean', stroke: brand.chart.series_primary, strokeWidth: 1.5 }),
        Plot.lineY(rows, { x: 't', y: 'latMean', stroke: brand.chart.series_secondary, strokeWidth: 1.5 }),

        Plot.dot(rows.filter((r) => r.peak > lim), { x: 't', y: lim, fill: brand.chart.danger, r: 3 }),
      ],
    });
    el.replaceChildren(plot);
  });
</script>

<div bind:this={el} bind:clientWidth={width} bind:clientHeight={height} class="h-full w-full overflow-hidden"></div>
