--[[
  ws_line.pd_lua  ·  v0.1
  Weird Sh*t — true hairline divider.

  Pd's [cnv] object has a minimum size that makes 1px hairlines impossible
  to achieve. This object draws a single line of any thickness inside its
  bounding box, so you can place real hairlines anywhere in your patch.

  By default it draws a horizontal line across the full width, centered
  vertically in the box. Set [orient v( for vertical.

  Inlets:
    1 (cold) — control:
                 [orient h|v(                 horizontal or vertical
                 [color NAME(                 ink | signal | shadow | deep
                 [width PX(                   stroke width in pixels
                 [alpha 0..1(                 stroke opacity
                 [size W H(                   programmatic resize
                 [reload(

  Outlets:
    (none)

  Creation args:
    [ws_line <orient> <color> <width> <w> <h>]
      orient — 'h' or 'v' (default h)
      color  — 'ink', 'signal', 'shadow', 'deep' (default 'signal')
      width  — stroke width in pixels (default 0.6)
      w, h   — bounding box (default 200 × 8)

  Examples:
    [ws_line h signal 0.6 280 8]      hairline horizontal divider
    [ws_line v ink 0.4 8 120]         hairline vertical divider in ink
    [ws_line h deep 1.2 400 12]       slightly heavier brand-deep rule
]]--

local Line = pd.Class:new():register("ws_line")

local theme = require("ws_theme")

-- map color name → theme triple
local COLOR_MAP = {
  paper       = theme.color.paper,
  paper_light = theme.color.paper_light,
  shadow      = theme.color.shadow,
  signal      = theme.color.signal,
  deep        = theme.color.deep,
  ink         = theme.color.ink,
}


function Line:initialize(sel, atoms)
  self.inlets  = 1
  self.outlets = 0

  self.orient = "h"
  self.color_name = "signal"
  self.stroke = 0.9
  self.alpha = 1.0

  -- creation args
  if type(atoms[1]) == "string" then
    self.orient = (atoms[1] == "v" or atoms[1] == "V") and "v" or "h"
  end
  if type(atoms[2]) == "string" and COLOR_MAP[atoms[2]] then
    self.color_name = atoms[2]
  end
  if type(atoms[3]) == "number" then
    self.stroke = math.max(0.1, atoms[3])
  end

  local def_w = self.orient == "v" and 8 or 200
  local def_h = self.orient == "v" and 120 or 8
  local w = type(atoms[4]) == "number" and atoms[4] or def_w
  local h = type(atoms[5]) == "number" and atoms[5] or def_h
  self:set_size(w, h)

  return true
end


-- ============================================================
-- INPUT
-- ============================================================
function Line:in_1_orient(args)
  local o = args[1] and tostring(args[1]) or "h"
  self.orient = (o == "v" or o == "V") and "v" or "h"
  self:repaint()
end

function Line:in_1_color(args)
  local name = args[1] and tostring(args[1]) or "signal"
  if COLOR_MAP[name] then
    self.color_name = name
    self:repaint()
  end
end

function Line:in_1_width(args)
  local v = tonumber(args[1])
  if v then
    self.stroke = math.max(0.1, v)
    self:repaint()
  end
end

function Line:in_1_alpha(args)
  local v = tonumber(args[1])
  if v then
    self.alpha = math.max(0, math.min(1, v))
    self:repaint()
  end
end

function Line:in_1_size(args)
  local w = math.max(2, tonumber(args[1]) or 200)
  local h = math.max(2, tonumber(args[2]) or 8)
  self:set_size(w, h)
  self:repaint()
end

function Line:in_1_reload()
  self:dofilex(self._scriptname)
end


-- ============================================================
-- PAINT
-- ============================================================
function Line:paint(g)
  local w, h = self:get_size()
  local c = COLOR_MAP[self.color_name] or COLOR_MAP.signal

  -- transparent background — so the line doesn't paint over neighbors
  -- when it overlaps them. We achieve this by NOT filling, but Pd objects
  -- have a default fill behind them. The trick: fill with the patch's
  -- default canvas color. Since we can't know what's behind us, we just
  -- skip fill_all entirely. plugdata's pdlua treats unpainted areas as
  -- transparent, which is what we want.

  g:set_color(c[1], c[2], c[3], self.alpha)

  if self.orient == "h" then
    -- horizontal line, centered vertically
    local y = h * 0.5
    g:draw_line(0, y, w, y, self.stroke)
  else
    -- vertical line, centered horizontally
    local x = w * 0.5
    g:draw_line(x, 0, x, h, self.stroke)
  end
end