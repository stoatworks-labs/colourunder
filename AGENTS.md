# AGENTS.md — Colourunder

Onboarding for whoever (or whatever) picks this up next. `CLAUDE.md` is the short
command reference; this is the *why*. Read "What is actually verified" before you tell
anybody this works.

---

## What the plugin is

VHS's helical-scan colour-under recording as an FFGL 2.1 effect (`CU01`, shown as
`SW Colourunder`) for Resolume Arena and Avenue. C++17 + GLSL 4.10, CMake, universal
macOS `.bundle` and (by CI; run only in Arena on win-lab, see Release) a Windows `.dll`.
MIT, public at `github.com/stoatworks-labs/colourunder`.

And, since 2026-10-03, the same deck as an **OpenFX** image effect (`Colourunder`,
`com.stoatworks.colourunder`, grouping Stoatworks) for DaVinci Resolve, Vegas, Nuke and
Natron: a CPU render, `Colourunder.ofx.bundle` for macOS (universal), Win64 and Linux
(glibc 2.28). See "The OpenFX build" below.

Built 2026-09-25 (tranche five; Allan's own pick) in one session from
`specs/SPEC-colourunder.md` with `BRIEF.md` and `BRIEF-ADDENDUM.md`: gate for the plugin
shape, the harness, `--pipe`, the software-renderer pass, verify and the sweep; clamp for
the two rasters and the clock (standards' before it); tinsel for `PassBuffer` and the trap
list; toner for the output-alpha decision; ferric and old-cathode read as the neighbours
it must not duplicate.

Released at **v0.1.0** (2026-09-25); **v0.2.0** added the OpenFX build. **v0.2.1**
adds six Arena-native presets (see "Arena-native presets") and the fixes under
"Resolume's habits, found for v0.2.1" in the traps; the OpenFX build is unchanged in
behaviour. On macOS Resolume has only driven it through its REST API (the presets);
v0.2.1 on Windows: Arena 7.27.1 on win-lab (Mesa llvmpipe) loaded it with every control as declared and listed and recalled all 6 presets exactly; the gate passed 9 checks and failed none.

---

## The one idea

**VHS cannot record colour at its broadcast frequency, so it heterodynes the chroma down
to about 627 kHz (PAL) or 629 kHz (NTSC) under the luma's FM carrier, and back up on
playback.** Model that and the spinning heads it rides on, and the look falls out:

| the stage | what comes out |
| --- | --- |
| chroma recorded as a narrow band under the FM luma | **colour smears**: half amplitude at 0.5 MHz, 39 lines of chroma against luma's 234 (SP) |
| the playback filters' group delay | **colour arrives late**, right of every edge |
| noise added to the colour-under band, then the playback filter | **blotches, not grain**: horizontal streaks of colour noise |
| FM luma: noise rising with frequency, de-emphasis | fine horizontal luma noise, more at LP and EP |
| the playback phase error, per line, smooth down the field | **NTSC: hue wanders. PAL: the alternating V axis and the 1H average turn it into desaturation** |
| the 1H comb (NTSC's crosstalk canceller, PAL's delay line) | chroma's vertical resolution halved, both standards |
| two heads, switching 6.5 H before V sync | **the bottom lines tear sideways** and a switching transient lands on the switch line |
| the head's path against the recorded track | **a noise bar** where it reads the wrong track; it rests in the vertical interval and walks up the picture as the tracking error drifts |
| missing oxide | a white streak, or with **DOC** the line 1H before repeated |
| a copy of a copy | the whole chain again: chroma at 0.35 MHz after two, the delay twice, the noise added again |

### The pipeline (Shaders.h has the pass list)

    host --intakev--> N lines x W       (area average of host rows onto the standard's lines)
         --intakeh--> N lines x Ws      (Y' through the Speed's Gaussian; U, V a k-pixel box)
    per generation:
         noise  -> white noise, seeded by ( video frame, generation )
         tape   -> luma filter + FM noise; chroma filter (with delay) + chroma noise;
                   the bar; the switching transient; the phase rotation; dropouts flagged
         comb   -> chroma averaged with line l - 2 (1H earlier, same field)
         doc    -> flagged samples from the nearest clean line 1H, 2H ... earlier (DOC on)
    display --> each host row its nearest line; Catmull-Rom across, displaced by the line's
                time-base (the head switch recovering, the bar's jitter); Y'UV -> R'G'B'; Mix

### How this differs from ferric and old-cathode

- **ferric** is time-base error (wow, flutter, scrape as one scalar error in tape time)
  and the noise-reduction round trip. Colourunder has neither: its only time-base is the
  head switch's step and the bar's lost sync, and it has no compander.
- **old-cathode** is the broadcast composite route: a subcarrier, dot crawl,
  cross-colour, ghosting, interlace twitter, a CRT. Colourunder never makes a composite:
  its chroma is band-limited as a baseband U/V pair (the colour-under band's equivalent),
  so there is no dot crawl and no cross-colour. Where they overlap:
  - **The head switch.** old-cathode's is a smoothstep over the bottom 0–7% of the frame
    with a random per-line shift. Here it is the colour-under recorder's own mechanism:
    the switch lands at a stated line — 6.5 H before each field's V sync, which from
    BT.470 / SMPTE 170M line numbering is 4.0 lines before the end of a PAL field's active
    picture and 3.5 on NTSC (so NTSC's switch cuts a line in half, 22.38 us in) — and the
    lines after it are displaced by the head-to-head step, recovering with the TV's AFC
    (e^-n/12 lines), plus a 2 us switching transient on the tape, on the switch line from
    the switch instant, its strength min(1, 1.5 x Head Switch) and none at Head Switch 0
    (`frame::Make` sets `burstLine` to -1). Every generation's deck
    switches at the same place, so the step accumulates with Generation.
  - **Tracking.** old-cathode's band is a sine-driven position with a fixed width. Here
    the bar is where the head crosses between two tracks of its azimuth, from a stated
    geometry (the head crosses 2 track pitches a field; the FM demodulator loses lock below
    6% RF), resting in the vertical interval at zero error and moved by a seeded drifting
    error.
  - **PAL.** old-cathode averages two decoded lines of a composite. Here the average is
    of the colour-under chroma and applies to NTSC too (the crosstalk comb), which is why
    NTSC's hue error survives it and PAL's does not.

---

## The shape of the code

| file | what |
| --- | --- |
| `source/Model.{h,cpp}` | The deck as arithmetic: the two standards, the band edges, the Gaussian kernels, the display and box gains, the tracking geometry and drift, the head switch, dropouts, the phase error, the hash, the `Perturb` bits. No GL. |
| `source/Controls.{h,cpp}` | Every 0..1 slider to its physical unit. |
| `source/Clock.{h,cpp}` | clamp's clock: unit voting, origin + offset in double. FFGL only. From v0.2.1 the fleet's repeat guard (`kRepeatSeconds` 0.0005, `kMaxRepeats` 8), checked before the vote, and the frame the unit settles on steps on the wall clock, then anchors to host time. `SetWallForTest` plays the wall clock for `cutest --clock`. |
| `source/Frame.{h,cpp}` | The per-frame CPU half, `frame::Make`: the settings, the raster, the nine kernels, LineData, each generation's seed and dropouts, every scalar the passes take. Both builds run it. The defaults (`frame::Values`). No GL. |
| `source/CpuPasses.{h,cpp}` | The seven fragment shaders' per-pixel work in C++, for the OpenFX build, `//= mirrored` line for line. No GL. |
| `source/Shaders.{h,cpp}` | Eight shaders: vertex, intakev, intakeh, noise, tape, comb, doc, display. |
| `source/Colourunder.{h,cpp}` | The FFGL plugin: parameters, the clock, the plan turned into uniforms, the passes, the test hooks (from v0.2.1 also `SetWallClockForTest` and `ClockScaleForTest`). |
| `source/GLState.h` | From v0.2.1, `HostGLState` (the fleet's guard, slowscan's and flyback's, sized to this plugin): the host's GL state saved on entry to InitGL, ProcessOpenGL and DeInitGL and put back on every return; blend, depth, scissor and cull off, every channel written, no pixel buffer bound and pixel-store row lengths and skips at 0 for the passes meanwhile. |
| `source/ArenaPresets.{h,cpp}`, `cmake/ArenaPresets.cmake` | From v0.2.1, the fleet kit's preset installer, vendored: Resolume's preset folder, once per process, only inside Arena or Avenue. |
| `presets/arena.json`, `presets/arena/`, `presets/arena-schema.json` | The six Arena presets, written by hand (there is no Preset control); the XML the kit builds from them, committed and compiled in (`arena_presets_embed(colourunder_core … CU01)`); the control list harvested from Arena 7.29. |
| `source/ofx/ColourunderOFX.cpp` | The OpenFX plugin: parameters, marshalling, the host's thread pool. No arithmetic. |
| `source/ofx/StoatworksAboutOFX.h`, `external/openfx/` | The fleet's OFX About block (generated by sync-about) and the vendored OFX SDK subset (BSD-3), both verbatim copies. |
| `source/PassBuffer.*` | tinsel's FFGLFBO with the leak fixed. |
| `source/Diag.{h,cpp}` | A log file, for the shader that will not compile. From v0.2.1 the folder is made (mkdir(2), a component at a time) and the file named on the first line logged, under the lock; `COLOURUNDER_LOG_DIR` overrides the folder and is read then. |
| `tools/cutest/main.cpp` | The harness. |
| `tools/sweep.py`, `tools/verify.sh` | Every control alive; everything, in one go. |

---

## Traps

### ☠️ GLSL's sin and cos are the driver's, and the software renderer's are 8e-4 rad out

The phase rotation was first `cos( phi )`, `sin( phi )` in the tape shader. On this Mac's
GPU `--pal` read 2e-7; on Apple's software renderer (CI's) PAL's saturation was 3.6e-4 off
cos 20° and NTSC's hue 8.1e-4 rad off 20°. GLSL 4.10 does not specify their precision.
The cos and sin now come from double on the CPU in `LineData`; the shaders do no
trigonometry at all. Found only because verify runs every check on the software renderer.

### ☠️ The display and the intake cost bandwidth, so the band edges must be the chain's

At 1280 wide the line raster is 640 samples (k = 2) and the display's Catmull-Rom has a
gain of ~0.96 at 3 MHz: `--chroma` measured SP luma half amplitude at **2.886 MHz**, not 3.
The first generation's Gaussians are now designed with the display's gain and the
intake's box gain in (`Model::SigmaUsWith`, `DisplayGain`, `BoxGain`), so the chain is
half at the stated frequency at every raster; the check compares with the stated number,
not with a copy of the design.

### ☠️ `floor( 4 sigma )` taps is not 4 sigma

At σ = 1.24 px (NTSC LP luma at 960 wide) a kernel reaching `floor( 4σ )` = 4 taps stops
at 3.2σ, drops a 1.3e-3 tail, and moved the band edge 3e-4 MHz — over a tolerance that
had been derived assuming a 4σ truncation. `--chroma` at 960x540 in verify caught it. The
kernel now reaches `ceil` past 4σ on both sides, which is what the tolerance assumes;
every band edge then measured within 1e-5 MHz.

### ☠️ The demo clips are black where they are transparent, so do not multiply by alpha

The intake first recorded `rgb × a` ("the picture over black"). On Resolume's clips with
alpha (Trinity_09 is 93% alpha 0, BattleWeapon_Tank_09 61%) rgb ≤ a on 99.6% of pixels:
they are already premultiplied, and a second multiply darkens every soft edge. The
intake records the picture as handed over; output alpha is `mix( src.a, 1, Mix )`
(toner's rule: a tape has no alpha).

### ☠️ Fewer host rows than lines means lines you cannot see

At 320x180 PAL the display shows every 3.2th line, so the dropout on line 289 and its
replacement, line 287, are never both on screen. `--doc` reads the line raster the
display samples (`ReadLinesForTest`) at every raster, and also compares the on-screen rows
where both lines are shown (H ≥ N: 1280x720).

### ☠️ The tracking geometry cannot be narrow, absent at zero error and linear in RF all at once

With a fixed slope S across the field and RF = 1 − distance to the nearest own track, a
bar of width w needs S = 2 RF_th / w; a small S makes a wide bar, and a large S puts the
crossover somewhere in every field. The resolution: S = 2 pitches a field (exactly one
crossover per field), a sharp FM threshold (RF_th = 0.06, so the core is ~19 lines), and
the crossover resting in the middle of the vertical interval at zero error, where it
hides. The noise flank (the gain rising below 15% RF) still reaches the bottom few lines
at zero error; a well-tracked VHS is noisier at the bottom, so it stays.

### Tolerance arithmetic done once wrongly

The first estimate of the half-amplitude error from truncation was 2.3e-5 MHz; the right
bound for a normalised truncated Gaussian at H = 1/2 is 3T relative (T the two tails),
7e-5 MHz for chroma. Generation 2 measured 9e-5 against a bound of 9.7e-5 before the
reach fix. The tolerances are now computed by `halfTolerance()` from that derivation.

### The worktree guard did not fire

`~/dev/colourunder` is outside `~/Projects`, and every git call was `git -C
~/dev/colourunder`; no `CLAUDE_WORKTREE_EXEMPT=1` was needed.

### Resolume's habits, found for v0.2.1

Each was a real defect, and each has a check that fails on v0.2.0's code. None has a
`Perturb` bit: the old figures below are v0.2.0's code under the new checks, and
`cutest --negative` still runs eight.

**The host's GL state, both ways.** A draw handed Resolume back no program, no vertex
array, no array buffer, units 0-2 unbound, the active unit moved to 0, a different read
framebuffer and, on any frame a buffer was (re)allocated (the first, a resize, a change of
Standard), a clear colour of transparent black; InitGL changed the vertex array and array
buffer bindings. None of it shows offline, where the harness sets its own state before every
frame. The other way, a host's blend blended every pass into the last frame's buffers (the
tape writes the dropout flag into alpha, mostly 0), a scissor clipped the passes to a corner
of the line raster, a colour mask without alpha lost the flags, and a bound pixel-unpack
buffer made the LineData upload and every buffer's allocation read from it: every frame
FF_FAIL. **`HostGLState` (`GLState.h`) wraps InitGL, ProcessOpenGL and DeInitGL**: it
saves all of it on entry, sets what the passes assume, and puts the host's back on every
return. `cutest --glstate` dirties every item (twice: no unpack buffer, and one bound), runs
InitGL, eight frames and DeInitGL, reads every item back after each, and compares the last
frame with a clean context's: v0.2.0's code failed 6 of 10 (8 items wrong a frame, 172 800 of
230 400 values off, every frame FF_FAIL with an unpack buffer bound); now 10 of 10, on the
software renderer too.

**`HostGLState` restores the host's state, but the passes still need `hostViewport`
before the display pass.** The guard puts the viewport back on the way OUT; the display
pass draws into the host's framebuffer after the line-raster passes have set their own
viewports, so `ProcessOpenGL` still reads `GL_VIEWPORT` into `hostViewport` at the top and
sets it before the display (the `ScopedFBOBinding` note below stays true). Don't drop that
read because the guard exists.

**Repeats moved the tape before the unit was settled.** Resolume draws each instant two or
more times (the output, the preview, a thumbnail) at one SetTime. Until the unit is voted
the clock runs on the wall clock, which moves between the draws of one instant, so the
preview and the output showed different video frames of noise, and the vote's memory moved
per draw. **The repeat guard is first in `Clock::Update`, before the vote**: a host time
that moved by under `kRepeatSeconds` (0.0005 s; scaled by 1 until the unit is known, and a
repeat is exactly 0 in either unit), and not backwards, moves nothing, not the clock and not
the vote's last time, for up to `kMaxRepeats` (8) in a row; more is a stopped host clock and
every draw counts again. `cutest --clock`: v0.2.0's clock moved 4 of 40 instants between
draws in every scenario that draws an instant more than once.

**The frame the unit settled on stepped across the two clocks**: the host's time, scaled,
less the wall clock's last reading. With Resolume's huge clock that was a jump, one nominal
frame whatever the real one was (2 ms off at 60 fps); with a host clock that started up to
half a second before the plugin's first frame it was believed (0.3 s off with a millisecond
clock 300 ms ahead). **That frame now steps on the wall clock, as the frames before it did,
and the clock then anchors to host time** (`settledNow` in `Clock::Update`). `cutest
--clock`: v0.2.0's clock failed 8 of 16; now 16 of 16, every instant within 1e-9 s of the
host's frame (measured at most 6.6e-11 s).

**The wall clock's start is shared by the whole process.** `wallSeconds()` measures from a
function-static `steady_clock` reading taken on the first call by any instance, so a second
instance's wall clock does not start at 0 on its first frame. Nothing may assume it does;
`cutest --clock` plays the wall clock with `SetWallForTest` (instant n at n / fps, each
repeat 1 ms after the one before) rather than sleeping or trusting that start.

**The constructor took 6.9 ms**: it called `diag::init()`, which ran `mkdir -p` through
`std::system()`, and a quote in the path (in `$HOME`, say) was a shell syntax error, so no
folder and no log. Arena 7.29 instantiates the next plugin while it deinitialises the last
on another thread, and a slow constructor loses the SDK's prototype mid-instantiateGL.
**Never call `diag::init()` from a constructor.** The log now opens on its first line,
under the lock, making its folder with mkdir(2) one component at a time, and the override
is read at that first line; the plugin's own first line is InitGL's. `cutest --construct`
times the process's FIRST `Colourunder` (`main()` runs it before any other check, whatever
order they are given in), checks that no folder was made, and that the first line opens the
log where `COLOURUNDER_LOG_DIR` names at that moment, through a path with a quote and a
space: 6.9 ms on v0.2.0's code, 31 µs now, against a 1 ms bound. The one thing the
constructor does that may touch the disk is `installBundled` (the presets), only inside
Arena or Avenue; its logger (`presetLog`) calls `diag::init()` itself so the installer's line
is not lost.

**The log-folder override was read from `FILAMENT_LOG_DIR`**, a slip carried over from the
plugin Colourunder was made from. It is `COLOURUNDER_LOG_DIR` now. A copied `Diag.cpp`
keeps the source plugin's variable: check it.

### Inherited from the fleet, and all still true here

`ScopedFBOBinding` does not restore the viewport (the host's is captured first and put back
before the display pass); every `ffglex::Scoped*` clears to 0 on exit, so every `Ensure()`
and the `LineData` upload happen before the passes bind anything; `FFGLFBO::Release()` leaks
the colour texture (`PassBuffer::Destroy()` deletes it first); `FFGLShader::Set` has no array
overload (kernels go through `glUniform1fv`); `SetParamInfo` clamps a STANDARD default into
0..1; the core is an **OBJECT** library; `SetTextParameter` must return `FF_SUCCESS` for the
About block; the harness drives a synthetic clock; an option's range reads back 0..1 (the
harness lists options by element count and integers by their real range); Resolume's clock
overflows a float, so time is double and frame-relative and the shaders see no clock;
GLSL 4.10's reserved words (`packed`, `sample`, `input`, `output`, `filter`, `common`,
`active`, `half`, `patch`, `flat`, `layout`) are not identifiers (verify greps); no `M_PI`
(`kPi`), `<cmath>` included, no `far` or `near`; randomness is PCG integer hashing; the demo
clips carry alpha.

---

## The colour-under facts, and which are confirmed

ATTRIBUTIONS.md has the sources in full.

| figure | value here | status |
| --- | --- | --- |
| PAL colour-under carrier | 40.125 fH = 626.953 kHz | **confirmed** (vhs-decode citing IEC 774-1; digital-archivist.com; US 5,500,739) |
| NTSC colour-under carrier | 40 fH = 629.371 kHz | **confirmed** (same three) |
| chroma bandwidth | half amplitude at 0.5 MHz (39.0 lines PAL, 39.5 NTSC) | **unconfirmed**: US 5,500,739 gives sidebands ±500 kHz; Wikipedia gives 300 kHz baseband. The spec's "about 40 lines" matches 0.5 MHz |
| luma SP | half amplitude 3.0 MHz (234 lines PAL) | **confirmed** (Wikipedia's 3 MHz and 240 TVL agree with each other) |
| luma LP | 2.76 MHz (230/250 of SP) | **unconfirmed**: one source's line counts |
| luma EP | 2.4 MHz | **unconfirmed**: no source gives a number |
| head switch | 6.5 H before V sync (±1.5 H) | **confirmed** (four US patents quoting the VHS standard) |
| where that is in the picture | 4.0 lines before a PAL field's active end, 3.5 NTSC | **derived** from BT.470-6 / SMPTE 170M line numbering and the 576/480 digital rasters; the half-line placement is simplified (see Decisions) |
| de-emphasis corner (FM noise shape) | 273.76 kHz | **unconfirmed**: vhs-decode, citing IEC 774-1 p. 67 |
| noise levels, AFC time constant, head-switch step, tracking slope and threshold, dropout rate and length | see Model.h | **chosen**, not sourced |

The IEC 774-1 standard itself was not read; every "IEC" figure above is second-hand.

---

## Would this hold on another rasteriser, at another raster?

One line per check. Every check ran at 320x180, 960x540 and 1280x720 and on Apple's
software renderer at 320x180 in `verify.sh`, except v0.2.1's `--clock` and `--construct`,
which run once, in its "host" step. T = erfc(4/√2) = 6.3e-5, the two tails of a
Gaussian truncated at 4σ. `kU` = 2^-24.

| check | what it measures | tolerance and where it comes from | raster / renderer dependence |
| --- | --- | --- | --- |
| `--chroma` chroma | the frequency where a rendered chroma cosine's fitted amplitude is 1/2, by 20-step bisection, both standards | `halfTolerance`: 2 × ε f / (2 ln 2), ε = 3T (truncation) + 1e-5 (float) + 1e-3 at k > 1 (Catmull-Rom images leaking into the fit); 1.4e-4 MHz (k = 1), 8.7e-4 (k = 2). Measured ≤ 1e-5 | none by design: the chain is designed to the stated edge at every k |
| `--chroma` luma | the same for Y' at SP, LP, EP | the same formula at the luma edge: 6.9e-4–8.7e-4 MHz (k = 1), 4.2e-3–5.2e-3 (k = 2). Measured ≤ 1e-4 | **only where σ ≥ 1 host px** (960, 1280): at 320 wide Nyquist is 3.08 MHz and a sampled Gaussian cannot hold a 3 MHz edge; there the check asserts luma ≥ 0.95 at 0.5 MHz instead, and says why |
| `--delay` edge | the lag between the centroids of the chroma and luma edges' derivatives | **3e-3 px**: the truncated kernel's centroid moves at most one edge tap's weight (G(4σ) / σ√2π ≈ 2e-5) times 4σ ≈ 28 px, 6e-4, ×5. Measured ≤ 1e-4 px | k = 1 only: at k = 2 the display's two phases make the derivative centroid a Catmull-Rom artefact with no clean bound; reported, not asserted |
| `--delay` phase | the lag from the fitted phases of 0.12 MHz luma and chroma cosines | **1e-2 px**: the fit is exact for a sinusoid; the reconstruction's phase classes are symmetric so bias no phase; image leakage ≤ 1e-3 rad at this frequency. Measured ≤ 1e-4 px | any k; whole-pixel (5 px) and fractional delays |
| `--switch` | which rows of a Head Switch 1 render differ from Head Switch 0: none above the stated line, the first where predicted, every row below torn across most of its width, NTSC's cut line untouched before 22.38 µs | **exact** (bitwise equality of the rows above; row mapping is integer) | none: line positions are integers on the line raster, the row→line map is exact |
| `--pal` | per displayed row, hue and saturation of a flat colour with a forced 20° phase error | **1e-4** rad and relative: ~10 float operations on U, V ≈ 0.1 give ≤ 1e-6 absolute, 1e-5 relative, ×10; cos and sin from double. Measured ≤ 2.2e-7 | the first two lines have no line 1H before; skipped |
| `--doc` | the dropout's samples against line l − 2's, and on screen (H ≥ N) the rows of both lines where every Catmull-Rom tap is inside the dropout | **exact**, bitwise, with noise on | none: a texel copy |
| `--generation` | generation 2's gain over generation 1's at 0.15–0.6 MHz against the stated tape Gaussian; the two-generation half amplitude; the lag doubled | ratio **5e-4** (the extra kernel's truncation ≤ T(1 + 1/G) ≈ 2.3e-4 at G ≥ 0.37, ×2); half at k = 1 `halfTolerance` for two Gaussians, 2e-4 MHz; lag 1e-2 px. Measured ≤ 1.2e-4, 4e-5 MHz | at k > 1 the first generation's own Gaussian is narrower than the tape's (it carries the display's gain), so the 0.5/√2 figure is k = 1 only; the ratio holds everywhere |
| `--tracking` profile | the chroma lost on every field line (from the line raster) against the stated geometry, 9 forced errors and 51 drifting frames over 20 s | **1e-4**: float U, V ≈ 0.09 (1e-5 relative) and a float weight; ×10. Measured ≤ 2.4e-7 | none: per-line, CPU-computed |
| `--tracking` widening | visible bar lines non-decreasing as the error rises 0–0.15 pitch, 0 at rest | exact integer counts | none |
| `--tracking` walk | the drifting error's range over 20 s | ≥ 0.3 pitch (a property of the seed, stated) | none |
| `--tracking` frame rate | the error after 1.5 s at 60 and at 144 fps | **1e-12**: double clock, two different sums of deltas | none |
| `--resize` | every subpixel of frames 40–59 after a resize to 1.5x and back, noise, bar, dropouts, switch, 2 generations on | **4 × 2 kU** relative (gate's allowance for a non-repeatable software renderer). Measured 0 | none: nothing on the GPU survives a frame |
| `--cpu` | the OpenFX build's `cpu::Render` against the plugin's GL passes on the same frames (0, 1, 7, 24, 61 at 60 fps) of the moving card, noise on, at four settings; the threaded CPU render against the serial one; a control (Chroma Delay 0.45 against 0.46) that must fail | float **3e-5** (the deepest chain, a 96-tap convolution a generation over 5 generations, ~500 operations each free to differ by an FMA or a reciprocal, × 2^-24), at most **1** 8-bit level, on at most **1.5 %** of values (2 × 3e-5 × 255). Measured ≤ 6.6e-7, ≤ 0.0012 %; threaded = serial bitwise | none by design; the software renderer measured 6.6e-7 too |
| `--glstate` (v0.2.1) | a host state that is no default (draw and read framebuffers, viewport, clear colour, a colour mask without alpha, blend, scissor, depth, cull, program, vertex array, array buffer, textures on units 0-2 with unit 3 active, a pixel-pack buffer, pixel-store alignments, row lengths and skips; in one of two runs a pixel-unpack buffer bound) through InitGL, 8 frames of the moving card (the first allocates every buffer) and DeInitGL | **exact**: every item as it was handed over after each call, no frame failed, no GL error; the last frame against the clean context's within 4 × 2 kU relative (`--resize`'s allowance for the software renderer). Measured 0 of 230 400 values different (320x180) | the picture at the raster given; state restoration is API, not raster |
| `--clock` (v0.2.1) | the unit left to the vote, the wall clock played by `SetWallForTest`: Resolume's ms from 499 000 000 at 60, 30 (three draws an instant) and 25 fps (two), a ms clock 300 ms ahead of the first frame, a seconds host drawn once; 40 instants each; and a host clock stuck at one value | every repeat reads its first draw's seconds **exactly**; the unit settled by instant 8 (it settles at 4); each instant steps by the host's 1 / fps within **1e-9 s** (the host's ms × 0.001 at 5e5 s is ~6e-11 out), the settling instant included. Measured ≤ 6.6e-11 s. The stuck clock runs on the wall past `kMaxRepeats` draws | none: renders at 64x36 whatever `--size` says (about 600 draws) |
| `--construct` (v0.2.1, no GL) | the process's first constructor, with `COLOURUNDER_LOG_DIR` naming a scratch folder; then the first log line with the variable changed to a path with a quote and a space | under **1 ms** (a fork and an exec is milliseconds; the parameter table is µs), no folder made; exactly one log file where the variable names at the first line, holding the build line and the message. Measured 31 µs | none; must be the process's first `Colourunder` |
| pipe repeat (v0.2.1, verify.sh) | 30 frames of a synthetic byte pattern through `--pipe` (Wear 1, Tracking 0.5, Generation 2), drawn once and with `--repeat 3` | **byte for byte** | the harness declares the unit, so this proves no per-draw state; the vote's case is `--clock` |

Deliberately NOT relied on: hardware filtering (every read is `texelFetch`, the
reconstruction is written out), GLSL trigonometry (none left), exact cancellation between
two formulas, `pow( 1, x ) == 1`.

### The negative controls

`cutest --negative` runs eight; `--perturb BITS` runs any check verbosely against one.
Each perturbs the plugin's model (a `Perturb` bit it carries at zero), never the harness.

| perturbation | fails |
| --- | --- |
| chroma given luma's bandwidth (the spec's) | `--chroma`: no half-amplitude crossing below 1.5 MHz, both standards |
| the group delay left out | `--delay`: every chroma lag reads 0 |
| the switch counted 6.5 lines from the end of the active picture, not from V sync | `--switch`: rows above the stated line torn, the first disturbed row 2.5 lines early |
| PAL's line average skipped (the spec's) | `--pal`: each PAL line ±20° of hue, saturation 1 |
| DOC repeating the adjacent frame line (the other field) | `--doc`: the dropout is not line l − 2's |
| chroma band-limited in generation 1 only | `--generation`: the ratio is 1, not the Gaussian; the half stays at 0.5 MHz |
| the bar ignoring the tracking error | `--tracking`: every profile wrong once e ≠ 0 |
| a resize restarting the clock | `--resize`: frames after the resize differ |

All eight fail at 320x180, 960x540, 1280x720 and on the software renderer.

### The mutation

One character of the shipped GLSL, in the tape shader: the PAL V switch
`( ( l >> 1 ) & 1 )` → `( ( l >> 2 ) & 1 )` (the V axis inverted every other PAIR of
field lines). Built in a scratch build directory and run through the checks at 320x180:
`--pal` failed 2 of 4 (PAL hue 0.349 rad = the full 20° on some lines, saturation off
cos 20° by 0.060); NTSC's two passed, as they should (NTSC has no V switch). The other
seven checks (48 checks) passed, which is also right: every one of them runs with no phase
error, where the V switch's sign has nothing to turn. Reverted with
`git -C ~/dev/colourunder checkout -- source/Shaders.cpp` on a committed tree (clean
before and after), rebuilt, `--pal` 4 of 4.

---

## The browser demo

`demo/` is the page at **colourunder-demo.stoatworks-labs.com** (2026-09-25), on the fleet's
kit (`stoatworks-backend/resolume-demo`, vendored by its `sync.sh colourunder`; never edit
`demo/vendor/`).

**What is the plugin's.** The version line, `kCommon` and the eight GLSL bodies of
`Shaders.cpp` are spliced into `demo/plugin.js` by `demo/tools/sync_shaders.py`, tabs and
comments included; `assemble` and the list of stages that take `kCommon` are Shaders.cpp's.
`demo/tools/check_shaders.py --dump DIR` compares every assembled stage with `cutest
--dump-shaders DIR` byte for byte and checks the kCommon list against Shaders.cpp's stage
functions; `tools/verify.sh` runs it. The kit's `port()` changes only the version line and
the precision qualifiers. The buffers are the plugin's: columns, intake, noise and three
work buffers RGBA32F, LineData an N × 6 RGBA32F texture, every read `texelFetch`; the page
refuses to start without `EXT_color_buffer_float`.

**What is a hand port: `demo/model.js`.** Model.cpp (the standards, `MakeRaster`, the band
edges, `Gaussian`, `NoiseShape`, `UnitPower`, `DisplayGain`, `BoxGain`, the PCG `Hash` and
`mix`/`low`, `Drift`, `RfAt`, `BarWeight`, `NoiseGain`, `SwitchLine`/`SwitchOffsetUs`,
`Dropouts`, `PhaseError`, `BarJitter`), Controls.cpp, Clock.cpp with the unit declared
(and, from v0.2.1, its repeat guard: a host time moved by under 0.5 ms moves nothing, for up
to 8 draws in a row), and the CPU half of `ProcessOpenGL` as `Instance.planFrame()`: the
settings, the clock, the nine kernels, LineData, the dropouts in samples, `frameSeed`, and every pass with its target,
its textures and every uniform. `DECLARATIONS` holds the constructor's parameters; the
page's panel is built from it. plugin.js's GL half executes the plan and only a reader
checks which WebGL object each name is.

**`demo/tools/check_port.sh` checks the port against the C++, not a reader.** It cuts the
`ParamID` enum out of Colourunder.h and the anonymous namespace, the whole constructor and
the whole of `ProcessOpenGL` out of Colourunder.cpp at run time, pastes them unedited into
`demo/tools/refport.cpp`'s scaffolding (GL entry points, `ffglex` classes and `PassBuffer`
that RECORD every uniform by name, every texture per unit, every framebuffer drawn into and
the LineData upload), compiles that with the plugin's own Model.cpp, Controls.cpp,
Clock.cpp and (since the OpenFX port moved ProcessOpenGL's CPU half into `frame::Make`)
Frame.cpp, and compares its record with `planFrame()`'s: 13 scenarios (defaults at 320x180
and 960x540; NTSC SP with everything up at 1280x720; EP, 5 generations at 1920x1080; all
off; 1025x577, 3840x2160, 64x36, 7x3; a backward clock, a 1.95 s gap and a stall; from
v0.2.1, an instant drawn again, a step under 0.5 ms and a stopped host clock; fractional
options; 500 frames at 25 fps), 616 frames, 58 755 recorded lines, 8 655 981 floats, the
declarations and the groups (v0.2.1; refport.cpp stubs `HostGLState` and the preset
installer, which the recorder doesn't model). **All identical** with `-ffp-contract=off`,
and identical at `-O3 -arch x86_64` (run under Rosetta: the other slice's arithmetic; not
repeated for v0.2.1). At `-O3` on arm64, clang's default contraction fuses a × b + c: 194 of
1 232 clock and tracking-error doubles then differ from the port in their last bit and no
float the GPU is handed does — so the
plugin's own two slices differ from each other the same way. Mutations of the port caught
(scratch copies): the AFC's 12 lines to 12.5, the drift's 0.8 to 0.81, the dropouts'
start and length hashes swapped, the phase error ignoring the field, Wear's default 0.31,
the burst's length floored not rounded, `frameSeed`'s 977 to 976, the first generation's
chroma not designed with the chain (k = 2 only), a clock jump of 1/50 s, Wear in the Deck
group, a one-ulp change in `NoiseShape`, the tape's first two textures swapped. Not caught,
and said: rounding half up instead of away from zero (no negative half arises in these
scenarios). A one-character mutation of the tape shader in the page (`l >> 1` to `l >> 2`)
fails check_shaders.py three ways. Not covered: a video frame above 2^32 (the clock starts
at 0 and moves at most 0.5 s a frame), so the high halves of `low()` and `frameSeed()` are
only ever 0.

**One uniform is dead in the plugin too.** The noise shader declares `LineCount` and never
reads it, so every GLSL compiler drops it; `glUniform1i` on its location (-1) is a no-op
in the plugin as on the page. The page's "unmatched uniforms" line leaves that one out.

**What differs, each said on the page:** the clock is the kit's in declared seconds (no
unit vote; a paused page re-renders the same video frame, so the noise holds; Restart is
a backward clock, which steps on 1/60 s; the kit caps a frame at 0.1 s, so the 0.5 s jump
never happens); Generation is a dropdown (the kit has no integer control); the input is a
generated clip at 640x360–1920x1080 or the visitor's own file; the test hooks are off and
the About block is absent; the tape shader needs about 410 fragment uniform vectors (four
96-float kernels and 24 dropouts) where WebGL2 promises 224 — ANGLE on Metal offers 1024,
SwiftShader 4096; a browser with fewer gets the compile error and a sentence saying why.

