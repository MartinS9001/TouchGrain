--[[
  ws_numbox.pd_lua  ·  v0.2
  Weird Sh*t — EDITABLE number control.

  A small mono number display the user can drag up/down to set. The ink
  border signals "you can touch this." For a display-only counterpart that
  receives values from elsewhere, use ws_readout instead.

  Behavior:
    - drag up/down to change value (4px per integer step, or 200px = full range)
    - emits the value on change
    - clamps to range if set
    - integer mode rounds and emits whole numbers only

  Inlets:
    1 (cold) — control:
                 [<float>(                    set the displayed value (no emit)
                 [bang(                       emit current value
                 [label NAME(                 set the label above
                 [unit STRING(                set the unit suffix (ms, dB, hz)
                 [range LO HI(                set min/max
                 [integer 0|1(                integer mode (no decimals)
                 [editable 0|1(               toggle drag-to-edit (defaults ON)
                 [size W H(                   programmatic resize
                 [reload(

  Outlets:
    1 — current value (float)

  Creation args:
    [ws_numbox <label> <unit> <init> <w> <h>]
      label — text above-left (underscores → spaces). default empty
      unit  — text after value (use "" for none). default empty
      init  — initial value. default 0
      w, h  — pixel dimensions. defaults 80 × 30

  Example — listen-key control for MIDI trigger:
    [ws_numbox listen "" 60 80 30]
       |
    [your trigger logic]
    ↑ then in the patch: [range 0 127( and [integer 1(

  Example — float control for fine adjustment:
    [ws_numbox tune cents 0 100 30]
       |
    [your dsp]
    ↑ [range -50 50(
]]--

local Numbox = pd.Class:new():register("ws_numbox")

-- Load shared brand theme (palette, fonts, stroke widths).
-- All ws_* objects share this so a single edit retints the whole kit.
local theme = require("ws_theme")

-- Local aliases — saves a level of indirection in hot paths (paint loops).
local PAPER  = theme.color.paper
local SIGNAL = theme.color.signal
local INK    = theme.color.ink
local SHADOW = theme.color.shadow
local DEEP   = theme.color.deep

local REF_HEIGHT = 30


function Numbox:initialize(sel, atoms)
  self.inlets  = 1
  self.outlets = 1

  self.label = type(atoms[1]) == "string" and atoms[1]:gsub("_", " ") or ""
  self.unit  = type(atoms[2]) == "string" and atoms[2] or ""
  self.value = type(atoms[3]) == "number" and atoms[3] or 0

  local w = type(atoms[4]) == "number" and atoms[4] or 80
  local h = type(atoms[5]) == "number" and atoms[5] or 30
  self:set_size(w, h)

  self.min      = -1e6
  self.max      = 1e6
  self.editable = true   -- ws_numbox is editable by default
  self.integer  = false
  -- drag state
  self._drag_y = nil
  self._drag_v = nil

  return true
end


-- ============================================================
-- INPUT
-- ============================================================
function Numbox:in_1_float(v)
  v = math.max(self.min, math.min(self.max, v))
  if self.integer then v = math.floor(v + 0.5) end
  self.value = v
  self:repaint()
end

-- [bang( — emit the current value. Useful for snapshotting state.
function Numbox:in_1_bang()
  self:outlet(1, "float", { self.value })
end

function Numbox:in_1_label(args)
  local parts = {}
  for i, x in ipairs(args) do parts[i] = tostring(x) end
  self.label = table.concat(parts, " ")
  self:repaint()
end

function Numbox:in_1_unit(args)
  self.unit = args[1] and tostring(args[1]) or ""
  self:repaint()
end

function Numbox:in_1_range(args)
  local lo = tonumber(args[1])
  local hi = tonumber(args[2])
  if lo and hi and hi > lo then
    self.min = lo
    self.max = hi
    self.value = math.max(lo, math.min(hi, self.value))
    self:repaint()
  end
end

function Numbox:in_1_editable(args)
  self.editable = tonumber(args[1]) == 1
  self:repaint()
end

function Numbox:in_1_integer(args)
  self.integer = tonumber(args[1]) == 1
  if self.integer then
    self.value = math.floor(self.value + 0.5)
  end
  self:repaint()
end

function Numbox:in_1_size(args)
  local w = math.max(40, tonumber(args[1]) or 80)
  local h = math.max(20, tonumber(args[2]) or 30)
  self:set_size(w, h)
  self:repaint()
end

function Numbox:in_1_reload()
  self:dofilex(self._scriptname)
end


-- ============================================================
-- MOUSE — drag up/down to change value (when editable)
-- ============================================================
function Numbox:mouse_down(x, y)
  if not self.editable then return end
  self._drag_y = y
  self._drag_v = self.value
end

function Numbox:mouse_drag(x, y)
  if not self.editable or self._drag_y == nil then return end
  local dy = self._drag_y - y    -- up is positive
  -- one pixel = 1% of full range, or 1 unit if integer
  local span = self.max - self.min
  local delta
  if self.integer then
    delta = math.floor(dy / 4 + 0.5)   -- 4px per integer step
  else
    delta = dy * span / 200            -- 200px = full range
  end
  local new_v = self._drag_v + delta
  new_v = math.max(self.min, math.min(self.max, new_v))
  if self.integer then new_v = math.floor(new_v + 0.5) end
  if new_v ~= self.value then
    self.value = new_v
    self:outlet(1, "float", { self.value })
    self:repaint()
  end
end

function Numbox:mouse_up(x, y)
  self._drag_y = nil
  self._drag_v = nil
end


-- ============================================================
-- VALUE FORMATTING
-- ============================================================
function Numbox:format_value()
  if self.integer then
    return string.format("%d", self.value)
  end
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
  s = s:gsub("(%..-)0+$", "%1"):gsub("%.$", "")
  return s
end


-- ============================================================
-- PAINT
-- ============================================================
function Numbox:paint(g)
  local w, h = self:get_size()

  local size_ratio   = h / REF_HEIGHT
  local stroke_scale = math.max(0.7, math.sqrt(size_ratio))
  local border_w     = 0.7 * stroke_scale
  local inset        = border_w * 0.5

  local has_label = (self.label ~= "")
  local font_label = math.floor(8 * stroke_scale + 0.5)
  local font_value = math.floor(13 * stroke_scale + 0.5)
  local font_unit  = math.floor(10 * stroke_scale + 0.5)

  -- 1. paper background
  g:set_color(PAPER[1], PAPER[2], PAPER[3])
  g:fill_rect(0, 0, w, h)

  -- 2. inset hairline border — signal blue if editable, ink if readonly.
  -- this gives users a quick visual cue about what they can poke at.
  if self.editable then
    g:set_color(INK[1], INK[2], INK[3])
  else
    g:set_color(SIGNAL[1], SIGNAL[2], SIGNAL[3])
  end
  g:stroke_rect(inset, inset, w - border_w, h - border_w, border_w)

  -- 3. label (if any) — deep color for readability against paper
  if has_label then
    g:set_color(DEEP[1], DEEP[2], DEEP[3])
    g:draw_text(self.label:upper(), 4, 2, w - 8, font_label)
  end

  -- 4. value (mono, centered)
  local val_str  = self:format_value()
  local unit_str = self.unit or ""
  local val_w_est  = #val_str * font_value * 0.6
  local unit_w_est = #unit_str * font_unit * 0.55
  local total_est  = val_w_est + (unit_str ~= "" and (unit_w_est + 3) or 0)

  local val_x = (w - total_est) * 0.5
  local val_y
  if has_label then
    val_y = font_label + 2 + ((h - font_label - 2) - font_value) * 0.5
  else
    val_y = (h - font_value) * 0.5
  end

  g:set_color(INK[1], INK[2], INK[3])
  g:draw_text(val_str, val_x, val_y, val_w_est + 6, font_value)

  if unit_str ~= "" then
    g:set_color(DEEP[1], DEEP[2], DEEP[3])
    g:draw_text(unit_str, val_x + val_w_est + 3,
                val_y + (font_value - font_unit) * 0.5,
                unit_w_est + 4, font_unit)
  end
end
