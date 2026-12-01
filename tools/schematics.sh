#!/usr/bin/env bash
# Prints the wiring sheets (hardware/schematics/*.html) to PDF with headless
# Chrome. The HTML is the source; the PDFs next to the wiring notes are output.
#
#   tools/schematics.sh
set -euo pipefail
cd "$(dirname "$0")/.."

chrome=$(command -v google-chrome || command -v chromium || command -v chromium-browser || true)
[[ -n $chrome ]] || { echo "schematics: Chrome/Chromium not found" >&2; exit 1; }

declare -A out=(
  [bus_adapter]=hardware/bus_adapter/FleetPulse_bus_adapter_wiring.pdf
  [lte_sim7600]=hardware/lte/FleetPulse_lte_sim7600_wiring.pdf
)
for name in "${!out[@]}"; do
  mkdir -p "$(dirname "${out[$name]}")"
  "$chrome" --headless=new --disable-gpu --no-pdf-header-footer --virtual-time-budget=8000 \
    --print-to-pdf="${out[$name]}" "file://$PWD/hardware/schematics/$name.html" 2>/dev/null
  echo "${out[$name]}"
done
