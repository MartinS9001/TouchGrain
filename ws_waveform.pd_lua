--[[
  ws_waveform.pd_lua  ·  v0.3
  Weird Sh*t · Opus 001
  ---------------------
  Buffer waveform as line-density, with grain window and playhead.

  v0.3 — rewritten against the actual pdlua graphics API:
    - self:get_size() / self:set_size() for live dimensions
    - explicit set_color triple before every drawing op
    - playhead repaints reliably

  Inlets:
    1 (cold) — peaks <v0> <v1> <v2> ... <vN>     bulk peak values
               peaks <col_index> <value>          single column
               clear                              reset all peaks
               size <w> <h>                       resize the box
               columns <n>                        change number of columns
    2 (cold) — playhead position in [0,1]
    3 (cold) — grain window: list "start width" in [0,1]

  Outlets:
    1 — playhead passthrough

  Creation args:
    [ws_waveform <w> <h> <columns>]   default 420 × 90, 80 columns
]]--

local Wave = pd.Class:new():register("ws_waveform")

-- Load shared brand theme (palette, fonts, stroke widths).
-- All ws_* objects share this so a single edit retints the whole kit.
local theme = require("ws_theme")

-- Local aliases — saves a level of indirection in hot paths (paint loops).
local PAPER  = theme.color.paper
local SIGNAL = theme.color.signal
local INK    = theme.color.ink
local SHADOW = theme.color.shadow
local DEEP   = theme.color.deep
local DEEP   = {  58,  74,  85 }

-- reference height — at this height, the design widths feel right.
-- everything scales relative to this.
local REF_HEIGHT = 90


