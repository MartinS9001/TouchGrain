--[[
  ws_slider.pd_lua  ·  v0.1
  Weird Sh*t — brand-locked horizontal slider.

  Instead of a thumb on a track, this is a *field of vertical ticks* — like
  the original mockup. Inked ticks show the active range, slate ticks show
  the inactive remainder, and the current value is a taller thicker tick
  at the boundary. The label is shown above-left, the value above-right.

  Inlets:
    1 (cold) — control:
                 [<float>(                    set value (in current range)
                 [set <float>(                set value without output
                 [range LO HI(                set min/max
                 [label NAME(                 change the label
                 [unit STRING(                change the unit suffix (ms, dB, hz)
                 [size W H(                   programmatic resize
                 [reload(                     re-source the file

  Outlets:
    1 — current value (float)

  Creation args:
    [ws_slider <label> <unit> <min> <max> <init> <w> <h>]
      label  — text above-left (default "param", _ becomes space)
      unit   — text after the value (default "")
      min    — minimum (default 0)
      max    — maximum (default 1)
      init   — initial value (default min)
      w, h   — pixel dimensions (default 220 × 38)

  Example:
    [ws_slider grain_size ms 1 2000 42 220 38]
       |
    [your dsp]
]]--

local Slider = pd.Class:new():register("ws_slider")

-- Load shared brand theme (palette, fonts, stroke widths).
-- All ws_* objects share this so a single edit retints the whole kit.
local theme = require("ws_theme")

-- Local aliases — saves a level of indirection in hot paths (paint loops).
local PAPER  = theme.color.paper
local SIGNAL = theme.color.signal
local INK    = theme.color.ink
local SHADOW = theme.color.shadow
local DEEP   = theme.color.deep

local REF_HEIGHT = 38


function Slider:initialize(sel, atoms)
  self.inlets  = 1
  self.outlets = 1

  self.label = type(atoms[1]) == "string" and atoms[1]:gsub("_", " ") or "param"
  self.unit  = type(atoms[2]) == "string" and atoms[2] or ""
  self.min   = type(atoms[3]) == "number" and atoms[3] or 0
  self.max   = type(atoms[4]) == "number" and atoms[4] or 1
  self.value = type(atoms[5]) == "number" and atoms[5] or self.min

  local w = type(atoms[6]) == "number" and atoms[6] or 220
  local h = type(atoms[7]) == "number" and atoms[7] or 38
  self:set_size(w, h)

  self.value = self:clamp(self.value)

  return true
end


-- ============================================================
-- HELPERS
-- ============================================================
function Slider:clamp(v)
  if v < self.min then return self.min end
  if v > self.max then return self.max end
  return v
end

function Slider:norm()
  -- 0..1 position of current value
  if self.max == self.min then return 0 end
  return (self.value - self.min) / (self.max - self.min)
end

function Slider:emit()
  self:outlet(1, "float", { self.value })
end


-- ============================================================
-- INPUT
-- ============================================================
function Slider:in_1_float(v)
  self.value = self:clamp(v)
  self:emit()
  self:repaint()
end

function Slider:in_1_set(args)
  self.value = self:clamp(tonumber(args[1]) or self.value)
  self:repaint()
end

function Slider:in_1_range(args)
  local lo = tonumber(args[1])
  local hi = tonumber(args[2])
  if lo and hi and hi > lo then
    self.min = lo
    self.max = hi
    self.value = self:clamp(self.value)
    self:repaint()
  end
end

function Slider:in_1_label(args)
  local parts = {}
  for i, v in ipairs(args) do parts[i] = tostring(v) end
  self.label = table.concat(parts, " ")
  self:repaint()
end

function Slider:in_1_unit(args)
  if args[1] then
    self.unit = tostring(args[1])
    self:repaint()
  end
end

function Slider:in_1_size(args)
  local w = math.max(80, tonumber(args[1]) or 220)
  local h = math.max(24, tonumber(args[2]) or 38)
  self:set_size(w, h)
  self:repaint()
end

function Slider:in_1_reload()
  self:dofilex(self._scriptname)
end


-- ============================================================
-- MOUSE — click or drag anywhere along the tick field sets value
-- ============================================================
function Slider:mouse_down(x, y)
  self:value_from_x(x)
end

function Slider:mouse_drag(x, y)
  self:value_from_x(x)
end

function Slider:value_from_x(mx)
  local w, h = self:get_size()
  -- tick field horizontal extent — match what paint() uses
  local pad = 2
  local field_x = pad
  local field_w = w - pad * 2
  local n = math.max(0, math.min(1, (mx - field_x) / field_w))
  self.value = self.min + n * (self.max - self.min)
  self:emit()
  self:repaint()
end


-- ============================================================
-- VALUE FORMATTING
-- For floats: 2 decimals if value < 10, 1 decimal if < 100, 0 otherwise.
-- Looks more like a real instrument readout than printing 5 decimals.
-- ============================================================
function Slider:format_value()
  local v = self.value
  local av = math.abs(v)
  local s
  if av < 10 then
    s = string.format("%.2f", v)
  elseif av < 100 then
    s = string.format("%.1f", v)
  else
    s = string.format("%.0f", v)
  end
  -- strip trailing zeros and dangling decimals for cleaner display
  s = s:gsub("(%..-)0+$", "%1"):gsub("%.$", "")
  return s
end


-- ============================================================
-- PAINT
-- ============================================================
function Slider:paint(g)
  local w, h = self:get_size()

  local size_ratio   = h / REF_HEIGHT
  local stroke_scale = math.max(0.7, math.sqrt(size_ratio))

  -- font sizes
  local font_label = math.floor(9 * stroke_scale + 0.5)
  local font_value = math.floor(11 * stroke_scale + 0.5)
  local font_unit  = math.floor(10 * stroke_scale + 0.5)

  -- layout: top row is label + value, bottom is the tick field
  local top_h     = math.max(font_value, font_label) + 4
  local field_top = top_h + 2
  local field_h   = h - field_top - 2

  -- 1. paper background
  g:set_color(PAPER[1], PAPER[2], PAPER[3])
  g:fill_rect(0, 0, w, h)

  -- 2. label (top-left, mono uppercase). uses DEEP rather than SHADOW —
  -- shadow grey on paper grey is barely visible. deep is the brand's
  -- "high-contrast small text" tone.
  g:set_color(DEEP[1], DEEP[2], DEEP[3])
  g:draw_text(self.label:upper(), 2, 0, w * 0.6, font_label)

  -- 3. value + unit (top-right)
  local val_str  = self:format_value()
  local unit_str = self.unit or ""
  -- draw value in ink, then unit in italic-feel serif color (shadow)
  local value_w_est = #val_str * font_value * 0.6   -- crude width estimate
  local unit_w_est  = #unit_str * font_unit * 0.55
  local total_est   = value_w_est + (unit_str ~= "" and (unit_w_est + 3) or 0)
  local val_x  = w - total_est - 2
  local unit_x = val_x + value_w_est + 3

  g:set_color(INK[1], INK[2], INK[3])
  g:draw_text(val_str, val_x, 0, value_w_est + 8, font_value)

  if unit_str ~= "" then
    g:set_color(DEEP[1], DEEP[2], DEEP[3])
    g:draw_text(unit_str, unit_x, (font_value - font_unit) * 0.5,
                unit_w_est + 4, font_unit)
  end

  -- 4. tick field
  local pad = 2
  local field_x = pad
  local field_w = w - pad * 2

  -- how many ticks? 1 every ~5px feels right at reference, scales down
  -- with size so we never crowd. minimum 12.
  local tick_count = math.max(12, math.floor(field_w / (5 * stroke_scale)))
  local active_count = math.floor(self:norm() * tick_count + 0.5)

  local tick_spacing = field_w / tick_count
  local tick_full_y  = field_top
  local tick_full_h  = field_h
  local tick_short_y = field_top + field_h * 0.2
  local tick_short_h = field_h * 0.6

  local tick_w = 0.6 * stroke_scale

  for i = 0, tick_count - 1 do
    local tx = field_x + (i + 0.5) * tick_spacing
    if i < active_count then
      -- active inked tick, shorter
      g:set_color(INK[1], INK[2], INK[3])
      g:draw_line(tx, tick_short_y, tx, tick_short_y + tick_short_h, tick_w)
    elseif i == active_count then
      -- the "value tick" — taller, thicker, ink
      g:set_color(INK[1], INK[2], INK[3])
      g:draw_line(tx, tick_full_y, tx, tick_full_y + tick_full_h, tick_w * 1.6)
    else
      -- inactive slate tick, shorter
      g:set_color(SIGNAL[1], SIGNAL[2], SIGNAL[3], 0.7)
      g:draw_line(tx, tick_short_y, tx, tick_short_y + tick_short_h, tick_w)
    end
  end
end
