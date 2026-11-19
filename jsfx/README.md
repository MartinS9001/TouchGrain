# TouchGrain — REAPER JSFX port

`TouchGrain.jsfx` is a single-file port of `granular_plugdata.pd`, including
its `ws_*` pdlua GUI. The DSP follows the patch object by object, and the GUI
uses the same 1197×836 layout and the same palette from `ws_theme.lua`.

## Install

1. Copy `TouchGrain.jsfx` to `<REAPER resource path>/Effects/` (find it via
   *Options → Show REAPER resource path*).
2. Optional: create `<REAPER resource path>/Data/touchgrain/` and put audio
   files there. They appear in the **Sample** slider.
3. Add **JS: TouchGrain** to a track. Arm the track and enable monitoring if
   you want to trigger it from MIDI.

## Loading audio

- **Drag and drop** any audio file onto the plugin window. The path is saved
  with the project.
- Or click **open audio** (or the Sample box) to step through the files in
  `Data/touchgrain/`, or pick one with the *Sample* slider.

As in the patch (`soundfiler read -resize`), only the first channel is
loaded. It is not resampled.

## How the patch maps to the code

| Pd | JSFX |
|---|---|
| `ws_xypad` (−100…100) → `[+ 100] [/ 2] [- 1]` chains | `apply_xy()` |
| X → pitch hsl (0.1–2), left `vcf~` centre, right gain | same |
| Y → speed hsl (0.1–4), right `vcf~` centre, left gain | same |
| chunk slider → `[* 0.001] [$1 150( [line] [s chunk-size]` | `chunkL` (Pd `[line]` with 20 ms grain) |
| `[expr (pow(2,$f1/120)-$f3)/$f2] [$1 350( [line] [phasor~]` | `recompute()`, `freqL` |
| two `[pd samplegrain]`, 180° apart, `*~ 96000`, `cos~` window, `tabread4~` | `@sample` + `tab4()` |
| `[hip~ 1] [*~ 0.2]` → 2 × `[vcf~ 1000 6]` lowpass → `[clip~ -1 1] [*~ volume]` | `@sample`, `vcf_lp()` |
| play: `[f filesize*0.0226757] [/ speed] [0, 1 $1 0( [vline~] [*~ filesize] [s~ position]` | `trigger()` |
| `[key]` / `[notein]` → select → spigot(s) → play | `@gfx` key handler / `@block` MIDI |
| `[metro 30] [snapshot~]` → XY fan amplitude and waveform playhead | `@gfx` meter block |
| `ws_peaks` (80 columns, normalized) | `compute_peaks()` |

The patch's quirks are kept on purpose, so the port sounds the same:

- **Pitch has almost no effect.** The pitch slider is multiplied by 0.001
  before `pow(2, $f1/120)`, so the ratio stays at about 1.00001. The grain
  rate therefore comes almost entirely from `(1 - speed) / chunk`.
- **The left channel is louder than the right (×4 vs ×3).** The left `vcf~`
  lowpass reaches its `[*~]` both directly and through `[*~ 3]`. The right one
  goes only through `[*~ 3]`.
- **Grain length assumes 96 kHz and play duration assumes 44.1 kHz.** These
  are the patch's `*~ 96000` and `* 0.0226757` constants.
- **The engine always sounds once a file is loaded**, even before you trigger
  play: it granulates around the current position, which starts at 0 and
  stays at the end of the file after a play.
- The unused `pd oscilatorB` subpatch was left out. Its outputs are not
  connected anywhere.

## Differences forced by REAPER / JSFX

- **No recording.** JSFX cannot write audio files, so the *Record* row
  (`writesf~` + `savepanel`) is gone. Record the track in REAPER instead. That
  slot now shows the loaded file name.
- **No file dialog.** Use drag and drop or the `Data/touchgrain` list.
- **Startup defaults.** Pd outputs silence until you touch the XY pad and the
  volume slider. The JSFX applies its parameter defaults straight away: X/Y = 0,
  chunk = 5 ms, volume = 1. The MIDI and keyboard trigger toggles start off,
  as in the patch. The trigger note defaults to 60 and the trigger key to 32
  (space).
- **Keyboard trigger.** It works only while the plugin window has focus. You
  may need *Send all keyboard input to plug-in* in the FX window's menu.
- Every control is also a slider, so you can automate it. *Play once*
  triggers on a 0→1 change.
