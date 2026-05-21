--[[
  ws_readout.pd_lua  ·  v0.1
  Weird Sh*t — display-only number readout.

  Like ws_numbox but stripped of interaction. Just receives values from
  elsewhere in the patch and displays them. The signal-blue border tells
  the user "this is information, not a control."

  Use this for:
    - currently pressed MIDI key
    - playback position
    - meter values
    - CPU load / DSP cost
    - any computed value the user shouldn't be poking at

  Inlets:
    1 (cold) — control:
                 [<float>(                    set the displayed value
                 [label NAME(                 set the label above
                 [unit STRING(                set the unit suffix
                 [integer 0|1(                show as integer (no decimals)
                 [size W H(                   programmatic resize
                 [reload(

  Outlets:
    (none — this is read-only)

  Creation args:
    [ws_readout <label> <unit> <init> <w> <h>]

  Example — currently pressed MIDI key:
    [notein] → [ws_readout pressed "" 0 80 30]
                  ↑ then in the patch: [integer 1(

  Example — playback position:
    [your_position_logic] → [ws_readout position s 0 80 30]
]]--

local Readout = pd.Class:new():register("ws_readout")

local theme = require("ws_theme")
local PAPER  = theme.color.paper
local SIGNAL = theme.color.signal
local INK    = theme.color.ink
local SHADOW = theme.color.shadow

local REF_HEIGHT = 30


function Readout:initialize(sel, atoms)
  self.inlets  = 1
  self.outlets = 0  -- no outlet — readout is one-way

  self.label = type(atoms[1]) == "string" and atoms[1]:gsub("_", " ") or ""
  self.unit  = type(atoms[2]) == "string" and atoms[2] or ""
  self.value = type(atoms[3]) == "number" and atoms[3] or 0

  local w = type(atoms[4]) == "number" and atoms[4] or 80
  local h = type(atoms[5]) == "number" and atoms[5] or 30
  self:set_size(w, h)

  self.integer = false

  return true
end


-- ============================================================
-- INPUT — receive values and metadata
-- ============================================================
function Readout:in_1_float(v)
  if self.integer then v = math.floor(v + 0.5) end
  self.value = v
  self:repaint()
end

function Readout:in_1_label(args)
  local parts = {}
  for i, x in ipairs(args) do parts[i] = tostring(x) end
  self.label = table.concat(parts, " ")
  self:repaint()
end

function Readout:in_1_unit(args)
  self.unit = args[1] and tostring(args[1]) or ""
  self:repaint()
end

function Readout:in_1_integer(args)
  self.integer = tonumber(args[1]) == 1
  if self.integer then
    self.value = math.floor(self.value + 0.5)
  end
  self:repaint()
end

function Readout:in_1_size(args)
  local w = math.max(40, tonumber(args[1]) or 80)
  local h = math.max(20, tonumber(args[2]) or 30)
  self:set_size(w, h)
  self:repaint()
end

function Readout:in_1_reload()
  self:dofilex(self._scriptname)
end


-- ============================================================
-- VALUE FORMATTING — matches ws_numbox so the kit is consistent
-- ============================================================
function Readout:format_value()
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
-- PAINT — same visual structure as ws_numbox but border is always signal-blue
-- ============================================================
function Readout:paint(g)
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

  -- 2. SIGNAL-BLUE border — the read-only affordance
  g:set_color(SIGNAL[1], SIGNAL[2], SIGNAL[3])
  g:stroke_rect(inset, inset, w - border_w, h - border_w, border_w)

  -- 3. label (if any)
  if has_label then
    g:set_color(DEEP[1], DEEP[2], DEEP[3])
    g:draw_text(self.label:upper(), 4, 2, w - 8, font_label)
  end

  -- 4. value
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
