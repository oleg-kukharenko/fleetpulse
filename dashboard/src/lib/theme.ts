import { brand } from './gen/config';

/** Sets the brand colours from config/brand.yaml as CSS variables. */
export function applyTheme(root: HTMLElement = document.documentElement): void {
  const c = brand.colors;
  const vars: Record<string, string> = {
    '--fp-primary': c.primary,
    '--fp-primary-pale': c.primary_pale,
    '--fp-alarm': c.alarm,
    '--fp-warn': c.warning,
    '--fp-text': c.text,
    '--fp-text-2': c.text_secondary,
    '--fp-hint': c.text_hint,
    '--fp-tile': brand.surface.card,
    '--fp-line': brand.surface.card_border,
    '--fp-pale': c.fill_pale,
    '--fp-bg': c.background,
    '--fp-font': brand.typography.font_sans,
  };
  for (const [k, v] of Object.entries(vars)) root.style.setProperty(k, v);
}
