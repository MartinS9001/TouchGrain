--[[
  ws_symbol.pd_lua  ·  v0.2
  Weird Sh*t — symbol display + click-to-trigger.

  IMPORTANT — what this is and isn't:
    pdlua's graphics API does NOT deliver keyboard events to custom objects.
    There is no way to capture typed characters inside a custom-drawn Lua
    widget in plugdata. We learned this the hard way.

    So instead of pretending to be a text entry field, this object is:
      - a DISPLAY for a symbol value (filename, preset name, etc)
      - a CLICK TARGET that bangs an outlet when clicked
    You pair it with [openpanel] / [savepanel] / [textfile] / etc in the
    patch to actually get text into it.

  Typical wiring for a filename selector:

        [ws_symbol filename "" 220 30]
              |              ↑
            bang        symbol setter
              |              |
        [savepanel] ---------+
        (user picks a file, the path comes back as a symbol)

  Inlets:
    1 (cold) — control:
                 [symbol NAME(           set the displayed value
                 [<symbol>(              set the displayed value (no selector)
                 [label NAME(            set the label above-left
                 [placeholder STRING(    set the dim placeholder text
                 [size W H(              programmatic resize
                 [reload(

  Outlets:
    1 — bang on click (use this to trigger file dialogs, etc)
    2 — current symbol value (re-emitted when changed via inlet)

  Creation args:
    [ws_symbol <label> <init> <w> <h>]
]]--

local Symbol = pd.Class:new():register("ws_symbol")

local theme = require("ws_theme")
local PAPER  = theme.color.paper
local SIGNAL = theme.color.signal
local INK    = theme.color.ink
local SHADOW = theme.color.shadow
local DEEP   = theme.color.deep

local REF_HEIGHT = 30


function Symbol:initialize(sel, atoms)
  self.inlets  = 1
  self.outlets = 2

  self.label = type(atoms[1]) == "string" and atoms[1]:gsub("_", " ") or ""
  self.value = type(atoms[2]) == "string" and atoms[2] or ""

  local w = type(atoms[3]) == "number" and atoms[3] or 220
  local h = type(atoms[4]) == "number" and atoms[4] or 30
  self:set_size(w, h)

  self.placeholder = "click to set"

  -- brief click-flash for visual feedback
  self.flash = false

  return true
end


-- ============================================================
-- INPUT
-- ============================================================
function Symbol:in_1_symbol(args)
  if args[1] ~= nil then
    self.value = tostring(args[1])
    self:outlet(2, "symbol", { self.value })
    self:repaint()
  end
end

-- Catch raw symbols arriving without a selector (e.g. from [openpanel])
function Symbol:in_1_anything(sel, args)
  if sel == nil or sel == "" then return end
  local parts = { tostring(sel) }
  for i, v in ipairs(args) do parts[#parts+1] = tostring(v) end
  self.value = table.concat(parts, " ")
  self:outlet(2, "symbol", { self.value })
  self:repaint()
end

function Symbol:in_1_label(args)
  local parts = {}
  for i, v in ipairs(args) do parts[i] = tostring(v) end
  self.label = table.concat(parts, " ")
  self:repaint()
end

function Symbol:in_1_placeholder(args)
  local parts = {}
  for i, v in ipairs(args) do parts[i] = tostring(v) end
  self.placeholder = table.concat(parts, " ")
  self:repaint()
end

function Symbol:in_1_size(args)
  local w = math.max(60, tonumber(args[1]) or 220)
  local h = math.max(20, tonumber(args[2]) or 30)
  self:set_size(w, h)
  self:repaint()
end

function Symbol:in_1_reload()
  self:dofilex(self._scriptname)
end


-- ============================================================
-- MOUSE — click bangs the outlet
-- ============================================================
function Symbol:mouse_down(x, y)
  self.flash = true
  self:repaint()
  self:outlet(1, "bang", {})
end

function Symbol:mouse_up(x, y)
  self.flash = false
  self:repaint()
end


-- ============================================================
-- PAINT
-- ============================================================
function Symbol:paint(g)
  local w, h = self:get_size()

  local size_ratio   = h / REF_HEIGHT
  local stroke_scale = math.max(0.7, math.sqrt(size_ratio))
  local border_w     = 0.7 * stroke_scale
  local inset        = border_w * 0.5

  local has_label = (self.label ~= "")
  local font_label = math.floor(8 * stroke_scale + 0.5)
  local font_value = math.floor(11 * stroke_scale + 0.5)

  -- 1. background — explicit fill_rect to avoid plugdata's auto-frame
  if self.flash then
    g:set_color(theme.color.paper_light[1],
                theme.color.paper_light[2],
                theme.color.paper_light[3])
  else
    g:set_color(PAPER[1], PAPER[2], PAPER[3])
  end
  g:fill_rect(0, 0, w, h)

  -- 2. border — ink (matches the click-affordance system: ink = touchable)
  g:set_color(INK[1], INK[2], INK[3])
  g:stroke_rect(inset, inset, w - border_w, h - border_w, border_w)

  -- 3. label
  if has_label then
    g:set_color(DEEP[1], DEEP[2], DEEP[3])
    g:draw_text(self.label:upper(), 4, 2, w - 8, font_label)
  end

  -- 4. value (or placeholder if empty)
  local val_y
  if has_label then
    val_y = font_label + 2 + ((h - font_label - 2) - font_value) * 0.5
  else
    val_y = (h - font_value) * 0.5
  end

  if self.value == "" then
    g:set_color(SHADOW[1], SHADOW[2], SHADOW[3])
    g:draw_text(self.placeholder, 6, val_y, w - 12, font_value)
  else
    g:set_color(INK[1], INK[2], INK[3])
    g:draw_text(self.value, 6, val_y, w - 12, font_value)
  end
end
