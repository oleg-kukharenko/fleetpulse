# Third-party notices

FleetPulse is licensed under the Apache License 2.0 (`LICENSE`). The repository also contains the third-party material below. Dependencies fetched by package managers (Go modules, npm, pub, ESP-IDF components) keep their own licences and are not listed here.

## nanopb 0.4.9.3

Files: `firmware/esp32s3/components/fp_proto/nanopb/` (runtime, unmodified). Licence: zlib.

```
Copyright (c) 2011 Petteri Aimonen <jpa at nanopb.mail.kapsi.fi>

This software is provided 'as-is', without any express or
implied warranty. In no event will the authors be held liable
for any damages arising from the use of this software.

Permission is granted to anyone to use this software for any
purpose, including commercial applications, and to alter it and
redistribute it freely, subject to the following restrictions:

1. The origin of this software must not be misrepresented; you
   must not claim that you wrote the original software. If you use
   this software in a product, an acknowledgment in the product
   documentation would be appreciated but is not required.

2. Altered source versions must be plainly marked as such, and
   must not be misrepresented as being the original software.

3. This notice may not be removed or altered from any source
   distribution.
```

## OpenStreetMap data

Files: `data/simulator/routes/*.geojson`, `firmware/esp32s3/components/fp_telemetry/demo_route_gen.h` (demo routes in central London, generated from road geometry).

© OpenStreetMap contributors. The data is available under the Open Database Licence 1.0 (https://opendatacommons.org/licenses/odbl/1-0/); see https://www.openstreetmap.org/copyright.

## Map tiles

The dashboard and the app load map tiles from `tile.openstreetmap.org` (`map.tiles_url` in `config/dashboard.yaml`, shared by both) and show the required attribution. A public deployment must follow the OpenStreetMap tile usage policy (https://operations.osmfoundation.org/policies/tiles/) or use another tile provider.
