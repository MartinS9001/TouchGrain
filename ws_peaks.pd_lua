--[[
  ws_peaks.pd_lua  ·  v0.1
  Weird Sh*t · helper utility
  ---------------------------
  Reads a Pd array (table) and outputs a "peaks" list ready to feed
  directly into [ws_waveform]'s left inlet.

  Each output value is the max absolute sample in one slice of the array,
  normalized to 0..1 against the maximum found across all slices. This
  produces a peak-meter-style summary suitable for visualization.

  Inlet 1 (cold):
    [bang(           compute peaks and output the list
    [columns N(      set the number of output values (default 80)
    [array NAME(     change the source array name
    [reload(         re-source this file (live-coding)

  Creation args:
    [ws_peaks <array_name> <columns>]
    array_name — name of the Pd array to read (required)
    columns    — number of output peak values (optional, default 80)

  Output:
    [peaks <v0> <v1> <v2> ... <vN-1>(   one float per column, each 0..1

  Wire this object's outlet to [ws_waveform]'s LEFT inlet.

  Example patch fragment:

      [bang(
        |
      [ws_peaks table4 80]
        |
      [ws_waveform 420 90 80]
]]--

local Peaks = pd.Class:new():register("ws_peaks")


function Peaks:initialize(sel, atoms)
  self.inlets  = 1
  self.outlets = 1

  -- creation arg 1: array name
  if type(atoms[1]) == "string" then
    self.tabname = atoms[1]
  else
    self:error("ws_peaks: expected array name as first creation arg")
    return false
  end

  -- creation arg 2: number of columns
  self.columns = type(atoms[2]) == "number"
                 and math.max(8, math.min(400, math.floor(atoms[2])))
                 or 80

  return true
end


-- ============================================================
-- bang on inlet 1 — read array, compute peaks, emit list
-- ============================================================
function Peaks:in_1_bang()
  local t = pd.Table:new():sync(self.tabname)
  if t == nil then
    self:error(string.format("ws_peaks: array '%s' not found", self.tabname))
    return
  end

  local len = t:length()
  if len < 1 then
    self:error(string.format("ws_peaks: array '%s' is empty", self.tabname))
    return
  end

  -- chunk the array into self.columns slices; for each slice take the
  -- max absolute sample value.
  local samples_per_col = len / self.columns
  local peaks = {}
  local max_peak = 0

  for col = 1, self.columns do
    local from = math.floor((col - 1) * samples_per_col)
    local to   = math.floor(col * samples_per_col) - 1
    if to < from then to = from end
    if to >= len then to = len - 1 end

    local peak = 0
    for i = from, to do
      local s = t:get(i)
      if s then
        local a = math.abs(s)
        if a > peak then peak = a end
      end
    end

    peaks[col] = peak
    if peak > max_peak then max_peak = peak end
  end

  -- normalize against the global max so the waveform always uses
  -- the full vertical range, regardless of the recorded level.
  -- if you'd rather keep absolute level (useful for level meters),
  -- comment out this block.
  if max_peak > 0 then
    for i = 1, self.columns do
      peaks[i] = peaks[i] / max_peak
    end
  end

  -- emit as a list with the "peaks" selector so it routes directly
  -- to [ws_waveform]'s peaks handler.
  self:outlet(1, "peaks", peaks)
end


-- ============================================================
-- control messages
-- ============================================================
function Peaks:in_1_columns(args)
  local n = math.max(8, math.min(400, math.floor(tonumber(args[1]) or 80)))
  self.columns = n
end

function Peaks:in_1_array(args)
  if type(args[1]) == "string" then
    self.tabname = args[1]
  end
end

function Peaks:in_1_reload()
  self:dofilex(self._scriptname)
end
