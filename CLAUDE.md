# colourunder

VHS's helical-scan colour-under recording — chroma heterodyned down under the FM luma
(about 40 lines of it, late, with blotchy noise and a playback phase error that PAL
turns into desaturation and NTSC shows as hue), the head switch 6.5 lines before V sync,
a tracking bar that walks as the error drifts, dropouts and the compensator, SP/LP/EP and
copies of copies — as an FFGL **effect** (`SW Colourunder`, `CU01`) for Resolume
Arena/Avenue. C++/GLSL, CMake MODULE → universal `.bundle` (macOS) + Windows `.dll`. MIT.
Also an **OpenFX** plugin (`Colourunder`, `com.stoatworks.colourunder`, CPU render) for
Resolve/Vegas/Nuke/Natron: `Colourunder.ofx.bundle`, macOS universal + Win64 + Linux.

Read `AGENTS.md` before changing the chain, a band edge, the geometry or a check's
tolerance.

## Commands (CMake)
- Configure: `cmake -B build -DCMAKE_BUILD_TYPE=Release`
- Fast dev build: add `-DCMAKE_OSX_ARCHITECTURES=arm64`
- Universal (what ships): `cmake -B build-universal -DCMAKE_BUILD_TYPE=Release`
- Build: `cmake --build build --parallel`
- Install into Arena: `cmake --install build` — **not run from a session**, it writes
  into `~/Documents/Resolume Arena/Extra Effects`
- The OpenFX plugin is built alongside: `build/Colourunder.ofx.bundle` (nothing installs
  it; `/Library/OFX/Plugins` is root-owned). `-DBUILD_OFX=OFF` drops it;
  `-DCOLOURUNDER_BUILD_FFGL=OFF` builds it alone with nothing but a compiler (the Linux job)
- Render it in a real OFX host: `~/Projects/resolume/resolume-ofx-bridge/build/ofxprobe --dir build
  --render com.stoatworks.colourunder --size 1280x720 --set generation=3 --out /tmp/o.bmp`
  (`--dir` ADDS a path; `/Library/OFX/Plugins` is scanned too and the first identifier wins)
- Render a frame offline: `./build/cutest --out /tmp/f.png --size 1920x1080`
  (90 frames of the moving card at a synthetic 60 fps, then the last one;
  `--average` writes the mean of every frame instead)
- `--repeat N` (with `--out` or `--pipe`) draws every frame N times at the same host
  time, as Resolume does for its output, preview and thumbnails
- Set anything by name: `--set "Speed=2" --set "Tracking=0.6" --set "Generation=3"`
  (0..1 for sliders, the element index for options, 0/1 for DOC, 1..5 for Generation)
- List parameters, kinds, defaults and ranges: `./build/cutest --list`
- Other sources: `--source flat --level 0.5`, `--source white`, `--source black`
- The exact GLSL the plugin compiles: `./build/cutest --dump-shaders DIR`
- Footage through the real shaders — **`--pipe`**, raw RGBA frames in, raw RGBA frames
  out, with `--size WxH`, `--fps N` (frame n is clocked at n / fps) and an optional
  `--script` of `frame Parameter Name value` cues. A slider ramps linearly between
  cues; an option, a boolean and an integer STEP (they hold the last cue at or before
  the frame); an event fires on its cue frame only. A cue naming no parameter is refused
  with exit 2, a partial frame at the end of stdin ends the stream cleanly, a failed
  render or a closed stdout exits 1 (SIGPIPE is ignored, so never 141):
  `ffmpeg -i clip.mov -vf fps=60 -f rawvideo -pix_fmt rgba - | ./build/cutest --pipe --size 1280x720 [--script cues.txt] | ffmpeg -f rawvideo -pix_fmt rgba -s 1280x720 -r 60 -i - out.mov`

## Verify
- Everything: `tools/verify.sh` (fresh universal build + glslc + the reserved-word grep
  + the demo's shaders and port + every check, `--glstate` included, at 320x180, 960x540
  AND 1280x720 AND on the software renderer + the "host" step (`--construct`, `--clock`)
  + --pipe, with 30 frames drawn three times = drawn once + the sweep + the bundle +
  oxbow + the OpenFX bundle through ofxprobe + the Arena presets; ~15 min on this Mac,
  most of it the software renderer; it ends "all checks passed")
