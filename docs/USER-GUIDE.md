# Colourunder user guide

Colourunder is VHS's helical-scan colour-under recording for [Resolume](https://resolume.com)
Arena and Avenue, as an FFGL effect, and for DaVinci Resolve, Vegas, Nuke and Natron as an
OpenFX plugin (see [OpenFX: Resolve, Vegas, Nuke, Natron](#openfx-resolve-vegas-nuke-natron)):
it records your clip the way a VHS deck does, then plays it back.

There's no "VHS look" painted over the top. The colour is heterodyned down under the luma's FM
carrier and back up again, two heads on a spinning drum lay the picture down a field at a time,
the tracking servo is never quite on the track, and now and then the oxide is missing. The soft,
late colour, the blotchy colour noise, the torn bottom lines, the walking noise bar and the
repeated dropouts are just what that recorder does.

![Resolume's demo clip IntoTheGlow_02 through the deck: a symmetrical tunnel of lit panels, soft, the colour late and blotchy on the copper edges, and a band of tracking noise across the bottom](hero.jpg)

*Resolume's bundled demo clip IntoTheGlow_02 at the defaults, with Tracking up to 0.12 so the bar
has left the vertical interval. Rendered by the offline harness rather than captured from
Resolume.*

> **Before you rely on this:** this is **v0.2.1**, and it's still early days. The deck is
> measured rather than taken on trust, by a harness that drives the real plugin class and reads
> each claim back out of the picture it renders, at 320 × 180, 960 × 540 and
> 1280 × 720 and again on Apple's software renderer. It shows that:
>
> - chroma's response falls to half at 0.50000 MHz (39 lines) on PAL and NTSC, and luma's at
>   3.00, 2.76 and 2.40 MHz for SP, LP and EP where the raster can carry it;
> - a colour edge's chroma lags its luma by the stated delay to 1e-4 px;
> - the head switch disturbs exactly the lines from 6.5 H before vertical sync and not one row
>   above;
> - a forced 20° playback phase error is 20° of hue on every NTSC line and, on PAL, no hue shift
>   on any line and a saturation of cos 20°;
> - a dropout with DOC on is, bit for bit, the line 1H before;
> - a second generation multiplies the chroma response by the tape's filter again;
> - the tracking bar sits on every field line where the stated geometry puts it;
> - a resize changes nothing.
>
> Eight models broken on purpose are each shown to fail their check, and all 10 controls are
> shown to change the picture. **The checks verify the stated model, not a real deck**, and
> several of the format's numbers are weakly sourced or unsourced: Where the numbers come from
> says which.
>
> On macOS, Resolume has only driven v0.2.1 through Arena's REST API: it loads in Arena 7.29,
> and its six presets are listed, each recalls exactly, and each was drawn there as a still on
> a test picture, never watched moving. The fleet's own test host, `oxbow`, has run it too. The
> OpenFX build has run in DaVinci Resolve there, as a Fusion tool (see
> [OpenFX](#openfx-resolve-vegas-nuke-natron)). On Windows, a build of v0.1.0 loads, registers
> and renders in Resolume Arena 7.27.1 on software rendering (win-lab, Mesa llvmpipe, no GPU),
> with all 16 host controls matching what the plugin declares, in the fleet's Arena gate (9 of 9
> checks). The gate's picture is a still, and the tape noise and dropouts change every frame, so
> the picture never stands still: Opacity, Mix, Generation and Chroma Delay read as moving it,
> and the other seven controls came back inconclusive against that noise floor rather than dead.
> Software rendering says nothing about a GPU or about speed. v0.2.1 on Windows:
> Arena 7.27.1 on win-lab (Mesa llvmpipe) loaded it with every control as declared and listed and recalled all 6 presets exactly; the gate passed 9 checks and failed none. Try it on a spare layer before you put it in a show.
>
> This codebase was created with AI assistance, directed and reviewed by a human author.

---

## Installing

Every Resolume download has one effect in it, **SW Colourunder**. Drop it into Resolume's
effects folder and restart Resolume:

```
macOS    ~/Documents/Resolume Arena/Extra Effects/
Windows  %USERPROFILE%\Documents\Resolume Arena\Extra Effects\
```

Avenue uses the same layout under its own folder name. The effect then shows up in the effects
browser as **SW Colourunder**.

The macOS download is a universal build (Apple silicon and Intel), as a `.dmg` or a `.zip`.
It's Developer ID-signed and notarised by the release pipeline after publication, so the bundle
just loads; if macOS refuses a download, it predates the signing, so download it again. The
Windows download is an x64 installer or a `.zip`. It isn't code-signed, so the installer trips
SmartScreen once: **More info** → **Run anyway**.

### OpenFX: Resolve, Vegas, Nuke, Natron

From v0.2.0 the OpenFX build is a separate download, one zip a platform:
`colourunder-ofx-macos-universal.zip`, `colourunder-ofx-windows-x86_64.zip` and
`colourunder-ofx-linux-x86_64.zip`. Copy `Colourunder.ofx.bundle` into the system's OpenFX
folder and restart the host:

```
macOS    /Library/OFX/Plugins/
Windows  C:\Program Files\Common Files\OFX\Plugins\
Linux    /usr/OFX/Plugins/
```

It shows up as **Colourunder** in the host's **Stoatworks** group. It has the same ten controls
in the same three groups, with the same ranges and defaults, so everything in this guide applies
to it, with these differences:

- **The tape's clock is the clip's own time.** In Resolume the noise, the dropouts and the
  tracking drift run on the time since the effect started. In an OpenFX host they're tied to the
  frame: a frame always renders the same, whether it's rendered alone, in order or twice, and
  scrubbing back shows the same tape. The noise still changes with each video frame of the chosen
  standard (25 or 29.97 a second), so on a 50 or 60 fps timeline it holds for two frames. A host
  that gives no frame rate is taken to run at PAL's 25.
- **Standard and Speed can't be keyframed.** The sliders, Generation and DOC can.
- **A clip with straight (unpremultiplied) alpha** is recorded as the picture over black, as a
  premultiplied one is. At Mix 1 the output is opaque.
- **A proxy or reduced-resolution render** keeps the bandwidths, the delay, the head switch and
  the line count, which are set in microseconds and lines, but draws the noise per sample, so its
  pattern differs from the full-resolution render's.
- It renders on the CPU: about 4 ms a 1920 × 1080 frame at the defaults and 12 ms at
  Generation 5 on 8 threads of an M4 Max.

It's the same deck rather than a lookalike: the per-frame arithmetic is the same C++ as the Resolume
build's, and the per-pixel passes are a line-for-line copy of its shaders, checked against them
to within one 8-bit level. In DaVinci Resolve Studio 21.1 on macOS it renders as a Fusion tool,
and six frames rendered there match the fleet's own OpenFX test host's render of the same frames
to within one 8-bit level; it's only been tried there as a Fusion tool. **It has never been
loaded into Vegas, Nuke or Natron.** In the test host, a frame rendered alone, after the frames
before it or out of order came out byte for byte the same.

---

## The recorder, not the look

A VHS deck can't record colour at its broadcast frequency: the tape and heads can't carry a
4.43 MHz (PAL) or 3.58 MHz (NTSC) subcarrier alongside the luma. So the deck **heterodynes the
chroma down** to about 627 kHz (PAL) or 629 kHz (NTSC) and records it under the luma, which is
frequency-modulated onto a carrier between about 3.4 and 4.8 MHz. On playback the chroma is
heterodyned back up. That's the colour-under system, and it and the rotating heads are where
everything in this plugin comes from:

| the stage | what comes out |
| --- | --- |
| chroma recorded as a narrow band under the FM luma | **colour smears**: half amplitude at 0.5 MHz, about 39 lines of chroma against luma's 234 at SP |
| the playback filters' group delay | **colour arrives late**, right of every edge |
| noise added to the colour-under band, then the same filter | **blotches, not grain**: horizontal streaks of colour noise |
| FM luma: noise rising with frequency, then de-emphasis | fine horizontal luma noise, more at LP and EP |
| a playback phase error, per line, smooth down the field | **NTSC: the hue wanders. PAL: the alternating V axis and the 1H average turn it into desaturation** |
| the 1H comb (NTSC's crosstalk canceller, PAL's delay line) | chroma's vertical resolution halved, on both standards |
| two heads, switching 6.5 H before vertical sync | **the bottom lines tear sideways**, with a switching transient on the line the switch falls on |
| the head's path against the recorded track | **a noise bar** where it reads the wrong track; it rests in the vertical interval and walks up the picture as the tracking error drifts |
| missing oxide | a white streak, or with **DOC** the same stretch of the line 1H before, repeated |
| a copy of a copy | the whole chain again: colour at 0.35 MHz after two generations, the delay twice, the noise added again |

None of these is drawn on as an effect. Each one is the recorder doing what recorders do.

### How this differs from Ferric and Old Cathode

I've got two other plugins in this corner, and Colourunder is built not to repeat them.

- **[Ferric](https://stoatworks-labs.com/software/ferric/)** is the tape transport and the
  noise-reduction round trip: wow, flutter and scrape as one timing error in tape time, and a
  compander that encodes before the tape and decodes after it. Colourunder has neither. Its only
  time-base errors are the head switch's step and the lost sync inside the tracking bar, and it
  has no compander.
- **[Old Cathode](https://stoatworks-labs.com/software/old-cathode/)** is the broadcast composite
  route to a CRT: a subcarrier, dot crawl, cross-colour, ghosting, interlace twitter, the tube.
  Colourunder never makes a composite. Its chroma is band-limited as a baseband U/V pair, the
  colour-under band's equivalent, so there's **no dot crawl and no cross-colour**, and there's no
  CRT. Where the two overlap, Colourunder uses the recorder's own mechanism: Old Cathode's head
  switch is a smoothstep over the bottom few percent of the frame, Colourunder's lands on a stated
  line (6.5 H before V sync) and recovers over the TV's AFC; Old Cathode's tracking band is a
  sine-driven position of fixed width, Colourunder's bar is where the head crosses between two
  tracks of its own azimuth; and Old Cathode's PAL average is of two decoded composite lines,
  Colourunder's is of the colour-under chroma and applies to NTSC too.

They stack: Colourunder into Old Cathode is a VHS tape played into a CRT.

---

## Start here

Drop **SW Colourunder** on a clip. The defaults are a PAL LP recording played on a well-adjusted
deck: the colour soft and 0.45 µs late with some blotch, a little tracking error so the bar mostly
hides in the vertical interval and now and then flicks the bottom lines, a visible head-switch
tear at the very bottom, a few dropouts compensated. The output is opaque at Mix 1: a tape has no
alpha.

Then:

- **Colour on black shows the chroma best.** Saturated colour with hard edges (a figure on black)
  makes the ~40-line chroma and its delay obvious: grey luma edges on the left of every coloured
  shape, colour bleeding right.
- **Tracking walks the bar.** Raise Tracking slowly from 0 to 1 and the noise bar climbs out of the
  vertical interval and up the picture, wandering up and down as the error drifts. It moves less
  than the control suggests: at 0.3 it's still in the bottom tenth of the picture most of the
  time, and near 1 it reaches the upper half (found while filming the video).
- **Standard decides what the phase error does.** Raise Chroma Noise to 1 and switch between PAL
  and NTSC on a flat colour: PAL fades a little, NTSC's hue wanders in bands down the picture.
- **Generation is the dub.** Each step is another copy of the tape, through the whole chain again.

---

## The Deck group

**Standard** — PAL or NTSC. It sets the raster (576 or 480 active lines, two fields), the
colour-under carrier (626.953 or 629.371 kHz, informational: see How it works), where the head
switch falls, the video frame rate the noise refreshes at (25 or 29.97 a second), and (the one
you can see) what a playback phase error does. NTSC shows it as a hue shift; PAL inverts its V
axis on alternate lines, so after the 1H average the rotation cancels and only a loss of
saturation is left.

**Speed** — SP, LP or EP. Slower tape: less luma bandwidth (half amplitude at 3.0, 2.76 and
2.4 MHz) and more FM noise. LP is the default, the characteristic home-recording look. Only SP's
figure is confirmed; LP's is from one source and EP's from none (see Where the numbers come from).

**Tracking** — the tracking error, in track pitches. With a fixed slope the head crosses two track
pitches a field, so there is exactly one crossing a field, where it reads the wrong track and the
FM demodulator loses lock: a band about 19 lines deep of noise, colour gone, lines jittering. At 0
the crossing rests in the middle of the vertical interval and you see no bar (only a little extra
noise on the bottom few lines, as on a real, well-tracked VHS). As the error rises the bar enters
from the bottom and climbs; it's fully on screen by about 0.15. The error isn't constant: it
drifts, ± 80 % around the value you set, on a seeded wander through knots 1.7 s apart, so the bar
walks.

**Head Switch** — the head-to-head time-base step, 0 to 2 µs. The deck switches heads 6.5 lines
before each field's vertical sync; the new head's timing isn't the old one's, so the lines after
the switch jump sideways by this much and the TV's AFC pulls them back over about 12 lines. On the
line the switch falls on, a 2 µs switching transient (a burst of noise, the colour gone) starts at
the switch instant. It's at full strength from about 0.67 up and fainter below that, and at 0
there's no step and no transient. The switch lands 4.0 lines before the end
of a PAL field's active picture and 3.5 on NTSC, so on NTSC it cuts a line in half, 22.38 µs in.
The default 0.45 is 0.9 µs. The torn lines are only the last four of each field, under 1 % of
the picture's height (about 7 pixels of a 1080-line composition), so at full frame the tear is a
thin strip along the bottom edge; the video shows it four times up.

---

## The Tape group

**Wear** — dropouts, and a little extra RF noise. Up to 24 dropouts a generation a frame, 12 ×
Wear² expected, each 1 to 21 µs long, at random places. At 0 there are none.

**Generation** — 1 to 5: how many copies deep. Each generation is another deck: the chroma and
luma filters again, the delay again, the noise and the dropouts of that tape, and the head switch
again, in the same place, so its step accumulates. Two generations put chroma's half amplitude at
0.35 MHz (0.5/√2), the delay twice.

**DOC** — the dropout compensator. Off, a dropout is a white streak with no colour. On, the deck
repeats the same stretch of the line 1H before (the previous line of the same field), luma and
chroma together, from the nearest clean line.

---

## The Colour group

**Chroma Delay** — the playback filters' group delay, 0 to 1 µs: how late the colour arrives, right
of the luma. The default 0.45 µs is a second-order Butterworth's group delay at 0.5 MHz. At 0 the
colour is still smeared, but centred on its edges.

**Chroma Noise** — band-limited colour noise and the playback phase error together. The noise is
added to the colour-under band and filtered with it, so it comes out as horizontal blotches of
colour a few microseconds long. The phase error (up to 15° standard deviation at 1) moves smoothly
down the field: NTSC turns it into hue, PAL into desaturation.

**Mix** — back to the clip. At 1 the output is fully opaque; below 1 the output's alpha moves back
toward the clip's.

---

## Presets in Resolume's preset menu

From v0.2.1, Resolume's own preset menu, the dropdown at the top of the effect's panel, has six
presets for SW Colourunder. Colourunder has no Preset control of its own, so all six are
Arena-only. Each sets all nine deck controls: **Standard**, **Speed**, **Tracking**, **Head
Switch**, **Wear**, **Generation**, **DOC**, **Chroma Delay** and **Chroma Noise**.

- **Fresh SP**: a first-generation PAL SP recording, light wear. Tracking 0, so the bar stays in
  the vertical interval; a 0.5 µs head-switch step (Head Switch 0.25); Wear 0.1; the colour
  0.45 µs late with light noise (Chroma Noise 0.2). The cleanest of the six.
- **Rental Tape**: PAL LP, second generation, worn (Wear 0.6), with more chroma delay (0.6 µs,
  so 1.2 µs over the two generations) and more colour noise (0.6), and a 1 µs step.
- **EP Bootleg 3rd Gen**: NTSC EP, third generation: heavy colour noise (0.8) and 0.8 µs of delay
  a generation, a 1.4 µs step, Wear 0.5. On NTSC the phase error turns hue, so the colour
  wanders as well as smearing.
- **Bad Tracking**: PAL LP with Tracking at 0.7, so the noise bar has left the vertical interval
  and walks as the error drifts. Wear 0.4, a 1.2 µs step.
- **NTSC Hue Wander**: NTSC SP with Chroma Noise at full, so the hue wanders in bands down the
  picture. It shows best on flat colour.
- **Chewed Tape No DOC**: PAL LP at full Wear with DOC off, so every dropout shows as a white
  streak instead of being covered from the line before.

`presets/arena.json`, in the source, has the exact names and values; the Deck, Tape and Colour
sections above say what each value does. Head Switch 0 to 1 is a 0 to 2 µs step and Chroma Delay
0 to 1 is 0 to 1 µs; Generation runs 1 to 5. Two things follow from the recorder: **DOC** does
nothing unless Wear is above 0, because there are no dropouts to compensate, and the hue wander
needs **NTSC** with Chroma Noise up, because PAL turns the same phase error into paler colour.

There's nothing to install. The first time Arena or Avenue loads Colourunder, it writes them into
`Documents/Resolume Arena/Presets/Video Effects/SW Colourunder/` (Avenue's own folders in Avenue)
before Resolume reads that folder, so they're there on the first launch. Loaded anywhere but
Resolume, it writes nothing. They leave **Mix** and Arena's own Opacity alone. Colourunder only
replaces a preset it wrote and you haven't changed: edit one and yours stays, delete one and it
stays gone. Delete the whole `SW Colourunder` folder to get them all back, or set the environment
variable `STOATWORKS_ARENA_PRESETS=off` to stop it writing anything.

---

## Where the numbers come from

Several of the format's figures are weakly sourced, and one important one is disputed. Here's
where each one stands. ATTRIBUTIONS.md in the repository has the sources in full.

| figure | value here | status |
| --- | --- | --- |
| PAL colour-under carrier | 40.125 fH = 626.953 kHz | **confirmed**: vhs-decode (citing IEC 774-1), a digital-archivist.com article and US patent 5,500,739 agree |
| NTSC colour-under carrier | 40 fH = 629.371 kHz | **confirmed**, the same three |
| **chroma bandwidth** | half amplitude at **0.5 MHz** (39.0 lines PAL, 39.5 NTSC) | **unconfirmed, and the sources disagree.** US patent 5,500,739 and the spec this was built from give sidebands of about ± 500 kHz; Wikipedia gives 300 kHz of baseband chroma. 0.3 MHz would be 23 lines, not 39. The plugin reads the patent's sideband extent as the half-amplitude edge |
| luma, SP | half amplitude 3.0 MHz (234 lines PAL) | **confirmed**: Wikipedia's 3 MHz and 240 TVL agree with each other |
| luma, LP | 2.76 MHz (3.0 × 230/250) | **unconfirmed**: one source's line counts, from an earlier revision of the same article |
| luma, EP | 2.4 MHz | **unconfirmed: no source gives a number.** Chosen below LP |
| head switch | 6.5 H before V sync (± 1.5 H) | **confirmed**: four US patents quoting the VHS standard |
| where that falls in the picture | 4.0 lines before a PAL field's active end, 3.5 on NTSC | **derived** from BT.470-6 and SMPTE 170M line numbering |
| de-emphasis corner (shapes the FM noise) | 273.76 kHz | **unconfirmed** beyond vhs-decode, which cites IEC 774-1 p. 67 |
| noise levels, AFC time constant, head-switch step, tracking slope and threshold, dropout rate and length, phase-error size | see the controls above | **chosen**, not sourced |

The IEC 774-1 standard itself wasn't read, so every "IEC" figure above is second-hand.

---

## How it works

The host picture is averaged down onto the standard's lines (576 or 480, two fields interleaved),
each line sampled at up to 1024 points. Then, per generation, a noise pass, a **tape** pass (the
luma through the Speed's filter plus FM noise; the chroma through the colour-under filter with its
delay plus band-limited noise; the tracking bar; the switching transient; the phase rotation; the
dropouts flagged), a **comb** pass (chroma averaged with the line 1H before in the same field) and
a **DOC** pass. Finally each host row shows its nearest line, reconstructed across with a
Catmull-Rom filter and displaced by that line's time-base error.

- **The chroma path is baseband U/V**, not an actual heterodyne at 627 kHz. For the linear parts
  the two are the same, and the carrier shows only through the bandwidth.
- **The band edges are half-amplitude (−6 dB) points** of a Gaussian response plus a pure delay.
  A real deck's filters are neither Gaussian nor linear-phase; the Gaussian is what makes the band
  edge and the delay separately measurable. The filters are designed with the display's and the
  intake's own losses included, so the whole chain is half at the stated frequency at any size.
- **Y′UV is BT.601 with PAL's U and V scalings for both standards** (no YIQ for NTSC).
- **Everything per line is computed on the CPU in double** (the tracking geometry and drift, the
  head switch, the phase error's cosine and sine) and handed to the shaders, which do no
  trigonometry. Time is seconds since the first frame, in double, so the tracking drift is the same
  at any frame rate.

### In Resolume

For the first few frames after it loads, the plugin runs the tape on its own steady clock while it
works out whether the host counts time in seconds or milliseconds, then it switches to the host's.
From v0.2.1 the frame it switches on takes an ordinary step, so there's no jump in the tape's
timing. Before, that frame stepped by the wrong amount: 2 ms at 60 fps, or 0.3 s on a host whose
clock started just before the plugin's.

Resolume draws each frame more than once, for its output, its preview and its thumbnails, at the
same time. From v0.2.1 only the first draw of a moment moves the tape; the others show the same
frame. Before, while the plugin was still on its own clock, each extra draw moved the tape on a
little, so it jittered in the first moments after a clip started and the preview and the output
could show different noise.

From v0.2.1 the plugin also gives Resolume's graphics state back exactly as it found it, after
every frame, so effects and layers drawn after it aren't disturbed, and Resolume's own blend,
scissor or colour-mask settings can't spoil its passes. Before, a frame left Resolume with no
shader program and three texture units emptied, and a pixel-upload buffer left bound by the host
made every frame fail.

---

## Performance

Measured by the offline harness on an M4 Max, best of three, `glFinish` both sides, on a GPU shared
with other work:

| | defaults, ms a frame | Generation 5, Tracking 1, Wear 1 | memory held |
| --- | --- | --- | --- |
| 1280 × 720 | 0.48 | 1.80 | 39 MB |
| 1920 × 1080 | 0.93 | 3.65 | 59 MB |
| 3840 × 2160 | 1.42 | 4.10 | 76 MB |

4K costs little more than 1080p because the signal chain runs on a line raster of at most 1024
samples by 576 lines, whatever the composition's size. v0.2.1 at the defaults measured 0.50, 0.96
and 1.44 ms on the same machine. Nothing was timed inside Resolume, and nothing was timed on
Windows.

The OpenFX build renders on the CPU instead, measured the same way on the same machine:

| | defaults, ms a frame | Generation 5, Tracking 1, Wear 1 |
| --- | --- | --- |
| 1920 × 1080, 8 threads | 4.1 | 12.0 |
| 1920 × 1080, 1 thread | 28 | 83 |
| 3840 × 2160, 8 threads | 9.5 | 17.6 |

That's the effect alone. Inside the fleet's own OpenFX test host, which converts 8-bit frames
in and out and lends the effect 8 threads, a 1920 × 1080 frame took 6.1 ms at the defaults and
14.4 ms at Generation 5, and a 3840 × 2160 one 16 and 24 ms. Nothing was timed inside Resolve or
any other production host.

---

## If it looks wrong

**There's no tracking bar.** At low Tracking it rests in the vertical interval, below the
picture. Raise Tracking past about 0.1.

**The bar won't stay still.** It isn't meant to: the tracking error drifts. There's no control
for the drift rate in this version.

**The colour looks fine.** On a picture with little saturated colour, or on soft shapes, the
~40-line chroma hides. Try colour with hard edges on black.

**Nothing happens when I switch PAL and NTSC.** The difference is in the phase error, which is part
of Chroma Noise: raise it, and look at a flat colour.

**The picture is soft even at SP.** Luma is band-limited at every speed (3 MHz at SP is about 234
lines across the picture), and a small composition has fewer host pixels than the deck has lines.

**The bottom few lines are always disturbed.** That's the head switch, 6.5 lines before vertical
sync, and the noise flank of a tracking bar resting in the vertical interval. Head Switch 0 removes
the step and the 2 µs switching transient with it; the noise flank stays, as it does on a real,
well-tracked VHS.

**The tape jitters just after a clip starts, or the preview and the output show different
noise.** From v0.2.1 they shouldn't. Resolume draws the same moment again for the preview, the
output and a thumbnail, and in the first few frames each of those used to move the tape. If you
still see it, it's a bug worth reporting, with the host and version.

**Layers or effects drawn after Colourunder look wrong.** From v0.2.1 they shouldn't: the plugin
hands Resolume's graphics state back as it found it after every frame. If you still see it, report
it with the host, its version and the composition's layout.

**Resolume stalls for a moment when you add the effect.** From v0.2.1 it shouldn't. Creating the
effect used to run a shell command to make the log folder, a few milliseconds' work, and now takes
microseconds. The first time in each Resolume session it also checks its presets, and writes them
if they need it.

**SW Colourunder isn't in the effects browser.** Check the folder under Installing, and that
Resolume was restarted.

**The effect does nothing at all.** A shader that won't compile looks just like that, and the
actual message is in the log:

```
macOS    ~/Library/Logs/colourunder/colourunder.YYYY-MM-DD.log
Windows  %LOCALAPPDATA%\colourunder\logs\colourunder.YYYY-MM-DD.log
```

From v0.2.1 the folder and the file are made when the plugin writes its first line, not before. To
put the log somewhere else, set the environment variable `COLOURUNDER_LOG_DIR` to a folder; it's
read when that first line is written. Before v0.2.1 the variable was `FILAMENT_LOG_DIR`, a slip from
the plugin Colourunder was made from.

---

## Known limits

- **The chroma bandwidth is disputed** (0.5 MHz here, 0.3 MHz in another source), and the LP and
  EP luma figures are weakly sourced or not sourced at all. See Where the numbers come from.
- **The filters are Gaussian with a pure delay**, not a real deck's; there's no heterodyne.
- **No composite between generations**, so a dub adds no cross-colour; no pre-emphasis clipping,
  so there's no white streaking after sharp edges; no azimuth crosstalk; no audio.
- **Both fields switch heads at the same place**, and each field is treated as whole lines: a real
  deck puts one field's switch mid-line, and PAL's and NTSC's half lines aren't modelled. The
  head-switch step has the same sign at both switches.
- **The tracking bar's core is a fixed ~19 lines** once on screen. What grows with the error is how
  much of it has left the vertical interval, not its own width.
- **The drift rate is fixed** (knots 1.7 s apart), and not tempo-synced.
- **In Resolume, only driven through Arena's REST API.** On macOS, v0.2.1 loads in Arena 7.29
  and its six presets are listed, recalled exactly and drawn as stills on a test picture; nobody
  has watched it moving in Arena's window. Everything numeric was compiled, rendered and measured
  offline against the real plugin class in a headless CGL context, plus an `oxbow` load, and the
  v0.2.1 fixes are proven there, not in Resolume. v0.2.1 on Windows: Arena 7.27.1 on win-lab (Mesa llvmpipe) loaded it with every control as declared and listed and recalled all 6 presets exactly; the gate passed 9 checks and failed none.
- **Never seen on camera footage**, only on Resolume's bundled CG loops and generated bars.
- **Only ever run on an Apple M4 Max**, although the macOS build contains an Intel slice. On
  Windows, see the note at the top of this guide.
- **No Preset control**: the six presets are only in Resolume's own menu.
- **The OpenFX build has never been loaded into Vegas, Nuke or Natron**, and into DaVinci
  Resolve only as a Fusion tool; beyond that, only into the fleet's own OpenFX test host. All of
  it on macOS. The Windows and Linux OpenFX builds are compiled by CI; the Linux one is
  load-tested there, and neither has rendered a frame in any host.
- **There's a browser demo** at [colourunder-demo.stoatworks-labs.com](https://colourunder-demo.stoatworks-labs.com/).
  It's a port to a web page rather than the plugin: the eight shaders run in WebGL2 unedited, and the
  per-line CPU half (the tracking geometry and drift, the head switch, the phase error, the
  dropouts) is rewritten in JavaScript and checked against the C++ by a script in the repository.
  It needs float render targets and more fragment uniforms than WebGL2 promises; the page lists
  what it doesn't reproduce.

---

## About

The last group, **About** (folded, in the OpenFX build), carries the plugin's name, version,
licence and maker, and buttons that open this user guide ([stoatworks-labs.com/software/colourunder/guide/](https://stoatworks-labs.com/software/colourunder/guide/)),
the project page, the source on GitHub and the support page in your browser.

VHS is a format; the plugin is not affiliated with, or endorsed by, JVC or any maker of video
recorders, and names are used only to describe the format it models.

## Reporting something

[github.com/stoatworks-labs/colourunder/issues](https://github.com/stoatworks-labs/colourunder/issues).
A screenshot, the Deck, Tape and Colour settings, and the composition's resolution and frame rate
are usually enough. If the effect did nothing, attach the log.
