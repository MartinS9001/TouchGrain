# Customizing Weird Sh*t Objects

The kit is designed so most customization lives in **one place**: `ws_theme.lua`.
Edit that file once, every object updates.


## What's in the theme file

```lua
-- ws_theme.lua

theme.color = {
  paper_light = { 216, 214, 216 },   -- "on" / filled states
  paper       = { 194, 192, 194 },   -- default canvas surface
  shadow      = { 168, 168, 172 },   -- labels, inactive ticks
  signal      = { 122, 152, 173 },   -- THE color — active states
  deep        = {  58,  74,  85 },   -- grain windows, contained dark
  ink         = {  26,  26,  30 },   -- text, structural lines
}

theme.font = {
  button_label = 11,    -- ws_button main label
  button_glyph = 13,    -- ws_button right-side glyph
  slider_label = 18,
  slider_value = 11,
  slider_unit  = 10,
  numbox_label = 8,
  numbox_value = 13,
  numbox_unit  = 10,
}

theme.stroke = { ... }   -- stroke widths
theme.shape  = { ... }   -- puck radius, etc
theme.feel   = { ... }   -- alpha floors and reactivity
```


## Common customizations

### Recolor everything to a warmer palette

Edit `ws_theme.lua`:
```lua
theme.color.paper   = { 230, 222, 208 }   -- ivory
theme.color.signal  = { 184, 132,  88 }   -- warm copper
theme.color.deep    = { 110,  68,  40 }
theme.color.ink     = {  40,  30,  22 }
```

Save the file, then in your patch send `[reload(` to any object to force a re-source (or restart plugdata). Every ws_* object that redraws after the edit picks up the new palette.

### Make the plugin feel quieter at silence

Edit `theme.feel`:
```lua
theme.feel.fan_base      = 0.35     -- was 0.62 — lines are faint at silence
theme.feel.fan_reactive  = 0.55     -- was 0.38 — louder push when audio peaks
```

The XY pad will now "wake up" more dramatically as audio plays — useful for genres where the visual breathing matters more than the steady-state presence.

### Heavier strokes for a denser, more "drawn" feel

```lua
theme.stroke.fan      = 1.2     -- was 0.9
theme.stroke.waveform = 1.2     -- was 0.8
theme.stroke.border   = 1.1
```

### Larger fonts for a more readable plugin on hi-DPI displays

```lua
theme.font.slider_value = 14    -- was 11
theme.font.numbox_value = 16    -- was 13
```


## Per-instance customization (what each object accepts)

These messages let you change *one* object at runtime without touching the theme.
Send them to the object's left inlet.

### All objects

| Message            | Effect                                          |
|--------------------|-------------------------------------------------|
| `[size W H(`       | Resize the box                                  |
| `[reload(`         | Re-source the .pd_lua file (for live coding)    |

### ws_button

| Message            | Effect                                          |
|--------------------|-------------------------------------------------|
| `[bang(`           | Trigger as if clicked                           |
| `[label NAME ...(` | Change label text (spaces ok)                   |
| `[glyph CHAR(`     | Change right-side glyph (e.g. `→`, `▷`, `●`)    |
| `[armed 0\|1(`     | Visually lock as "filled-ink" state             |

### ws_slider

| Message            | Effect                                          |
|--------------------|-------------------------------------------------|
| `[<float>(`        | Set value (clamped to range), emits             |
| `[set <float>(`    | Set value without emitting                      |
| `[range LO HI(`    | Change min/max                                  |
| `[label NAME(`     | Change label                                    |
| `[unit STRING(`    | Change unit suffix                              |

### ws_numbox

| Message            | Effect                                          |
|--------------------|-------------------------------------------------|
| `[<float>(`        | Set displayed value                             |
| `[label NAME(`     | Change label                                    |
| `[unit STRING(`    | Change unit suffix                              |
| `[range LO HI(`    | Set min/max for editable mode                   |
| `[editable 0\|1(`  | Toggle drag-to-edit                             |
| `[integer 0\|1(`   | Show as integer (no decimals)                   |

### ws_xypad

| Message            | Effect                                          |
|--------------------|-------------------------------------------------|
| `[<x> <y>(`        | Set puck position (both 0..1)                   |
| `[set x y(`        | Same as above                                   |

(Inlet 2 takes amplitude 0..1 for audio-reactivity.)

### ws_waveform

| Message            | Effect                                          |
|--------------------|-------------------------------------------------|
| `[peaks v0 v1 ...( `| Set waveform peaks (one float per column)      |
| `[clear(`          | Reset peaks to zero                             |
| `[columns N(`      | Change number of columns                        |

(Inlet 2 takes playhead position 0..1. Inlet 3 takes grain window `start width`.)


## What you should NOT customize per-instance

I deliberately did not expose:
- Per-object color overrides
- Per-object font choices
- Per-object stroke widths

If those were exposed, you (or future you) would inevitably make one button green for "fun" and the brand would crack. Anything you'd want to override per-object should live in the theme so *all* equivalent objects change together. If you actually need a one-off, fork the relevant object file with a new name (e.g. `ws_button_record.pd_lua`).


## Forking the theme for a special edition

For a darker plugin variant or a limited-edition release, duplicate `ws_theme.lua` as `ws_theme_v2.lua`, edit the new file, and in each object change:

```lua
local theme = require("ws_theme")
```

to:

```lua
local theme = require("ws_theme_v2")
```

A single search-and-replace across all `.pd_lua` files retints the whole plugin. Useful for opus 002 if it should feel like a sibling but not a clone.


## Troubleshooting

**Error on load: "module 'ws_theme' not found"**
The theme file isn't in plugdata's search path. Put `ws_theme.lua` in the same folder as the `.pd_lua` objects (and the same folder as your patch).

**Edited theme but objects still show old colors**
pdlua caches `require()` results within a session. Send `[reload(` to one object to force a re-source, or restart plugdata.

**Colors look subtly off after editing**
Make sure you saved `ws_theme.lua` and that you edited the right field. The format is `{ R, G, B }` with values 0-255. Common slip: writing `{ 0.7, 0.5, 0.4 }` (which pdlua interprets as nearly-black) instead of `{ 178, 128, 102 }`.
