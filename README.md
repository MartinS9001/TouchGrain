# Weird Sh*t · Custom Objects v0.1

Two custom `pdlua` objects that carry the brand:

- **`ws_xypad`** — the XY performance pad, with audio-reactive fan-of-lines
- **`ws_waveform`** — the buffer display, rendered as dense line density

Both objects implement the Weird Sh*t visual language (cool grey paper,
slate signal blue, ink black) and are designed to drop into a plugdata
patch as ordinary Pd objects.


## Install

1. Make sure plugdata is up to date (you need pdlua support, which is
   bundled in current plugdata builds).
2. Put `ws_xypad.pd_lua` and `ws_waveform.pd_lua` in the same folder
   as the patch that uses them. (For plugin export, plugdata bundles
   these automatically when you "Save as project".)
3. Open `test_bench.pd` in plugdata to verify both render correctly.


## Sanity check before integration

Open `test_bench.pd`. You should see:

- a 420×300 XY pad on the left, with a small ink dot in the center
  and a slate fan of lines radiating outward at low opacity
- a 420×90 waveform display below it, currently empty ("— empty —")
- a set of test messages on the right to drive both objects

**Test the XY pad:**

- Click and drag inside the pad. The puck should follow your mouse, and
  the fan should re-emanate from the new position.
- Slide the `amp` slider. The fan opacity should breathe up and down with
  the value.
- Click each preset position message. The puck should snap.

**Test the waveform:**

- Click the `peaks` message. You should see ~30 vertical lines forming a
  symmetrical ramp pattern, with a faint slate window around the middle.
- Slide the `playhead` slider. An ink vertical line should move across
  the waveform.
- Click the two grain-window messages. The translucent slate rectangle
  should move and resize.
- Click `clear`. Lines disappear, "— empty —" returns.

If anything above does NOT work, see "Troubleshooting" at the bottom.


## Integration with TouchGrain

Here is the wiring sketch for the actual plugin patch. The DSP side
(your existing granular engine) plugs in where indicated.

### XY pad → speed and pitch

```
              [ws_xypad 420 300]
                |             |
              x out         y out
                |             |
        [* range_x]      [* range_y]
                |             |
     to speed param    to pitch param
```

- `x out` is 0..1. Multiply by your speed range
  (e.g. `[expr $f1 * 3.96 + 0.04]` for 0.04× to 4×).
- `y out` is 0..1. Multiply by your pitch range
  (e.g. `[expr $f1 * 48 - 24]` for ±24 semitones).

### Amplitude → XY pad audio-reactivity

You need to feed an envelope-followed amplitude into the *second*
inlet of `ws_xypad`. The standard pattern:

```
[your audio output bus] ~>
[env~ 1024]                    -- envelope follower, 1024-sample window
|
[/ 100]                        -- env~ outputs in dB-ish range, scale to 0..1
|
[clip 0 1]
|
[snapshot~]                    -- if you need to throttle GUI updates,
[metro 33]                     -- run a 30Hz metro to snapshot~ for GUI rate
|
inlet 2 of [ws_xypad]
```

Tune the `[/ 100]` divisor by ear. The visual is most expressive when
quiet passages sit around 0.1–0.2 and loud passages reach 0.7–0.9.
Never let it sit at 1.0 — the fan loses its dynamic range.

### Waveform peaks from your sample buffer

Compute peaks once when the user loads a file, then push them in as a
bulk list. Inside Pd this is awkward but doable:

```
[your_sample_array] [array_loaded_bang]
                |
[your_peaks_subpatch]
                |
[list prepend peaks]
                |
inlet 1 of [ws_waveform]
```

Inside `your_peaks_subpatch`, iterate over the array in chunks of
`samples_per_column` (where `samples_per_column = total_samples / 80`),
find the max-abs sample in each chunk, normalize to 0..1, build a list.

