--[[
  ws_theme.lua  ·  v0.1
  Weird Sh*t — shared theme module.

  Every ws_* object loads this file and reads colors / fonts / sizes from
  the returned table. If you change a value here, every object that
  redraws afterward picks it up — which means a single edit retints the
  whole plugin.

  WHY A SHARED FILE INSTEAD OF MESSAGES:
    Brand consistency matters more than per-object flexibility. If you
    want a darker variant for a different plugin or a special edition,
    duplicate this file as ws_theme_dark.lua and change ONE require()
    line in each object. Don't repaint individual objects via runtime
    messages; that's how brand systems die.

  HOW TO USE FROM AN OBJECT:
    local theme = require("ws_theme")
    g:set_color(theme.color.signal[1], theme.color.signal[2],
                theme.color.signal[3], 0.7)

  NOTE on require() in pdlua:
    pdlua's require() looks in the same path list as the .pd_lua files
    themselves. As long as ws_theme.lua sits next to ws_button.pd_lua etc,
    everything works. For exported plugin builds, plugdata bundles
    referenced .lua files automatically.
]]--

local theme = {}

-- ============================================================
-- PALETTE
-- The whole brand depends on this staying disciplined. Five greys,
-- one blue. Each color has ONE job. Don't add a sixth without thinking
-- about what's missing in the existing five.
-- ============================================================
theme.color = {
  -- the open page — lightest paper, used for filled "on" states
  paper_light = { 216, 214, 216 },

  -- the default surface for plugin canvases. everything sits on this.
  paper       = { 194, 192, 194 },

  -- recession — used for inactive ticks, faint axes, label text
  shadow      = { 168, 168, 172 },

  -- THE color. used for active states, signal-flow visuals, ws_xypad
  -- fan lines, ws_waveform peaks, the only thing that breaks the grey.
  signal      = { 122, 152, 173 },

  -- contained dark — used for grain windows, deeper states. only place
  -- besides ink where high-contrast small areas appear.
  deep        = {  58,  74,  85 },

  -- text and structural lines. the inkwell of the brand.
  ink         = {  26,  26,  30 },
}

-- ============================================================
-- TYPOGRAPHY
-- pdlua draws all text with Pd's bundled font; we can't change the
-- typeface. What we CAN tune is the reference sizes used by each
-- object, which scale with the object's height.
--
-- These are the sizes used at the reference height of each object.
-- Larger heights scale these up via sqrt(size_ratio).
-- ============================================================
theme.font = {
  -- ws_button: main label
  button_label = 11,
  -- ws_button: right-side glyph
  button_glyph = 13,

  -- ws_slider: small uppercase label above-left
  slider_label = 9,
  -- ws_slider: main value above-right (mono numeral)
  slider_value = 11,
  -- ws_slider: unit suffix beside value
  slider_unit  = 10,

  -- ws_numbox: small label at top
  numbox_label = 8,
  -- ws_numbox: main value
  numbox_value = 13,
  -- ws_numbox: unit suffix
  numbox_unit  = 10,
}

-- ============================================================
-- STROKE & SHAPE
-- Reference widths and sizes. All objects multiply these by their
-- per-object stroke_scale, which is sqrt(size_ratio).
-- ============================================================
theme.stroke = {
  -- standard hairline border around buttons, numboxes, waveform
  border       = 0.8,
  -- thinner lines: axes, grain edges, faint structural marks
  hairline     = 0.9,
  -- waveform peak lines
  waveform     = 0.9,
  -- xy pad fan lines
  fan          = 0.9,
  -- slider tick width
  tick         = 0.6,
}

theme.shape = {
  -- ws_xypad puck radius and ring at reference size
  puck_radius  = 3.5,
  puck_ring    = 11,
}

-- ============================================================
-- VISUAL FEEL (the tuning knobs we've been calling out by hand)
-- ============================================================
theme.feel = {
  -- ws_xypad fan: how visible is silence vs how much does loud push it?
  fan_count_ref = 96,
  fan_base      = 0.62,   -- alpha at amp=0
  fan_reactive  = 0.38,   -- additional alpha at amp=1

  -- ws_waveform peak line opacity
  wave_base     = 0.60,   -- alpha at peak=0
  wave_reactive = 0.35,   -- additional alpha at peak=1
}

-- ============================================================
-- HELPER: returns RGBA-ready color triplet plus optional alpha.
-- Saves repeating "color.signal[1], color.signal[2], color.signal[3]"
-- in every paint call.
-- ============================================================
function theme.set(g, color_name, alpha)
  local c = theme.color[color_name]
  if c then
    g:set_color(c[1], c[2], c[3], alpha or 1.0)
  end
end

return theme
