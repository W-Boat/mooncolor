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
  adapted in `moonflow_home/sprite.lua`, with a bounded bitmap cache and
  ground-shadow geometry derived from the lowest opaque pixels.
- `modules/critter/sui_module_critter.lua`: nearest-first decoration ordering
  and the landscape spread ratio are adapted in `moonflow_home/critter.lua`.
- `screens/sui_bottombar.lua`: full-width and rounded floating bar layouts are
  adapted in `moonflow_nav.lua`, using Moon's tab callbacks and theme widgets.

Additional Tiny Critter ports in 3.3.0 include the original speech bubble
and anchored talk window, conversation, phrase and reaction catalogues,
games, settings and asset model, and the deck and date helpers. The translated
messages are adapted from SimpleUI's `locale/zh_CN.po`. The 13 decoration PNGs
come from `modules/critter/decor`, and the curated quote list from
`modules/sui_quotes.lua`.

Modifications (2026-12-07): adapt imports, storage, UI rendering, book data,
settings, lifecycle and recommendations to Moon. Add optional Moon AI
integration and home layout reservation for answers. The bitmap cache is
bounded by entry count and bytes. Moon and SimpleUI settings remain separate.

Geist Pixel is distributed under the SIL Open Font License 1.1. Its original
license accompanies the font in `moonflow_home/fonts/OFL.txt`.

All modified source is shipped in the plugin ZIP and this repository.

## Moon / KOReader

The extension uses the installed Moon and KOReader modules at runtime. Those
projects and their assets are not bundled in the plugin ZIP.

- Moon: https://github.com/AnkioTomas/moon
- KOReader: https://github.com/koreader/koreader

## Fusion Pixel Font

TakWolf Fusion Pixel Font 12px proportional zh_hans, v2026.11.10, SIL OFL 1.1.
Source: https://github.com/TakWolf/fusion-pixel-font
See moonflow_home/fonts/fusion for the license and upstream notices.

## SunCalc

The lunar illumination calculation in `moonflow_home/vendor/moon_phase.lua`
is adapted from Vladimir Agafonkin's SunCalc v1.9.0 under BSD-2-Clause.
[Source](https://github.com/mourner/suncalc/tree/v1.9.0) ·
[License](moonflow_home/vendor/SunCalc-LICENSE.txt)
