# Third-party sources

moonflow is distributed under GPL-3.0-or-later. The complete GPLv3 license is
included in LICENSE. No SimpleUI installation is needed.

## SimpleUI / Tiny Critter

Upstream: https://github.com/doctorhetfield-cmd/simpleui.koplugin

Revision: `740741f75a4e9516c4f12cb9cd0c3340706bde8f`

Copyright: SimpleUI authors and contributors. License: GPL-3.0-or-later.
Original file headers are retained in copied modules.

Copied files:

- `modules/critter/assets/{argos,chonk,frankie,hazel,sholmes,suey,tulu,vlad}/*.png`
  → `moonflow_home/assets/` (96 original PNGs, unchanged).
- `modules/critter/sui_state.lua` → `moonflow_home/vendor/state.lua`.
- `modules/critter/sui_pixel_shapes.lua` → `moonflow_home/vendor/shapes.lua`.
- `modules/critter/sui_mood.lua` → `moonflow_home/vendor/mood.lua`.
- `modules/critter/sui_challenge.lua` → `moonflow_home/vendor/challenge.lua`.

Adapted parts:

- `engines/sui_heatmap_widgets.lua`: `classify` and `buildRangeGrid` are retained
  in `moonflow_home/vendor/heatmap.lua`. Batch rectangle rendering, weekday/month
  labels and the five-level legend are adapted in `moonflow_home/heatmap.lua`.
- `modules/critter/sui_sprite.lua`: integer nearest-neighbour enlargement is
  adapted in `moonflow_home/sprite.lua`, with a six-entry bounded bitmap cache.
- `screens/sui_bottombar.lua`: full-width and rounded floating bar layouts are
  adapted in `mooncolor_nav.lua`, using Moon's tab callbacks and theme widgets.

Modifications (2026-12-07): replace SimpleUI settings/imports with isolated
Moon settings adapters; replace UI and lifecycle with Moon home components;
add Chinese conversation text; use Moon's own theme colors; bound statistics
queries and cache results; omit timers, games, quote/network providers, sounds,
and SimpleUI navigation routing. The challenge UI exposes minute goals only.
Existing upstream English text helpers remain in the pure challenge module but
are not displayed by the Chinese interface.

All modified source is shipped in the plugin ZIP and this repository.

## Moon / KOReader

The extension uses the installed Moon and KOReader modules at runtime. Those
projects and their assets are not bundled in the plugin ZIP.

- Moon: https://github.com/AnkioTomas/moon
- KOReader: https://github.com/koreader/koreader