function Wave:initialize(sel, atoms)
  self.inlets  = 3
  self.outlets = 1

  local w = type(atoms[1]) == "number" and atoms[1] or 420
  local h = type(atoms[2]) == "number" and atoms[2] or 90
  self.columns = type(atoms[3]) == "number"
                 and math.max(8, math.min(400, math.floor(atoms[3])))
                 or 80
  self:set_size(w, h)

  self.peaks = {}
  for i = 1, self.columns do self.peaks[i] = 0 end

  self.playhead    = 0
  self.grain_start = 0.4
  self.grain_width = 0.08
  self.has_data    = false

  -- Whether to draw the grain window brackets. Set false for waveform
  -- displays where the whole buffer plays through (no grain selection).
  -- toggle via [grain 0|1( message.
  self.show_grain  = true

  return true
end


-- ============================================================
-- INLET 1
-- ============================================================
function Wave:in_1_peaks(atoms)
  local n = #atoms

  -- single-column form: peaks <int> <val>
  if n == 2 and tonumber(atoms[1])
     and tonumber(atoms[1]) == math.floor(tonumber(atoms[1])) then
    local col = math.floor(tonumber(atoms[1])) + 1
    local v   = tonumber(atoms[2]) or 0
    if col >= 1 and col <= self.columns then
      self.peaks[col] = math.max(0, math.min(1, v))
      self.has_data = true
      self:repaint()
    end
    return
  end

  -- bulk form
  for i = 1, self.columns do
    if atoms[i] then
      self.peaks[i] = math.max(0, math.min(1, tonumber(atoms[i]) or 0))
    else
      self.peaks[i] = 0
    end
  end
  self.has_data = true
  self:repaint()
end

function Wave:in_1_clear()
  for i = 1, self.columns do self.peaks[i] = 0 end
  self.has_data = false
  self:repaint()
end

function Wave:in_1_size(args)
  local w = math.max(80, tonumber(args[1]) or 420)
  local h = math.max(30, tonumber(args[2]) or 90)
  self:set_size(w, h)
  self:repaint()
end

function Wave:in_1_columns(args)
  local n = math.max(8, math.min(400, math.floor(tonumber(args[1]) or 80)))
  self.columns = n
  local new_peaks = {}
  for i = 1, n do new_peaks[i] = self.peaks[i] or 0 end
  self.peaks = new_peaks
  self:repaint()
end

-- [grain 0|1( — show/hide the grain window brackets.
-- set 0 for "the whole buffer plays" displays (no grain selection).
function Wave:in_1_grain(args)
  self.show_grain = tonumber(args[1]) == 1
  self:repaint()
end


-- ============================================================
-- INLET 2 — playhead
-- ============================================================
function Wave:in_2_float(v)
  v = math.max(0, math.min(1, v))
  self.playhead = v
  self:outlet(1, "float", { v })
  self:repaint()
end


-- ============================================================
-- INLET 3 — grain window
-- ============================================================
function Wave:in_3_list(atoms)
  local s = tonumber(atoms[1])
  local w = tonumber(atoms[2])
  if s then self.grain_start = math.max(0, math.min(1, s)) end
  if w then self.grain_width = math.max(0, math.min(1, w)) end
  self:repaint()
end


-- ============================================================
-- PAINT
-- ============================================================
function Wave:paint(g)
  local w, h = self:get_size()
  local mid = h * 0.5

  -- size ratio relative to the design height. Waveform displays are
  -- usually horizontal strips, so height drives the visual feel more
  -- than width does.
  local size_ratio  = h / REF_HEIGHT
  local stroke_scale = math.max(0.7, math.sqrt(size_ratio))

  local border_w   = 0.7 * stroke_scale
  local axis_w     = 0.5 * stroke_scale
  local grain_w    = 0.5 * stroke_scale
  local wave_w     = 0.8 * stroke_scale
  local playhead_w = 0.9 * stroke_scale

  -- 1. paper
  g:set_color(PAPER[1], PAPER[2], PAPER[3])
  g:fill_rect(0, 0, w, h)

  -- 2. hairline border in signal blue — inset by half stroke-width so
  -- all four edges render fully inside the canvas (otherwise the top
  -- and left strokes get clipped to half their thickness).
  local inset = border_w * 0.5
  g:set_color(SIGNAL[1], SIGNAL[2], SIGNAL[3])
  g:stroke_rect(inset, inset, w - border_w, h - border_w, border_w)

  -- 3. center axis
  g:set_color(SHADOW[1], SHADOW[2], SHADOW[3], 0.55)
  g:draw_line(2, mid, w - 2, mid, axis_w)

  -- 4. grain window (translucent slate) — only if show_grain is on
  if self.show_grain and self.grain_width > 0 then
    local gx = self.grain_start * w
    local gw = self.grain_width * w
    g:set_color(DEEP[1], DEEP[2], DEEP[3], 0.18)
    g:fill_rect(gx, 0, gw, h)
    g:set_color(DEEP[1], DEEP[2], DEEP[3], 0.55)
    g:draw_line(gx, 0, gx, h, grain_w)
    g:draw_line(gx + gw, 0, gx + gw, h, grain_w)
  end

  -- 5. waveform: dense vertical lines, length and alpha follow peak.
  -- alpha curve: wave_base at silence, wave_base + wave_reactive at full peak.
  -- TUNE THIS in ws_theme.lua under theme.feel — raising wave_base makes
  -- quiet sections more visible, raising wave_reactive widens the dynamic
  -- range between quiet and loud.
  local wave_base = theme.feel.wave_base or 0.60
  local wave_reactive = theme.feel.wave_reactive or 0.35
  if self.has_data then
    local col_spacing = (w - 4) / self.columns
    for i = 1, self.columns do
      local x = 2 + (i - 0.5) * col_spacing
      local peak = self.peaks[i]
      local half = peak * (mid - 4)
      local alpha = wave_base + peak * wave_reactive
      g:set_color(SIGNAL[1], SIGNAL[2], SIGNAL[3], alpha)
      g:draw_line(x, mid - half, x, mid + half, wave_w)
    end
  end

  -- 6. playhead on top
  if self.has_data then
    local px = self.playhead * w
    g:set_color(INK[1], INK[2], INK[3])
    g:draw_line(px, 0, px, h, playhead_w)
  end
end


function Wave:in_1_reload()
  self:dofilex(self._scriptname)
end