**Measured once (2026-09-25).** The page driven frame by frame at n / 60 from a fresh
instance (`window.__colourunderDemo.hooks`: `fresh()`, and `afterRender` to read the canvas
and the input inside the frame) against `cutest --pipe --fps 60` on the same input frames
read back from the page, with the same values `--set`: the defaults on Colour bars and on
the Synthetic scene; NTSC, SP, Tracking 0.6, Head Switch 1, Wear 1, Generation 3, DOC off,
Chroma Delay 0, Chroma Noise 1, Mix 0.5 on the scene; EP, Tracking 0.25, Generation 5,
Wear 0.8, Chroma Delay 1 on the Geometry card. At 320x180 over 60 frames through ANGLE on
Metal (Apple M4 Max): 2, 15, 1 965 and 7 channel values of 13.8 million differ, each by 1.
At 1280x720 (k = 2) over 12 frames: 5, 68, 6 531 and 52 of 44.2 million, each by 1. Through
SwiftShader at 320x180 over 10 frames: 8, 2, 36 285 and 5 of 2.3 million, each by 1. It can
fail: the page at the defaults against the pipe at Chroma Delay 0.46 (not 0.45) makes 1.6
million values differ, up to 4/255, and against Tracking 0.031 (not 0.03), 185 000, up to
114/255 (the bar's jitter). Paused, the same frame twice is identical; Generation 1 → 3
moves the picture a mean 14.0 levels, Tracking 0.03 → 0.3 by 4.1, PAL → NTSC by 7.8.
Driving trap: headless Chrome needs ANGLE on Metal (`--use-gl=angle --use-angle=metal
--enable-gpu --ignore-gpu-blocklist`); cdpshot.py's default has no WebGL2.

Deploy: `cf-run npx wrangler deploy` from the repo root, or push to main
(`.github/workflows/deploy.yml`). The host is a Worker **route** over a proxied `AAAA 100::`
record made through the API on 2026-09-25, not a custom domain: the zone is at Cloudflare's
limit of 100. Delete that record and the page goes dark while deploys stay green. Verify by
content: `curl -s 'https://colourunder-demo.stoatworks-labs.com/?cb=1' | grep -o '<title>[^<]*'`.

## Decisions taken without asking

- **Defaults**, chosen on Resolume's demo clips through `--pipe` (Beat 001, Trinity_09,
  IntoTheGlow_02, FogAndDust_3, BattleWeapon_Tank_09, OrganicMotions_06 at 1280x720):
  PAL, **LP** (the characteristic home-recording look), Tracking 0.03 (the bar mostly in
  the vertical interval, occasionally flicking the bottom lines), Head Switch 0.45
  (0.9 µs), Wear 0.3, Generation 1, DOC on, Chroma Delay 0.45 µs (a 2nd-order Butterworth's
  group delay at 0.5 MHz, √2 / 2π f), Chroma Noise 0.4, Mix 1. None floods, none blanks;
  dark clips keep their blacks with the noise on top.