- The colour-under band and the luma band by speed: `./build/cutest --chroma`
- The chroma's group delay, whole-pixel and fractional: `./build/cutest --delay`
- The head switch on its lines, both standards: `./build/cutest --switch`
- PAL desaturates, NTSC turns hue: `./build/cutest --pal`
- DOC repeats the line 1H before, exactly: `./build/cutest --doc`
- Two generations compose the chroma filter: `./build/cutest --generation`
- The tracking bar's geometry, widening, walk and frame-rate independence: `./build/cutest --tracking`
- The state survives a resize: `./build/cutest --resize`
- The OpenFX build's CPU passes against the GPU's, per pixel: `./build/cutest --cpu`
- The host's GL state, both ways: `./build/cutest --glstate` (a dirtied host, unpack
  buffer bound and not, through InitGL, 8 frames and DeInitGL: every item handed back, no
  frame fails, the last frame the clean context's)
- Resolume's clock: `./build/cutest --clock` (ms from 499,000,000, the unit left to the
  vote, each instant drawn 2-3 times, the wall clock played by `SetWallForTest`: a
  repeat moves nothing, the unit settles, no step across the two clocks; a stuck host
  clock still runs). Renders at 64x36 whatever `--size` says
- A quick constructor, no GL: `./build/cutest --construct` (the process's FIRST
  constructor under 1 ms, no log folder; the first line opens the log where
  `COLOURUNDER_LOG_DIR` names then, quote and all). `main()` runs it before any other check
- The checks can fail: `./build/cutest --negative`; one perturbation verbosely:
  `./build/cutest --perturb BITS --pal` (bits in `Model.h`). The v0.2.1 checks have no
  `Perturb` bit; v0.2.0's code is what fails them
- The plugin's numbers against the stated ones, no GL: `./build/cutest --model`
- Every check takes `--size WxH`; CI runs `--names --model` and the ten older rendered
  checks at 320x180. **CI runs none of `--glstate`, `--clock`, `--construct`, the pipe
  repeat or the Arena presets step**: only verify.sh does
- CI's renderer, on this Mac: `CUTEST_RENDERER=software ./build/cutest --pal --size 320x180`
  (Apple's software renderer, not repeatable at the last bit; verify.sh runs every physics
  check on it, `--glstate` included)
- No name over 16 characters, none duplicated: `./build/cutest --names`
- No dead controls: `python3 tools/sweep.py` (`--size WxH`, `--jobs N`)
- Render cost and the state held: `./build/cutest --bench`
- What a host sees: `~/Projects/resolume/oxbow/build/oxbow probe build-universal/Colourunder.bundle`
- The Arena presets are current: verify.sh's "Arena presets" step runs the kit's
  `arena_presets.py build . --check` (kit path overridable with `ARENA_PRESETS_KIT`;
  skipped loudly without the backend checkout)

## Arena presets
- SW Colourunder (`presets/arena/Video Effects/SW Colourunder/`) has six, all Arena-only
  (there is no Preset control): Fresh SP, Rental Tape, EP Bootleg 3rd Gen, Bad Tracking,
  NTSC Hue Wander, Chewed Tape No DOC. Ledger `CU01`
  (`arena_presets_embed(colourunder_core … CU01)`).
- **`presets/arena.json` is hand-written.** Edit it, then
  `python3 ~/Projects/infrastructure/stoatworks-backend/resolume-presets/arena_presets.py build <repo>`
  for `presets/arena/**.xml`, compiled in by `cmake/ArenaPresets.cmake`. Commit both:
  the build only embeds the XML. Choices are by option NAME, looked up in
  `presets/arena-schema.json`. Values are the sliders' (Head Switch 0..1 = 0-2 µs, Chroma
  Delay 0..1 = 0-1 µs); Generation is the integer 1..5.
- DOC does nothing unless Wear > 0; the hue wander needs NTSC and Chroma Noise up.
- `keep`: Mix, Opacity. The About block is never carried.
- `presets/arena-schema.json` is `arena_presets.py harvest <repo>` against a running
  Arena; redo it when a control changes. `check` and `shots` need Arena restarted on
  the new build.
- `source/ArenaPresets.{h,cpp}` and `cmake/ArenaPresets.cmake` are vendored by the
  kit's `sync.sh`; edit the master. The constructor calls `installBundled`, which
  writes only inside Arena/Avenue, once per process, and never deletes: keep preset
  names stable once shipped.

## Notes
- **The deck, not the look.** `Model.{h,cpp}` holds the numbers and the CPU half in
  double: the two rasters, the band edges, the kernels, the tracking geometry and drift,
  the head switch, the dropouts, the phase error. `Shaders.cpp` convolves, adds noise,
  combs, compensates and displays. A wrong format number is a fix in `Model.cpp`.
