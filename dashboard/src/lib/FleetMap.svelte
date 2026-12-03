<script lang="ts">
  import L from 'leaflet';
  import { onDestroy, onMount } from 'svelte';
  import { statusColor } from './colors';
  import { lerp, vehicleShort } from './fleet';
  import type { Fleet } from './fleet.svelte';
  import { dashboard } from './gen/config';

  let { fleet }: { fleet: Fleet } = $props();

  let el: HTMLDivElement;
  let map: L.Map | undefined;
  let trail: L.Polyline | undefined;
  let frame = 0;

  type Glide = { marker: L.Marker; from: [number, number]; to: [number, number]; start: number; key: string };
  const glides = new Map<string, Glide>();

  // device_id comes from the batch: never put it into the marker's HTML as is.
  function escapeHtml(s: string): string {
    return s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
  }

  function icon(id: string): L.DivIcon {
    const v = fleet.vehicles[id];
    const s = fleet.last[id];
    const color = statusColor[fleet.statusOf(id)];
    const heading = s?.heading_deg ?? 0;
    const selected = fleet.selected === id;
    const label = escapeHtml(vehicleShort(v));
    const ring = selected ? `stroke="${color}" stroke-width="3" fill="none"` : 'fill="none"';
    return L.divIcon({
      className: '',
      iconSize: [44, 44],
      iconAnchor: [22, 22],
      html: `<div style="position:relative;width:44px;height:44px">
        <svg width="44" height="44" viewBox="0 0 44 44">
          <circle cx="22" cy="22" r="20" ${ring}/>
          <g transform="rotate(${heading} 22 22)">
            <path d="M22 7 L31 31 L22 26 L13 31 Z" fill="${color}" stroke="white" stroke-width="1.5"/>
          </g>
        </svg>
        <span style="position:absolute;left:36px;top:2px;font:600 11px var(--fp-font);color:var(--fp-text);
          background:rgba(255,255,255,.85);padding:0 3px;border-radius:3px;white-space:nowrap">${label}</span>
      </div>`,
    });
  }

  function animate(now: number): void {
    for (const g of glides.values()) {
      const t = (now - g.start) / dashboard.map.animate_ms;
      g.marker.setLatLng(lerp(g.from, g.to, t));
    }
    frame = requestAnimationFrame(animate);
  }

  onMount(() => {
    map = L.map(el, { zoomControl: true }).setView(
      [dashboard.map.center.lat, dashboard.map.center.lon],
      dashboard.map.zoom,
    );
    L.tileLayer(dashboard.map.tiles_url, {
      maxZoom: dashboard.map.max_zoom,
      attribution: dashboard.map.attribution,
    }).addTo(map);
    frame = requestAnimationFrame(animate);
  });

  onDestroy(() => {
    cancelAnimationFrame(frame);
    map?.remove();
  });

  // Positions: every new summary starts a glide from where the marker is now.
  $effect(() => {
    if (!map) return;
    for (const [id, s] of Object.entries(fleet.last)) {
      if (s.lat === undefined || s.lon === undefined) continue;
      const to: [number, number] = [s.lat, s.lon];
      const key = s.time;
      const g = glides.get(id);
      if (!g) {
        const marker = L.marker(to, { icon: icon(id) }).addTo(map).on('click', () => fleet.select(id));
        glides.set(id, { marker, from: to, to, start: 0, key });
        continue;
      }
      if (g.key !== key) {
        const p = g.marker.getLatLng();
        Object.assign(g, { from: [p.lat, p.lng], to, start: performance.now(), key });
      }
    }
  });

  // Icons follow status, heading and selection.
  $effect(() => {
    void fleet.now;
    void fleet.selected;
    for (const [id, g] of glides) g.marker.setIcon(icon(id));
  });

  // A selected vehicle outside the view: the map flies to it.
  $effect(() => {
    const id = fleet.selected;
    if (!map || !id) return;
    const s = fleet.last[id];
    if (s?.lat === undefined || s.lon === undefined) return;
    const here = L.latLng(s.lat, s.lon);
    if (!map.getBounds().contains(here)) map.flyTo(here, map.getZoom());
  });

  // Trail of the selected vehicle.
  $effect(() => {
    if (!map) return;
    const id = fleet.selected;
    const points = (id ? (fleet.windows[id] ?? []) : [])
      .filter((s) => s.lat !== undefined && s.lon !== undefined)
      .slice(-dashboard.map.trail_points)
      .map((s) => [s.lat!, s.lon!] as [number, number]);
    trail?.remove();
    trail = points.length > 1 ? L.polyline(points, { color: statusColor.trip, weight: 3, opacity: 0.6 }).addTo(map) : undefined;
  });
</script>

<div bind:this={el} class="h-full w-full"></div>