- **Output alpha** `mix( src.a, 1, Mix )`: at Mix 1 opaque, a tape has no alpha. The
  intake does NOT multiply by alpha (see the trap).
- **Band edges are half-amplitude (−6 dB) points**, for luma and chroma alike, and a
  Gaussian response (zero phase) plus a pure delay for chroma. A real deck's filters are
  not Gaussian and not linear-phase; the Gaussian is what makes the band edge and the
  delay separately measurable.
- **The chroma path is baseband U/V**, not an actual heterodyne at 627 kHz: for the linear
  parts the two are the same, and the carrier appears only through the bandwidth.
  `--model` holds the carriers and that the band fits under them.
- **Y'UV is BT.601 with PAL's U/V scalings for both standards** (no YIQ for NTSC).
- **The 1H comb on NTSC too**, as the crosstalk canceller; it halves chroma's vertical
  resolution on both.
- **The raster.** Host rows → the standard's 576 / 480 lines by area average; lines →
  host rows by nearest line (a TV draws a line as a stripe). Two fields interleaved: frame
  line l is field l & 1, line l >> 1. Each field is treated as N/2 whole lines, so PAL's
  and NTSC's real half lines are not modelled; the head switch sits (6.5 − pre-equalising)
  line periods before the end of each field's active picture in BOTH fields (a real deck's
  two fields put it at a line start in one field and mid-line in the other).