In plugdata you can do this in Lua too — a `ws_compute_peaks` object
would be a natural third member of the kit. (Want me to write that one
next?)

### Playhead from your granular engine

The playhead is the *read position* in the source buffer, normalized to
0..1. If your engine has a `[buffer_read_pos]` outlet:

```
[buffer_read_pos] -- in samples
|
[/ <buffer_length_in_samples>]
|
inlet 2 of [ws_waveform]
```

### Grain window from your grain parameters

The grain window shows where the current grain is reading from. Send
`[<start> <width>(` where both are 0..1.

```
[grain_position] [grain_size_normalized]
        \             /
        [pack f f]
              |
       [list prepend list]
              |
       inlet 3 of [ws_waveform]
```


## Tuning the visual feel

Three numbers in `ws_xypad.pd_lua` shape how the plugin reads. Open the
file and find the `FAN` table at the top:

- **`count`** — line density. 96 is the production default. Try 60 for
  a quieter, breathier look. Try 144 for denser/heavier (test CPU on a
  weak machine before shipping).
- **`base_alpha`** — how visible the fan is at silence. 0.22 is the
  default. Lower (0.10) makes the plugin feel more reactive (loud =
  alive, quiet = absent). Higher (0.35) makes the visual feel more
  "always present, breathing".
- **`reactivity`** — how much amplitude modulates the fan. 0.55 default.
  Higher makes it slam, lower makes it whisper.

In `ws_waveform.pd_lua`, the equivalents live in the `paint` function:

- the `0.35 + peak * 0.55` line controls waveform line opacity vs. peak.
  Keep the floor (0.35) reasonable so quiet sections still draw something
  rather than disappearing entirely.


## Known limits (be honest about these)

- **Typography:** pdlua's `draw_text` uses Pd's bundled font. You won't
  get Inter or Times in the patch window. The brand wordmark, taglines,
  and prose live in the website/manual/Bandcamp, not the plugin GUI.
- **No anti-aliasing control:** lines are rendered with whatever AA
  plugdata's NanoVG backend gives you. They look great in current builds.
- **Resizing in plugin mode:** if you export this patch as a VST/AU,
  the host gets a fixed-size window matching the canvas at export time.
  Pick the patch size carefully and commit. 720×450 or 800×500 are good
  starting frames.
- **`ws_xypad` directional weighting:** the fan currently has a subtle
  horizontal bias (rays toward left/right are slightly stronger than
  vertical). To disable, set `directionality = 1` in the paint loop.


## Troubleshooting

**Object doesn't appear / "ws_xypad: no such object":**
The `.pd_lua` files are not in plugdata's search path. Either place
them next to your patch, or add their folder via plugdata Preferences →
Paths.

**XY pad appears but fan doesn't show:**
Check `FAN.base_alpha` is > 0. If it's 0 and no amplitude is flowing
in, the fan is correctly invisible — send a constant `0.5` to inlet 2
to verify.

**Fan flickers wildly:**
Your amplitude source is noisy. Increase the smoothing coefficient
(currently `0.15`) closer to `0.05` for slower response, or upstream,
add a `[lop~ 10]` low-pass filter before `env~`.

**Waveform shows nothing after sending peaks:**
Check the list length — if you send fewer values than `columns`, the
rest will be zero (which is correct but looks empty for a short list).
For the test patch, the message has 30 values for 80 columns, so you'll
see lines only on the left third. That's expected.


## What's next in the object family

The plan, when you're ready:

1. **`ws_density_slider`** — the tick-field slider from the mockup.
   Replaces native `hsl` with the brand visual.
2. **`ws_param_readout`** — the mono+italic numeric display that pairs
   number with unit.
3. **`ws_compute_peaks`** — a Lua-side peak summarizer so you can drop
   in a sample buffer and get peaks back directly.

Each of these is in the same spirit as the two above — small, single-
purpose, brand-locked, easy to reuse across Opus 002, Opus 003, etc.
