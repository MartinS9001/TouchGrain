--[[
  ws_xypad.pd_lua  ·  v0.4
  Weird Sh*t · Opus 001
  ---------------------
  Audio-reactive XY control surface.

  v0.4 — configurable output range:
    - by default emits centered cartesian values:
        top-left  = (-100, +100)    top-right = (+100, +100)
        center    = (0, 0)
        bot-left  = (-100, -100)    bot-right = (+100, -100)
    - override via creation args or [xrange( / [yrange( / [range( messages.
    - input position messages now also use the user range, not 0..1.

  Inlets:
    1 (cold) — control:
                 [<x> <y>(                     set puck position (user range)
                 [set <x> <y>(                 same as above
                 [size W H(                    resize the box
                 [xrange LO HI(                set X output range
                 [yrange LO HI(                set Y output range
                 [range XLO XHI YLO YHI(       set both at once
                 [reload(
    2 (hot)  — amplitude in [0,1] for audio-reactivity

  Outlets:
    1 — x value in user range (float)
    2 — y value in user range (float)

  Creation args (all optional):
    [ws_xypad <w> <h> <x_min> <x_max> <y_min> <y_max>]
    defaults: 420 × 300, x:-100..100, y:-100..100

  Examples:
    [ws_xypad 420 300]                              default cartesian
    [ws_xypad 420 300 -1 1 -1 1]                    unit cartesian
    [ws_xypad 420 300 0 127 0 127]                  midi-style
    [ws_xypad 420 300 0.25 4 -24 24]                speed × pitch (touchgrain)
]]--

local XYPad = pd.Class:new():register("ws_xypad")

-- brand palette
-- Load shared brand theme (palette, fonts, stroke widths).
-- All ws_* objects share this so a single edit retints the whole kit.
local theme = require("ws_theme")

-- Local aliases — saves a level of indirection in hot paths (paint loops).
local PAPER  = theme.color.paper
local SIGNAL = theme.color.signal
local INK    = theme.color.ink
local SHADOW = theme.color.shadow
local DEEP   = theme.color.deep

-- visual tuning — these are the *reference* values at 420×300.
-- The actual rendering scales these against current size so visual weight
-- stays consistent whether the pad is tiny or huge.
local REF_SIZE      = 360    -- reference dimension (geometric mean of 420×300)
local FAN_COUNT_REF = 96     -- lines in the fan at reference size
local FAN_BASE      = 0.62   -- alpha at silence (visible from start)
local FAN_REACTIVE  = 0.38   -- additional alpha at full amplitude
local FAN_WIDTH_REF = 0.9    -- line stroke width at reference size
local FAN_REACH     = 1.5    -- rays project this many box-sizes past edge

local PUCK_RADIUS_REF = 3.5
local PUCK_RING_REF   = 11


function XYPad:initialize(sel, atoms)
  self.inlets  = 2
  self.outlets = 2

  -- initial size
  local w = type(atoms[1]) == "number" and atoms[1] or 420
  local h = type(atoms[2]) == "number" and atoms[2] or 300
  self:set_size(w, h)

  -- VALUE RANGE — what the outlets emit and what inlet 1 accepts.
  -- defaults match a centered cartesian system:
  --   top-left  = (-100, +100)    top-right = (+100, +100)
  --   center    = (0, 0)
  --   bot-left  = (-100, -100)    bot-right = (+100, -100)
  -- creation args 3..6 override: <x_min> <x_max> <y_min> <y_max>
  -- runtime: [xrange LO HI(  [yrange LO HI(  [range XLO XHI YLO YHI(
  self.x_min = type(atoms[3]) == "number" and atoms[3] or -100
  self.x_max = type(atoms[4]) == "number" and atoms[4] or  100
  self.y_min = type(atoms[5]) == "number" and atoms[5] or -100
  self.y_max = type(atoms[6]) == "number" and atoms[6] or  100

  -- Internal storage is ALWAYS normalized 0..1 — that's what the
  -- drawing math needs. We convert on emit/accept.
  -- Start at center: in default range that's (0, 0).
  self.x = 0.5
  self.y = 0.5
  self.amp = 0
  self.amp_smoothed = 0

  -- precompute fan angles at reference count.
  -- (we'll iterate over a subset at runtime if the canvas is small)
  self.angles = {}
  for i = 0, FAN_COUNT_REF - 1 do
    self.angles[i+1] = (i / FAN_COUNT_REF) * math.pi * 2
  end

  return true
end


-- ============================================================
-- RANGE CONVERSION HELPERS
-- ============================================================
local function norm(v, lo, hi)
  if hi == lo then return 0 end
  return (v - lo) / (hi - lo)
end

local function denorm(n, lo, hi)
  return lo + n * (hi - lo)
end


-- ============================================================
-- INPUT
-- ============================================================
-- inlet 1 list/set accepts USER-RANGE values (e.g. -100..100), not
-- normalized 0..1. We convert into the internal 0..1 storage.
function XYPad:in_1_list(atoms)
  local x = tonumber(atoms[1])
  local y = tonumber(atoms[2])
  if x then
    self.x = math.max(0, math.min(1, norm(x, self.x_min, self.x_max)))
  end
  if y then
    self.y = math.max(0, math.min(1, norm(y, self.y_min, self.y_max)))
  end
  self:emit()
  self:repaint()
end

function XYPad:in_1_set(args)
  self:in_1_list(args)
end

function XYPad:in_1_size(args)
  local w = math.max(80, tonumber(args[1]) or 420)
  local h = math.max(80, tonumber(args[2]) or 300)
  self:set_size(w, h)
  self:repaint()
end

-- [xrange LO HI( — set the X output range without touching Y
function XYPad:in_1_xrange(args)
  local lo = tonumber(args[1])
  local hi = tonumber(args[2])
  if lo and hi and hi ~= lo then
    self.x_min = lo
    self.x_max = hi
    self:emit()
    self:repaint()
  end
end

-- [yrange LO HI( — set the Y output range without touching X
function XYPad:in_1_yrange(args)
  local lo = tonumber(args[1])
  local hi = tonumber(args[2])
  if lo and hi and hi ~= lo then
    self.y_min = lo
    self.y_max = hi
    self:emit()
    self:repaint()
  end
end

-- [range XLO XHI YLO YHI( — set both ranges at once
function XYPad:in_1_range(args)
  local xlo = tonumber(args[1])
  local xhi = tonumber(args[2])
  local ylo = tonumber(args[3])
  local yhi = tonumber(args[4])
  if xlo and xhi and xhi ~= xlo then
    self.x_min = xlo
    self.x_max = xhi
  end
  if ylo and yhi and yhi ~= ylo then
    self.y_min = ylo
    self.y_max = yhi
  end
  self:emit()
  self:repaint()
end

function XYPad:in_2_float(v)
  v = math.max(0, math.min(1, v))
  self.amp = v
  self.amp_smoothed = self.amp_smoothed + (v - self.amp_smoothed) * 0.15
  self:repaint()
end


-- ============================================================
-- MOUSE — use self:get_size() for live dimensions
-- ============================================================
function XYPad:mouse_down(x, y)
  self:update_from_mouse(x, y)
end

function XYPad:mouse_drag(x, y)
  self:update_from_mouse(x, y)
end

function XYPad:update_from_mouse(mx, my)
  local w, h = self:get_size()
  local nx = math.max(0, math.min(1, mx / w))
  local ny = math.max(0, math.min(1, 1 - (my / h)))  -- Y flipped: up = high
  self.x = nx
  self.y = ny
  self:emit()
  self:repaint()
end

-- emit USER-RANGE values, not normalized 0..1
function XYPad:emit()
  local out_x = denorm(self.x, self.x_min, self.x_max)
  local out_y = denorm(self.y, self.y_min, self.y_max)
  self:outlet(1, "float", { out_x })
  self:outlet(2, "float", { out_y })
end


-- ============================================================
-- PAINT — use self:get_size() for live dimensions
-- ============================================================
function XYPad:paint(g)
  local w, h = self:get_size()

  -- size ratio: how big is this canvas relative to the reference size?
  -- using geometric mean keeps the scale stable under non-square aspect ratios.
  local size_ratio = math.sqrt(w * h) / REF_SIZE

  -- Scale stroke widths LESS than linearly — pure linear gets too thick
  -- at large sizes and too thin at small ones. sqrt gives a more pleasant
  -- curve: at 0.5x the reference, widths are at 0.71x; at 2x, widths are at 1.41x.
  -- Also enforce a minimum so very small canvases still draw visible lines.
  local stroke_scale = math.max(0.7, math.sqrt(size_ratio))

  local fan_width  = FAN_WIDTH_REF * stroke_scale
  local puck_r     = math.max(2, PUCK_RADIUS_REF * stroke_scale)
  local puck_ring  = math.max(6, PUCK_RING_REF * stroke_scale)

  -- Fan count also scales with size — fewer lines when small keeps the
  -- visual coherent without overcrowding. Step through the precomputed
  -- angle table at intervals.
  local fan_count = math.max(48, math.min(FAN_COUNT_REF,
                              math.floor(FAN_COUNT_REF * math.sqrt(size_ratio))))
  local step = FAN_COUNT_REF / fan_count

  -- puck pixel position (Y flipped: 0 at bottom for the user's mental model)
  local px = self.x * w
  local py = (1 - self.y) * h

  -- 1. paper background + standard object border
  g:set_color(PAPER[1], PAPER[2], PAPER[3])
  g:fill_rect(0, 0, w, h)

  -- 2. quadrant axes
  g:set_color(SHADOW[1], SHADOW[2], SHADOW[3], 0.65)
  g:draw_line(w * 0.5, 0, w * 0.5, h, 0.5 * stroke_scale)
  g:draw_line(0, h * 0.5, w, h * 0.5, 0.5 * stroke_scale)

  -- 3. the fan
  local reach = math.max(w, h) * FAN_REACH
  local amp = self.amp_smoothed

  for i = 0, fan_count - 1 do
    local idx = math.floor(i * step) + 1
    local a = self.angles[idx]
    local dx = math.cos(a)
    local dy = math.sin(a)
    local x2 = px + dx * reach
    local y2 = py + dy * reach

    -- subtle horizontal bias gives the fan a sense of "facing" outward
    local directionality = 0.6 + 0.4 * math.abs(dx)
    local alpha = FAN_BASE + (amp * FAN_REACTIVE * directionality)
    if alpha > 1 then alpha = 1 end

    g:set_color(SIGNAL[1], SIGNAL[2], SIGNAL[3], alpha)
    g:draw_line(px, py, x2, y2, fan_width)
  end

  -- 4. dashed crosshair through puck
  g:set_color(INK[1], INK[2], INK[3], 0.55)
  local dash = math.max(2, 3 * stroke_scale)
  local gap  = math.max(3, 4 * stroke_scale)
  local cross_w = 0.5 * stroke_scale
  local at = 0
  while at < h do
    g:draw_line(px, at, px, math.min(at + dash, h), cross_w)
    at = at + dash + gap
  end
  at = 0
  while at < w do
    g:draw_line(at, py, math.min(at + dash, w), py, cross_w)
    at = at + dash + gap
  end

  -- 5. the puck — ink dot + hairline ring
  g:set_color(INK[1], INK[2], INK[3])
  g:fill_ellipse(px - puck_r, py - puck_r, puck_r * 2, puck_r * 2)

  g:set_color(INK[1], INK[2], INK[3], 0.4)
  g:stroke_ellipse(px - puck_ring, py - puck_ring,
                   puck_ring * 2, puck_ring * 2, 0.6 * stroke_scale)

  -- 6. signal-blue border — inset by half stroke-width so all four sides
  -- render fully inside the canvas. Without the inset, the top and right
  -- edges of the stroke fall outside the drawable area and disappear.
  local border_w = 0.8 * stroke_scale
  local inset = border_w * 0.5
  g:set_color(SIGNAL[1], SIGNAL[2], SIGNAL[3])
  g:stroke_rect(inset, inset, w - border_w, h - border_w, border_w)
end


-- live-reload support: send [reload( to inlet 1 to re-source the file
function XYPad:in_1_reload()
  self:dofilex(self._scriptname)
end