- **One frame plan, two renderers.** `Frame.{h,cpp}` (`frame::Make`) is the per-frame
  CPU half both builds run: ProcessOpenGL turns the Plan into uniforms and LineData, the
  OpenFX plugin hands it to `CpuPasses.cpp`. The defaults live in `frame::Values`.
- **The per-pixel passes exist twice**: GLSL in `Shaders.cpp`, C++ in `CpuPasses.cpp`,
  line for line, each marked `//= mirrored`. **A shader change is a CpuPasses.cpp change**
  (and the reverse); `cutest --cpu` fails on a one-character slip. Keep the float
  arithmetic in the shader's order: the agreement is 7e-7, not "close".
- `colourunder_dsp` (Model, Controls, Clock, Frame, CpuPasses) is GL-free and links into
  every target; `colourunder_core` is the FFGL half. Name `colourunder_dsp` on every final
  target: OBJECT libraries' objects do not travel through another OBJECT library.
- **The OpenFX clock is the clip's time** (`time / frame rate`), not the FFGL Clock: OFX
  renders out of order, alone and concurrently. No state between renders, no temporal
  clip access, `setSupportsTiles( false )` (the line raster is the whole frame).
- **The line raster.** N lines (576 PAL, 480 NTSC) by Ws = ceil(W / k) samples, k =
  ceil(W / 1024) host pixels a sample. Every line mechanism (the 1H comb, DOC, the head
  switch, the bar) is exact on it; the display shows each host row's nearest line.
- **The band edges are the chain's.** At k > 1 the intake's box and the display's
  Catmull-Rom cost bandwidth, so the first generation's Gaussians are designed with them
  in (`SigmaUsWith`). Chroma is half at 0.5 MHz and luma at the Speed's figure at every
  raster the checks run.
- **Nothing trigonometric runs on the GPU.** The phase error's cos and sin arrive in
  `LineData` from double: GLSL leaves their precision to the driver.
- **Time is seconds since the first frame, in double** (clamp's Clock). The tracking
  error is a pure function of it; the noise and the dropouts of the video frame index
  floor(t x 25) or floor(t x 29.97). Nothing on the GPU survives a frame.
- **Repeat draws:** Resolume draws every instant 2+ times at one SetTime. First in
  `Clock::Update`, before the vote, a step under `kRepeatSeconds` (0.0005; scaled by 1
  until the unit is known) moves nothing, not the clock and not the vote's last time, for
  up to `kMaxRepeats` (8) in a row; more is a stopped clock. `demo/model.js` carries the
  same guard.
- **The frame the unit settles on steps on the wall clock**, then the clock anchors to
  host time; never a step across the two clocks (their difference is the host's origin,
  which is anything).
- **The wall clock's start is shared by the whole process** (a function-static
  `steady_clock` reading): a second instance's wall clock doesn't start at 0. Tests play
  it with `SetWallForTest`.
- **`HostGLState` (`GLState.h`)** wraps InitGL, ProcessOpenGL and DeInitGL: framebuffers,
  viewport, clear colour, colour mask, blend/depth/scissor/cull, program, VAO, array
  buffer, units 0-2 and the active unit, pack/unpack buffers and pixel store saved on
  entry and restored on every return; blend, depth, scissor and cull off, all channels
  written, no pixel buffer bound for the passes. **A host's bound pixel-unpack buffer
  made every frame fail.** The passes still need `hostViewport` set before the display
  pass: the guard only puts it back on the way out.