- **The head-switch step has the same sign at both switches** (track-length/tension skew
  dominating head placement), accumulates with Generation, and recovers over 12 lines of
  TV AFC; 2 µs at Head Switch 1.
- **Noise refreshes per video frame** (25 or 29.97 a second), not per host frame; the
  tracking error is continuous in time.
- **Tracking error** e(t) = Tracking × (1 + 0.8 v(t)), v a seeded Catmull-Rom wander through
  knots 1.7 s apart; one stream per generation.
- **Dropouts**: up to 24 a generation a frame, expected 12 × Wear² a frame, 1–21 µs long;
  DOC off is a white streak (Y' 0.92 ± noise, no chroma). DOC replaces Y and C together.
- **Line raster cap** 1024 samples (k = ceil(W / 1024)).
- **About block**: `source/StoatworksAbout.h`, with the user guide at
  stoatworks-labs.com/software/colourunder/guide/ (it was a provisional hand copy with
  no guide).

---

## What is actually verified, and what is assumed

### Verified by measurement, on this Mac (Apple Silicon, macOS 26.4), 2026-09-25

- `tools/verify.sh` passes (see its summary in the final report / Status).
- Every figure in "Would this hold" above, at three rasters and the software renderer.
- The sweep: all 10 controls change the picture.
- `lipo`: arm64 + x86_64. oxbow probe: `SW Colourunder`, `CU01`, effect; selftest passes.
- `--pipe`: 2.5 frames in, 2 out; unknown cue exit 2; `| head -c 1` exit 1 (SIGPIPE
  ignored); a failed render exit 1; option, boolean and integer cues step, a slider ramps.
- Render cost (`cutest --bench`, defaults / Generation 5 + Tracking 1 + Wear 1):
  1280x720 0.48 / 1.80 ms, 1920x1080 0.93 / 3.65 ms, 3840x2160 1.42 / 4.10 ms; 39–76 MB.
- On footage, by eye only: the six demo clips above.

### Added for v0.2.1 (2026-11-29, same machine)

`tools/verify.sh` ended "all checks passed" against a fresh universal build, its oxbow step
and its "Arena presets" step included.

- **GL state.** `--glstate` 10 of 10 at 320x180, 960x540, 1280x720 and on the software
  renderer (v0.2.0's code: 6 of 10 failed, 8 items wrong a frame, 172 800 of 230 400 values
  off, every frame FF_FAIL with an unpack buffer bound).
- **Clock.** `--clock` 16 of 16, every instant within 1e-9 s of the host's frame, every
  repeat by 0, a stuck host clock running on the wall (v0.2.0's clock: 8 of 16 failed, 4 of
  40 instants moved between draws, the settling frame 2 ms off at 60 fps and 0.3 s off with
  a clock 300 ms ahead).
- **Construct.** The first constructor 31 µs (v0.2.0: 6.9 ms), no log folder; the first line
  makes it where `COLOURUNDER_LOG_DIR` names, through a path with a quote and a space.
- **Repeats through the pipe.** 30 frames drawn three times = drawn once, byte for byte.
- **The demo port.** check_port: 13 scenarios, 616 frames, 58 755 lines, 8 655 981 floats,
  all identical; 194 of 1 232 doubles differ in the last bit at -O3 with FMA, as before.
- **Arena presets.** verify.sh's "Arena presets" step: the compiled-in XML is what
  `presets/arena.json` says.
- **Review facts.** Output is valid premultiplied at every Mix; the FFGL path has no CPU
  passes and no read-back; the OFX CPU render takes 4.6 ms at 1920x1080, 0.38 ms of it
  allocation. The OpenFX build is unchanged in behaviour and `--cpu` still passes.
- **Bench** (defaults): 0.499 / 0.955 / 1.443 ms at 1280x720 / 1920x1080 / 3840x2160, the
  state held 39 / 59 / 76 MB as before.
- **In Arena 7.29 on macOS**, through its REST API: the plugin loaded, all six presets are
  listed and each recalls exactly (`arena_presets.py check`), and each was drawn there as a
  still on a test picture (`arena_presets.py shots`). None was checked moving.

### Assumed, or not done

- ☠️ **In Resolume on macOS, only driven through REST.** v0.2.1 loaded in Arena 7.29 and
  its presets were checked there (above); the repeat guard, the clock switch, `HostGLState`
  and the quick constructor are proven by the harness against what Arena does, not watched
  in Arena. Everything else was measured offline against the real plugin class in a
  headless CGL context, and loaded by oxbow, which is a real FFGL host and is not
  Resolume. On Windows v0.1.0 passed the fleet Arena gate 9/9 (see Release, below); v0.2.1
  on Windows: Arena 7.27.1 on win-lab (Mesa llvmpipe) loaded it with every control as declared and listed and recalled all 6 presets exactly; the gate passed 9 checks and failed none.
- **CI runs none of v0.2.1's checks.** `ci.yml` runs `--names --model` and the ten older
  rendered checks at 320x180; `--glstate`, `--clock`, `--construct`, the pipe repeat and the
  Arena presets step run only in `tools/verify.sh`.
- The format figures marked unconfirmed above; every noise level and the tracking geometry
  are chosen.
- No pre-/de-emphasis nonlinearity (the white-clip streaking after sharp edges), no
  composite Y/C separation between generations (a dub over composite would add
  cross-colour), no azimuth crosstalk, no audio.
- ☠️ **The OpenFX build has never been loaded into Vegas, Nuke or Natron**, and into Resolve
  only as a Fusion tool on macOS (see "In Resolve", below). Otherwise it is loaded and
  rendered by ofxprobe (Filter context only, 8-bit and float RGBA, premultiplied, render
  scale 1, no tiles); the General context, 16-bit pixels, straight alpha and proxy renders
  are untried. The Windows build has never rendered a frame in any host, and the Linux
  build is only dlopened on Rocky 8 in CI.

---

## The OpenFX build (2026-10-03)

Ported on the fleet's pattern (macroblock's CMake and release jobs, afterglow's mirrored
per-pixel stage, flenser's "a pure function of time" rule).

**What is shared, and how.** ProcessOpenGL's whole CPU half -- the settings, the clock's
seconds into a video frame, the nine kernels, LineData, every generation's seed and
dropouts, every scalar uniform -- moved verbatim into `frame::Make` (`Frame.cpp`), and
ProcessOpenGL now turns its Plan into uniforms. `demo/tools/check_port.sh` proved the move
changed nothing: the same 594 frames, 57 412 recorded lines and 8 347 937 floats, all
identical to the browser demo's port, and the same 181 last-bit doubles at -O3 with FMA. The
OpenFX plugin calls `frame::Make` with its own parameters and the clip's seconds and hands
the Plan to `cpu::Render`.

**What is mirrored.** The seven fragment shaders' bodies, in `CpuPasses.cpp`, in the
shaders' own float arithmetic and order: the same taps summed n ascending, `mix` as the
spec writes it, the same clamps, the same integer row-to-line maps, the noise's PCG hash
bit for bit. Laid out per line, not per pixel, because every mechanism is: intakev + intakeh
fused per line (the columns buffer is never stored), noise + tape fused per line (the tape
is the noise's only reader and reads only its own line), comb + doc fused per line (the
compensator reads the comb at most 8 lines back, the comb of two tape lines), then the
display per host row. Each pass is a parallel-for over lines, two buffers ping-pong.
Each block in both files carries `//= mirrored` naming the other.

**The clock.** `seconds = time / the source clip's frame rate` (the effect's rate if the
clip has none, then 25). Every moving thing was already a pure function of the seconds
(the drift) or of the video frame floor( seconds x 25 or 29.97 ) (the noise, dropouts,
phase error, jitter), so nothing needed reformulating and nothing is FFGL-only: OpenFX
time replaces the FFGL Clock's elapsed playback time, which is the one difference, and the
plugin description says so. No temporal clip access (a tape has no memory), no tiles (the
line raster is the whole frame), render thread safety FullySafe, no state in the instance.

**Measured.** `cutest --cpu` (in verify, at three rasters and the software renderer, and in
CI): worst float 6.6e-7, never more than 1 level; threaded = serial bitwise; the Chroma
Delay control fails it. Two one-character mutations of the mirror, built in a scratch copy:
PAL's V switch `l >> 1` → `l >> 2` failed the three PAL cases by up to 72 levels and passed
the NTSC one (no V switch, as it should); one Catmull-Rom weight `t2` → `t` failed all four by
up to 45. Through a real OFX host -- the scratch build of ofxprobe with `--seq`, `--time`,
`--frame-rate`, `--depth` and `--batch` (2026-10-03) -- against `cutest --pipe` on the same
moving hard-edged card, frames fed to the FFGL in order from 0 and to the OFX out of order
(61, 0, 24, 7, 1, 2, 40) in one instance: 640x360 at 25 fps, 1280x720 at 60 fps and 640x360 at
29.97 fps in float, four settings each, every frame within 1/255, at most 0.026 % of values
(Mix 0.5) and 0.0014 % otherwise; the Chroma Delay control 15 %. Through the stock ofxprobe
on its own ramp at t = 0: the same, except that at Mix 0.5 1.1 % of values differ by 1, 7 919
of 7 925 of them exact half-level ties (the tape clamped to 0 or 1 makes `k / 255 × 0.5 + 0.5`
land on x.5) that `lround` rounds up and the GPU's unorm conversion rounds down.
Determinism: frame 40 alone = after 0..39 = after 60..41, byte for byte, at the defaults and
at Generation 5; frames needed `[t, t]`; `--strict-frames` identical; Mix 0 `isIdentity`.
CPU cost on the M4 Max: `cpu::Render` at 1920x1080 4.1 ms (defaults) / 12.0 ms (Generation
5, Tracking 1, Wear 1) on 8 threads, 28 / 83 ms on one, 3840x2160 9.5 / 17.6 ms; inside the
host (its 8-thread pool, 8-bit marshalling) 6.1 / 14.4 ms at 1080p, 16 / 24 ms at 4K.

**In Resolve (render 2026-10-03, compared 2026-10-04).** Loaded into DaVinci Resolve Studio
21.1 on macOS (through `OFX_PLUGIN_PATH`) and rendered as a Fusion tool (MediaIn →
Colourunder → MediaOut, a render job to PNG, 1920x1080, Filter context, float RGBA
premultiplied): six frames of a colour-bar sequence. The settings were not recorded; a
search with the extended ofxprobe recovered them, because frame 0 is byte-identical to the
host's at Generation 3, Chroma Noise 0.8, Wear 0.6, and its neighbours are not (Wear 0.55
or 0.65: worst 85 and 66 levels; Chroma Noise 0.75 or 0.85: 16; Generation 2 or 4: 255).
At those settings and 24 fps, frames 0-5 are within 1/255 of the host's (at most 4 of
2 073 600 pixels differ). At 25 fps the same frames are worst 2/255, and the differences,
in the tracking bar's lines, grow with the frame: the drift is a function of the seconds.
That is because Fusion did give the effect a frame rate: the Support library's debug log
shows the Source clip's `kOfxImageEffectPropFrameRate` get failing (`kOfxStatErrUnknown`,
caught) and the effect's returning 24. So in Resolve the 25 fps fallback was not reached;
it is still unexercised by any real host. The video frame is floor( seconds x 25 ), so
frames 0-23 land on the same noise at 24 and 25 fps and only the drift tells them apart.

