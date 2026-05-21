--[[
  ws_button.pd_lua  ·  v0.1
  Weird Sh*t — brand-locked button.

  A flat, hairline-bordered button with a left-aligned mono label and an
  optional right-aligned glyph (arrow, play triangle, record dot, etc).
  Briefly inverts on click for visual feedback.

  Inlets:
    1 (cold) — control:
                 [bang(                       trigger as if clicked
                 [label NAME ...(             change the label text
                 [glyph CHAR(                  change the right-side glyph
                 [size W H(                   programmatic resize
                 [armed 0|1(                  visually mark as armed (filled)
                 [reload(                     re-source the file

  Outlets:
    1 — bang when clicked

  Creation args:
    [ws_button <label> <glyph> <w> <h>]
      label  — text shown on the left (default "button")
      glyph  — single character on the right (default "->")
      w, h   — pixel dimensions (default 150 × 28)

  Example:
    [ws_button open_audio -> 160 28]
       |
    [bang]   ← fires when clicked
]]--

local Button = pd.Class:new():register("ws_button")

-- Load shared brand theme (palette, fonts, stroke widths).
-- All ws_* objects share this so a single edit retints the whole kit.
local theme = require("ws_theme")

-- Local aliases — saves a level of indirection in hot paths (paint loops).
local PAPER  = theme.color.paper
local SIGNAL = theme.color.signal
local INK    = theme.color.ink
local SHADOW = theme.color.shadow
local DEEP   = theme.color.deep

local REF_HEIGHT = 28


function Button:initialize(sel, atoms)
  self.inlets  = 1
  self.outlets = 1

  -- creation args — pdlua passes them through as a flat list, so we
  -- handle each by type. label is always first if it's a string.
  self.label = type(atoms[1]) == "string" and atoms[1] or "button"
  -- swap underscores for spaces — pdlua splits args on whitespace,
  -- so "open audio" arrives as two args. underscores let users write
  -- multi-word labels in creation args.
  self.label = self.label:gsub("_", " ")

  self.glyph = type(atoms[2]) == "string" and atoms[2] or "->"

  local w = type(atoms[3]) == "number" and atoms[3] or 150
  local h = type(atoms[4]) == "number" and atoms[4] or 28
  self:set_size(w, h)

  self.armed = false
  self.pressed = false  -- briefly true after click for visual flash

  return true
end


-- ============================================================
-- INPUT
-- ============================================================
function Button:in_1_bang()
  self:flash_and_emit()
end

function Button:in_1_label(args)
  local parts = {}
  for i, v in ipairs(args) do parts[i] = tostring(v) end
  self.label = table.concat(parts, " ")
  self:repaint()
end

function Button:in_1_glyph(args)
  if args[1] then
    self.glyph = tostring(args[1])
    self:repaint()
  end
end

function Button:in_1_armed(args)
  self.armed = tonumber(args[1]) == 1
  self:repaint()
end

function Button:in_1_size(args)
  local w = math.max(40, tonumber(args[1]) or 150)
  local h = math.max(16, tonumber(args[2]) or 28)
  self:set_size(w, h)
  self:repaint()
end

function Button:in_1_reload()
  self:dofilex(self._scriptname)
end


-- ============================================================
-- MOUSE
-- ============================================================
function Button:mouse_down(x, y)
  self:flash_and_emit()
end

function Button:flash_and_emit()
  self.pressed = true
  self:repaint()
  -- emit bang immediately so the patch doesn't wait for the flash to clear
  self:outlet(1, "bang", {})
  -- clear the flash after a short delay using pd's clock
  pd.post("")  -- no-op to ensure outlet order
  if self._clock then
    self._clock:destruct()
  end
  self._clock = pd.Clock:new():register(self, "unflash")
  self._clock:delay(80)  -- ms
end

function Button:unflash()
  self.pressed = false
  self:repaint()
end


-- ============================================================
-- PAINT
-- ============================================================
function Button:paint(g)
  local w, h = self:get_size()

  local size_ratio   = h / REF_HEIGHT
  local stroke_scale = math.max(0.7, math.sqrt(size_ratio))
  local border_w     = 0.7 * stroke_scale
  local inset        = border_w * 0.5

  -- font sizes scale with height
  local font_label = math.floor(11 * stroke_scale + 0.5)
  local font_glyph = math.floor(13 * stroke_scale + 0.5)

  -- 1. background — inverts on press
  if self.pressed or self.armed then
    g:set_color(INK[1], INK[2], INK[3])
    g:fill_rect(0, 0, w, h)
  else
    g:set_color(PAPER[1], PAPER[2], PAPER[3])
    g:fill_rect(0, 0, w, h)
  end

  -- 2. inset hairline border
  if self.pressed or self.armed then
    g:set_color(PAPER[1], PAPER[2], PAPER[3])
  else
    g:set_color(INK[1], INK[2], INK[3])
  end
  g:stroke_rect(inset, inset, w - border_w, h - border_w, border_w)

  -- 3. label on left, glyph on right
  local text_color
  if self.pressed or self.armed then
    text_color = PAPER
  else
    text_color = INK
  end
  g:set_color(text_color[1], text_color[2], text_color[3])

  -- pad on left/right by a third of the height — gives the type room
  local pad = math.max(6, h * 0.35)
  local label_y = (h - font_label) * 0.5
  local label_w = w - pad * 2 - font_glyph - 4

  g:draw_text(self.label, pad, label_y, label_w, font_label)

  -- glyph on the right
  local glyph_x = w - pad - font_glyph
  local glyph_y = (h - font_glyph) * 0.5
  g:draw_text(self.glyph, glyph_x, glyph_y, font_glyph + 4, font_glyph)
end