- **Never call `diag::init()` from a constructor** (Arena 7.29 instantiates the next
  plugin while it deinitialises the last; a slow constructor loses the SDK's prototype).
  The log opens on its first line, InitGL's, under the lock, with mkdir(2). Outside
  Resolume the constructor touches no disk; inside, the first instance runs the preset
  installer, whose logger (`presetLog`) calls `diag::init()` itself.
- **Output alpha is 1 at Mix 1** (`mix( src.a, 1, Mix )`): a tape has no alpha. The input
  is recorded as handed over, not multiplied by alpha: the demo clips are already black
  where they are transparent.
- **`Perturb` bits and the `...ForTest` hooks are test hooks**, inert in the plugin.
- **Parameter names must be unique** — `--set` and the sweep find them by name.
- `SetParamInfo` clamps a STANDARD default into 0..1 before `SetParamRange` can widen
  it; Generation is `FF_TYPE_INTEGER` with a real 1..5 range.
- Override `SetTextParameter` to return FF_SUCCESS for the About block, or no host can
  instantiate the plugin at all.
- `colourunder_core` is an OBJECT library, not STATIC — the plugin registers itself from
  a file-scope constructor nothing references by name.
- macOS build must be universal. Verify with `lipo`, never the build log.
- FFGL id is `CU01`. Display name `SW Colourunder`.
- Released v0.1.0 (2026-09-25): public repo, on the website, user guide, video
  `nwt7SoegUVM`. v0.2.0 adds the OpenFX build (`colourunder-ofx-<platform>.zip`).
  v0.2.1 next: the Arena presets, the GL-state guard, the repeat guard and clock switch,
  the quick constructor and `COLOURUNDER_LOG_DIR`; the OpenFX build unchanged in
  behaviour.
  `StoatworksAbout.h` and `ATTRIBUTIONS.md` are GENERATED
  (stoatworks-backend `sync-about.py` / `sync-attributions.py`): do not hand-edit them.

## Not done yet
- **In Resolume on macOS, only driven through REST**: v0.2.1 loaded in Arena 7.29, all
  six presets listed and recalled exactly (`arena_presets.py check`) and drawn as stills
  (`shots`), never checked moving. On Windows v0.1.0 passed the fleet Arena gate 9/9
  (llvmpipe). v0.2.1 on Windows: Arena 7.27.1 on win-lab (Mesa llvmpipe) loaded it with every control as declared and listed and recalled all 6 presets exactly; the gate passed 9 checks and failed none.
- The OpenFX build has never been loaded into Vegas, Nuke or Natron. Resolve: only as a
  Fusion tool on macOS (within 1/255 of ofxprobe at 24 fps; AGENTS.md, "In Resolve").
  Otherwise only ofxprobe (Filter context). Windows: never rendered in a host. Linux: CI's
  Rocky 8 dlopen only.
- No Preset control (the six presets are Arena-only).

## Browser demo

`demo/` is the page at **colourunder-demo.stoatworks-labs.com**, deployed from
`wrangler.toml` (a Worker route over a proxied `AAAA 100::` DNS record, not a custom
domain) with `cf-run npx wrangler deploy` or by any push to main
(`.github/workflows/deploy.yml`) — no build step; what is committed is what is served.
`demo/vendor/` is copied in by
`~/Projects/infrastructure/stoatworks-backend/resolume-demo/sync.sh colourunder` and is not a
place to edit.
- **A shader change in the plugin: `python3 demo/tools/sync_shaders.py`**, then
  `python3 demo/tools/check_shaders.py --dump DIR` after `cutest --dump-shaders DIR`
  (verify.sh does both). Never hand-edit the generated block.
- **A change to Model.cpp, Controls.cpp, Clock.cpp, Frame.cpp, the constructor or
  ProcessOpenGL means the same change by hand in `demo/model.js`**, then `demo/tools/check_port.sh`
  (verify.sh runs it): it compiles the plugin's own code under a recorder and compares
  every declaration, LineData float and uniform with the port. A renamed marker it cuts
  on (`enum ParamID`, the anonymous namespace, `Colourunder::Colourunder()`,
  `ProcessOpenGL`, `DeInitGL`) breaks it loudly. `demo/tools/refport.cpp` stubs what the
  recorder doesn't model (from v0.2.1 `HostGLState`, `installBundled` and `presetLog`):
  anything new the constructor or ProcessOpenGL reaches needs a stub there too. The
  clock scenarios include an instant drawn again, a step under 0.5 ms and a stopped host
  clock (13 scenarios, 616 frames).
- Verify a deploy **by content**:
  `curl -s 'https://colourunder-demo.stoatworks-labs.com/?cb=1' | grep -o '<title>[^<]*'`.

## Diagnostics

`source/Diag.{h,cpp}` — log file only, no crash handler (this runs inside Resolume).
The folder (mkdir(2), a component at a time, never a shell) and the file are made on the
first line logged, under the lock, never by the constructor itself (inside Resolume the
preset installer's line, logged during the first construction, can be that first line).
`COLOURUNDER_LOG_DIR`
overrides the folder and is read at that first line (before v0.2.1 it was
`FILAMENT_LOG_DIR`, a slip from the plugin this was made from).

    ~/Library/Logs/colourunder/colourunder.YYYY-MM-DD.log        (macOS)
    %LOCALAPPDATA%\colourunder\logs\colourunder.YYYY-MM-DD.log   (Windows)