**Traps.** `Standard` and `Speed` are choice params and do not animate (the fleet's
macroblock setting). ofxprobe's `--dir` adds a scan path and `/Library/OFX/Plugins` is
scanned too, first identifier wins (verify asserts the bundle it found is this build's).
`printf | grep -q` under `pipefail` fails on a match; verify uses here-strings.

### Declare the output frame-varying, or Fusion repeats a generator's first frame

`getClipPreferences` calls `setOutputFrameVarying( true )`. The deck's noise and
faults run off the frame's time. Without that declaration a host may treat the
output as fixed while the inputs and parameters hold still. Measured 2026-10-04 in
Resolve Studio 21.1's Fusion page: every fleet generator rendered frames 20-22
byte-identical, none having declared it, and with the declaration they animate.

A tool fed by a MediaIn is re-rendered every frame either way, so in Fusion this
changes nothing visible; the declaration is still the correct one, and other hosts
(Nuke, Natron) cache by it.

The flag changes no pixels: `ofxprobe` renders byte-identical with and without it,
on a moving sequence, on a still and under `--quirks fusion`.

## Arena-native presets (v0.2.1)

Six presets in Resolume's own preset menu, written by the fleet kit
(`~/Projects/infrastructure/stoatworks-backend/resolume-presets/`). Each sets all nine
deck controls (Standard, Speed, Tracking, Head Switch, Wear, Generation, DOC, Chroma Delay,
Chroma Noise). Ledger keyed `CU01`.

| preset | what it is |
| --- | --- |
| Fresh SP | PAL SP, generation 1, light wear (0.1), Tracking 0, Head Switch 0.25, Chroma Noise 0.2 |
| Rental Tape | PAL LP, generation 2, worn (0.6), Chroma Delay 0.6, Chroma Noise 0.6 |
| EP Bootleg 3rd Gen | NTSC EP, generation 3, Chroma Noise 0.8, Chroma Delay 0.8, Head Switch 0.7 |
| Bad Tracking | PAL LP, Tracking 0.7 |
| NTSC Hue Wander | NTSC SP, Chroma Noise 1.0: the phase error shows as hue |
| Chewed Tape No DOC | PAL LP, Wear 1.0, DOC off: the dropouts are white streaks |

- **There is no Preset control, so every preset is Arena-only and `presets/arena.json` is
  written by hand.** Edit it, then run
  `python3 ~/Projects/infrastructure/stoatworks-backend/resolume-presets/arena_presets.py build <repo>`,
  which writes `presets/arena/**.xml`. `cmake/ArenaPresets.cmake`
  (`arena_presets_embed(colourunder_core … CU01)`) compiles that in, so commit both: the build
  needs nothing but CMake. verify.sh's "Arena presets" step runs the kit's `build . --check`
  and fails if the XML is stale; it is skipped loudly when the kit is missing
  (`ARENA_PRESETS_KIT` overrides the path).
- **Values are what Arena shows.** Choices by option NAME ("PAL", "LP"), looked up in
  `presets/arena-schema.json`'s stored values, never by position. Generation is declared
  1..5 (`FF_TYPE_INTEGER` with a real range) and written as that integer; Head Switch
  0..1 is 0-2 µs and Chroma Delay 0..1 is 0-1 µs, so the JSON holds the slider values,
  not microseconds.
- **Settings that do nothing on their own.** DOC does nothing unless Wear is above 0 (no
  dropouts), and the hue wander needs NTSC with Chroma Noise up (PAL's comb turns it into
  desaturation). A preset that leans on either sets both.
- **`keep` (no preset touches them):** Mix and Arena's Opacity. The About block is text and
  buttons: never carried.
- **Against a running Arena:** `arena_presets.py harvest <repo>` re-reads the control list
  into `presets/arena-schema.json` (redo it when a control changes); `check` and `shots`
  need Arena restarted on the new build, because it reads the preset folder once, at
  startup.
- **The install:** the constructor calls `installBundled` once per process, only inside
  Arena or Avenue. It replaces only a preset it wrote and the user hasn't edited, and never
  deletes one, so a renamed or dropped preset stays on users' disks: keep the names stable.
  `STOATWORKS_ARENA_PRESETS=off` stops it. `source/ArenaPresets.{h,cpp}` and
  `cmake/ArenaPresets.cmake` are vendored by the kit's `sync.sh`: fix the master, never here.
- Names are file names: Arena drops commas from a listed name, and the kit's `build`
  refuses one.
- In Arena 7.29 on macOS all six were listed, recalled exactly and drawn as stills on a test
  picture, never watched moving.

## Release (v0.1.0, 2026-09-25)

Public at `github.com/stoatworks-labs/colourunder`; registered in the website's
projects.json, sync-about and the attributions tables, so `StoatworksAbout.h` and
`ATTRIBUTIONS.md` are generated now (the About block gained the User guide button: one more
parameter, verify re-run green). Video YouTube `nwt7SoegUVM`, rendered by
`stoatworks-backend/video/projects/colourunder/render.py` through `cutest --pipe`.

- **Arena gate (win-lab, Arena 7.27.1, llvmpipe), 9/9**: 16 controls match; Opacity, Mix,
  Generation, Chroma Delay live; the other seven inconclusive. The tape noise and dropouts
  refresh every video frame, so the picture never stands still and the floor (5.3 levels
  single, 2.2 averaged) covers them: copperlist's and fax's class, not dead controls.
  Expectation: `plugin-bench/arena/expect/colourunder.json` (Generation probes 1 and 3).
- **Windows compiled first time** on CI (vcpkg.json present, `kPi`, `<cmath>`, no
  `__builtin_*`; the harness's `__attribute__` is Apple-only and never reaches MSVC).
- **Filming facts** (now in the guide and README): the bar is still in the bottom tenth at
  Tracking 0.3 and reaches the upper half only near 1; the head-switch tear is ~7 px of 1080
  and needs a 4x crop to be seen; a hue error needs flat colour (the video uses ffmpeg's
  generated SMPTE bars for the PAL/NTSC beat); Galactucity_21's orange dancers on black show
  the ~40-line chroma and its delay best (grey luma edges on the left, colour bleeding right).

## Open questions

- **Chroma bandwidth: 0.5 or 0.3 MHz?** The patent and the spec say 500 kHz; Wikipedia
  says 300 kHz baseband. 0.3 MHz would be 23 lines, not 40. It is one constant
  (`kChromaHalfHz`) and the checks follow it.
- **"Its width grows with the error."** In this geometry the bar's core is a fixed ~19
  lines once fully on screen; what grows with the error is how much of it has left the
  vertical interval (0 → 19 lines as e goes 0 → 0.15 pitch) and the noise flank. A bar
  whose own width grows would need the slope to grow with the error too — a speed
  mismatch rather than a phase error — which makes it narrower, not wider.
- **Should Tracking's drift be tempo-synced** or exposed as a rate? It is fixed at 1.7 s
  knots.
- **EP's luma bandwidth** (2.4 MHz) has no source.
- **Both fields' switch at the same place**, and the same-sign step: a real deck puts one
  field's switch mid-line and the step's sign is a property of the deck pair.
