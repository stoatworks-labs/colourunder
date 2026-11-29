#!/usr/bin/env bash
#
# Everything that can be checked without a host, in one go, in the order that
# fails fastest.
#
#   tools/verify.sh
#
# Each check answers a question none of the others can:
#
#   build         a FRESH universal Release build. Not the dev build: CMake
#                 latches the architecture list at the first target, so the
#                 only build worth measuring is one configured from nothing.
#   shaders       does every shader compile, through a real GLSL compiler,
#                 before a host has to find out. The shaders are assembled at
#                 run time from their bodies, so the text compiled here
#                 is what `cutest --dump-shaders` writes: the exact strings the
#                 plugin hands the driver. Then a grep for every GLSL 4.10
#                 reserved word used as an identifier, because Apple's compiler
#                 and glslc accept some (`packed`) that Mesa refuses.
#   demo          the browser demo's copy of every shader is still the plugin's,
#                 character for character, and every stage it assembles is
#                 what the plugin compiles (demo/tools/check_shaders.py --dump);
#                 and its hand PORT of the CPU half (demo/model.js) still gives
#                 every declaration, clock value, LineData float and uniform
#                 the plugin's own constructor and ProcessOpenGL do, run under
#                 a recorder (demo/tools/check_port.sh).
#   physics       every harness check, at THREE rasters: 320x180, which is what
#                 CI renders at (a line raster of 320 samples, and fewer host rows
#                 than lines); 960x540 (one sample a pixel, still fewer rows than
#                 lines); and 1280x720 (two pixels a sample, the display's
#                 reconstruction in the chain, more rows than lines). Each
#                 measures its property out of the plugin's own picture:
#                   --chroma      chroma's half amplitude is the colour-under
#                                 band's (0.5 MHz, ~40 lines); luma the Speed's
#                   --delay       chroma lags luma by the stated group delay
#                   --switch      the head switch disturbs the lines from 6.5 H
#                                 before V sync, and nothing above
#                   --pal         a phase error: desaturation on PAL, hue on NTSC
#                   --doc         a forced dropout with DOC on is 1H earlier, exactly
#                   --generation  a second generation is the tape's filter again
#                   --tracking    the bar where the error puts it, widening,
#                                 walking, the same at any frame rate
#                   --resize      the state survives a resize
#                   --negative    every one of those FAILS on a perturbed model
#                   --cpu         the OpenFX build's CPU passes give the GPU's
#                                 picture per pixel, and a control that must
#                                 differ does
#                   --glstate     the host's GL state comes back as it was
#                                 handed over, and none of it reaches the
#                                 picture
#                 and again on Apple's SOFTWARE renderer (CI's), which is not
#                 bit-repeatable (CUTEST_RENDERER=software).
#   host          what Resolume does that the physics' synthetic clock does
#                 not: --construct (the first constructor takes microseconds
#                 and touches no disk), --clock (milliseconds, the unit left
#                 to the vote, each instant drawn three times: a repeat moves
#                 nothing, no step is taken across the two clocks).
#   pipe          the fleet's frame contract, plus what a closed stdout (exit
#                 1, not SIGPIPE's 141), an unknown cue, a stepped option, a
#                 stepped boolean, a stepped integer and a ramped slider do;
#                 and every frame drawn three times at the same host time
#                 (--repeat 3, Resolume's preview, output and thumbnails) is
#                 the once-drawn stream byte for byte.
#   sweep         does every control change the picture (the mean of 60 frames,
#                 90 for Tracking). A GLSL uniform whose name does not
#                 match the C++ is ignored without a word.
#   bench         the render cost and the state held, for the record.
#   registration  does the bundle contain a plugin at all -- a file-scope
#                 CFFGLPluginInfo nothing names, which a linker may drop while
#                 still producing a bundle that loads and exports plugMain.
#   lipo          is the build really universal.
#   plist         does CFBundleExecutable name the binary that is on disk.
#   codesign      the exact command the release job runs, against a copy.
#   oxbow         a real FFGL host loads the bundle and reports the name, id
#                 and type it sees -- the name field is not null-terminated
#                 and a host truncates silently past 16 characters.
#   openfx        the OpenFX bundle: CFBundleExecutable on disk, the bundle id,
#                 OfxGetPlugin exported, universal, ad-hoc signable (the
#                 release step), and ofxprobe -- a real OFX host -- loads it
#                 from THIS build, sees its ten controls and renders a frame.
#
set -uo pipefail

cd "$(dirname "$0")/.."

# resolume-ofx-bridge, for ofxprobe. It sits beside this repo's checkout --
# and from a git worktree `..` is the worktrees folder, not Projects/resolume,
# so the main checkout is found through git's common dir as well.
# COLOURUNDER_BRIDGE overrides both, and OFXPROBE the probe itself.
BRIDGE="${COLOURUNDER_BRIDGE:-}"
if [ -z "$BRIDGE" ]; then
	for candidate in "../resolume-ofx-bridge" \
	                 "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)")/../resolume-ofx-bridge"; do
		if [ -d "$candidate/build" ]; then
			BRIDGE="$candidate"
			break
		fi
	done
fi
BRIDGE="${BRIDGE:-../resolume-ofx-bridge}"

# oxbow, the FFGL test host. It sits beside this repo's checkout -- and from
# a git worktree `..` is the worktrees folder, not Projects/resolume, so the
# main checkout is found through git's common dir as well. OXBOW names the
# binary outright.
OXBOW_REPO=""
for candidate in "../oxbow" \
                 "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)")/../oxbow"; do
	if [ -d "$candidate/build" ]; then
		OXBOW_REPO="$candidate"
		break
	fi
done
OXBOW_REPO="${OXBOW_REPO:-../oxbow}"

BUILD="${BUILD:-build-universal}"
failures=0

step() { printf '\n\033[1m== %s\033[0m\n' "$1"; }
pass() { printf '   \033[32mok\033[0m   %s\n' "$1"; }
fail() { printf '   \033[31mFAIL\033[0m %s\n' "$1"; failures=$(( failures + 1 )); }

step "build (fresh universal Release, $BUILD)"
rm -rf "$BUILD"
if cmake -B "$BUILD" -DCMAKE_BUILD_TYPE=Release >/dev/null 2>&1 \
   && cmake --build "$BUILD" --parallel >/dev/null 2>&1; then
	pass "builds"
else
	fail "build failed -- run: cmake -B $BUILD -DCMAKE_BUILD_TYPE=Release && cmake --build $BUILD"
	exit 1
fi

CUTEST="$BUILD/cutest"

#---------------------------------------------------------------------------
# Every shader, through a real GLSL compiler.
#
# --target-env=opengl4.5 with -fauto-map-locations: glslc targets SPIR-V, which
# demands an explicit layout( location ) on every uniform and varying. Those are
# Vulkan rules and not GLSL ones, and without the flag every shader "fails" for
# reasons that have nothing to do with the code.
#
# glslc is optional -- `brew install shaderc` -- so a machine without it skips
# rather than fails. No shaders at all is a FAILURE: it means the dump broke.
#---------------------------------------------------------------------------
step "shaders"
dir="$( mktemp -d )"
"$CUTEST" --dump-shaders "$dir" >/dev/null
if ! command -v glslc >/dev/null 2>&1; then
	printf '   skipped: glslc not installed (brew install shaderc)\n'
else
	n=0; bad=0
	for shader in "$dir"/*.vert "$dir"/*.frag; do
		[ -e "$shader" ] || continue
		n=$(( n + 1 ))
		if ! glslc --target-env=opengl4.5 -fauto-map-locations "$shader" -o /dev/null 2>"$dir/err"; then
			printf '   %s does not compile\n' "$( basename "$shader" )"
			sed "s|$dir/||; s|^|      |" "$dir/err"
			bad=$(( bad + 1 ))
		fi
	done
	if [ "$n" -eq 0 ]; then
		fail "no shaders were dumped"
	elif [ "$bad" -eq 0 ]; then
		pass "all $n shaders compile"
	else
		fail "$bad of $n shaders do not compile"
	fi
fi
# The GLSL 4.10 reserved words (s3.6 of the spec: keywords reserved for future
# use, plus the ones the fleet has been bitten by) as identifiers. Apple's
# compiler and glslc accept `packed`; Mesa's llvmpipe, which the Arena gate
# runs on, does not. Matched as whole words followed by something an
# identifier is followed by, on lines that are not comments.
reserved='common|partition|active|asm|class|union|enum|typedef|template|this|packed|resource|goto|inline|noinline|public|static|extern|external|interface|long|short|half|fixed|unsigned|superp|input|output|hvec2|hvec3|hvec4|fvec2|fvec3|fvec4|sampler3DRect|filter|sizeof|cast|namespace|using|row_major|patch|sample|subroutine'
hits=$( cat "$dir"/*.vert "$dir"/*.frag | sed 's|//.*||' | grep -nwE "($reserved)" | grep -vE '^\s*$' || true )
if [ -z "$hits" ]; then
	pass "no GLSL 4.10 reserved word used as an identifier"
else
	fail "a GLSL 4.10 reserved word appears in a shader:"
	printf '%s\n' "$hits" | sed 's/^/      /'
fi

#---------------------------------------------------------------------------
# The browser demo. Its copy of every shader is the plugin's, character for
# character, and each stage the page assembles is byte for byte the one the
# plugin compiled, dumped above: a shader change means
# `python3 demo/tools/sync_shaders.py`, never a hand edit of demo/plugin.js.
# Then its PORT of the CPU half against the plugin's own C++ (check_port.sh
# exits 3 to skip without node or a compiler). Neither says anything about the
# page's GL half; only a reader and the page-vs---pipe comparison in AGENTS.md
# check that.
#---------------------------------------------------------------------------
step "demo"
if [ -f demo/tools/check_shaders.py ]; then
	if out=$(python3 demo/tools/check_shaders.py --dump "$dir" 2>&1); then
		pass "$( printf '%s\n' "$out" | tail -1 )"
	else
		fail "the demo's shaders have drifted from source/ -- run: python3 demo/tools/sync_shaders.py"
		printf '%s\n' "$out" | tail -14
	fi
	out=$(demo/tools/check_port.sh 2>&1)
	status=$?
	if [ "$status" -eq 0 ]; then
		pass "$( printf '%s\n' "$out" | grep -E '^ok +[0-9]+ scenarios' | sed 's/^ok *//' )"
	elif [ "$status" -eq 3 ]; then
		printf '   skipped: %s\n' "$out"
	else
		fail "the demo's port (demo/model.js) no longer matches the plugin's C++ -- run: demo/tools/check_port.sh"
		printf '%s\n' "$out" | tail -14
	fi
else
	printf '   skipped: no demo/\n'
fi
rm -rf "$dir"

for size in 320x180 960x540 1280x720; do
	step "physics at $size"
	for check in chroma delay switch pal doc generation tracking resize negative cpu glstate; do
		if out=$("$CUTEST" --$check --size $size 2>&1); then
			pass "cutest --$check: $( printf '%s\n' "$out" | grep -v '^$' | tail -1 )"
		else
			fail "cutest --$check at $size"
			printf '%s\n' "$out" | sed 's/^/      /'
		fi
	done
done

# The whole physics list again on Apple's SOFTWARE renderer, which is what
# GitHub's macOS runners have. It is not repeatable at the last bit (repousse's
# resize check failed CI by one ulp), so a check that asserts exactness on this
# Mac's GPU is found here before CI finds it.
step "physics at 320x180 on the software renderer (CI's)"
for check in chroma delay switch pal doc generation tracking resize negative cpu glstate; do
	if out=$(CUTEST_RENDERER=software "$CUTEST" --$check --size 320x180 2>&1); then
		pass "cutest --$check (software): $( printf '%s\n' "$out" | grep -v '^$' | tail -1 )"
	else
		fail "cutest --$check at 320x180 on the software renderer -- run: CUTEST_RENDERER=software $CUTEST --$check --size 320x180"
		printf '%s\n' "$out" | sed 's/^/      /'
	fi
done

step "names and model"
if out=$("$CUTEST" --names --model 2>&1); then
	pass "$( printf '%s\n' "$out" | grep -v '^$' | tail -1 )"
else
	fail "cutest --names --model"
	printf '%s\n' "$out" | sed 's/^/      /'
fi

# What Resolume does that the physics' synthetic clock does not. --construct
# runs alone: it measures its process's FIRST constructor.
step "host"
for check in construct clock; do
	if out=$("$CUTEST" --$check 2>&1); then
		pass "cutest --$check: $( printf '%s\n' "$out" | grep -v '^$' | tail -1 )"
	else
		fail "cutest --$check"
		printf '%s\n' "$out" | sed 's/^/      /'
	fi
done

#---------------------------------------------------------------------------
# --pipe, in the fleet's frame format. Two and a half frames in must be exactly
# two frames out and a clean exit -- a partial frame is the end of the stream,
# never a frame -- and a cue naming no parameter must be refused rather than
# silently doing nothing to the picture.
#---------------------------------------------------------------------------
step "pipe"
W=64; H=36
frame=$(( W * H * 4 ))
raw=$( mktemp ); cues=$( mktemp ); out=$( mktemp )
head -c $(( frame * 5 / 2 )) /dev/zero > "$raw"
got=$( "$CUTEST" --pipe --size ${W}x${H} < "$raw" 2>/dev/null | wc -c | tr -d ' ' )
status=${PIPESTATUS[0]}
if [ "$status" -eq 0 ] && [ "$got" = "$(( frame * 2 ))" ]; then
	pass "2.5 frames in, exactly 2 frames out, clean exit"
else
	fail "2.5 frames in gave $got bytes out (want $(( frame * 2 ))), exit $status"
fi
# Read from a file, not a pipe: a writer killed by SIGPIPE would fail the
# pipeline whatever cutest did, and the refusal would pass for the wrong reason.
printf '0 No Such Control 0.5\n' > "$cues"
"$CUTEST" --pipe --size ${W}x${H} --script "$cues" < "$raw" >/dev/null 2>&1
status=$?
if [ "$status" -eq 2 ]; then
	pass "a cue naming no parameter is refused (exit 2)"
else
	fail "a cue naming no parameter gave exit $status, not 2"
fi
# A reader that hangs up early (`| head -c 1`, ffmpeg dying) must end the run
# with exit 1 and a message, not SIGPIPE's silent 141.
head -c $(( frame * 20 )) /dev/zero > "$raw"
"$CUTEST" --pipe --size ${W}x${H} < "$raw" 2>/dev/null | head -c 1 >/dev/null
status=${PIPESTATUS[0]}
if [ "$status" -eq 1 ]; then
	pass "a closed stdout ends the run with exit 1, not SIGPIPE"
else
	fail "a closed stdout gave exit $status, not 1"
fi
# A failed render ends the run with exit 1 too.
"$CUTEST" --pipe --size ${W}x${H} --fail-render-at 3 < "$raw" >/dev/null 2>&1
status=$?
if [ "$status" -eq 1 ]; then
	pass "a failed render ends the run with exit 1"
else
	fail "a failed render gave exit $status, not 1"
fi
# Options, booleans and integers STEP between cues; sliders RAMP. The noise
# changes every video frame, so no two frames of a run are alike: each frame
# of the scripted run is compared with the same frame of a run that held one
# value throughout. A cue of A at frame 0 and B at frame 4: frames 0-3 must be
# the constant-A run's and 4-5 the constant-B run's. A ramp would put the
# midpoint on frame 2 and match neither.
python3 -c "import sys; sys.stdout.buffer.write(bytes([180,120,90,255]) * ($W * $H * 6))" > "$raw"
steps() {  # steps NAME A B EXTRA... : scripted A->B at frame 4 against constant A and constant B
	local name="$1" a="$2" b="$3"; shift 3
	printf '0 %s %s\n4 %s %s\n' "$name" "$a" "$name" "$b" > "$cues"
	"$CUTEST" --pipe --size ${W}x${H} "$@" --script "$cues" < "$raw" > "$out" 2>/dev/null
	"$CUTEST" --pipe --size ${W}x${H} "$@" --set "$name=$a" < "$raw" > "$out.a" 2>/dev/null
	"$CUTEST" --pipe --size ${W}x${H} "$@" --set "$name=$b" < "$raw" > "$out.b" 2>/dev/null
	python3 - "$out" "$out.a" "$out.b" $frame <<'PY'
import sys
s, a, b = (open(p, 'rb').read() for p in sys.argv[1:4]); n = int(sys.argv[4])
f = lambda d, i: d[i * n:(i + 1) * n]
ok = len(s) == 6 * n and all(f(s, i) == f(a, i) for i in range(4)) and all(f(s, i) == f(b, i) for i in (4, 5)) and f(a, 2) != f(b, 2)
sys.exit(0 if ok else 1)
PY
}
if steps Standard 0 1; then
	pass "an option cue steps (frames 0-3 PAL, 4-5 NTSC), no ramp between"
else
	fail "an option cue did not step -- see the loadScript/valueAt kinds in tools/cutest/main.cpp"
fi
if steps DOC 0 1 --set "Wear=1"; then
	pass "a boolean cue steps (DOC off on frames 0-3, on from 4)"
else
	fail "a boolean cue did not step"
fi
if steps Generation 1 5; then
	pass "an integer cue steps (Generation 1 on frames 0-3, 5 from 4), no 3 between"
else
	fail "an integer cue did not step"
fi
# A slider RAMPS: Mix 0 at frame 0 and 1 at frame 4 puts 0.5 on frame 2.
printf '0 Mix 0\n4 Mix 1\n' > "$cues"
"$CUTEST" --pipe --size ${W}x${H} --script "$cues" < "$raw" > "$out" 2>/dev/null
"$CUTEST" --pipe --size ${W}x${H} --set "Mix=0.5" < "$raw" > "$out.a" 2>/dev/null
if python3 - "$out" "$out.a" $frame <<'PY'
import sys
s, a = (open(p, 'rb').read() for p in sys.argv[1:3]); n = int(sys.argv[3])
sys.exit(0 if len(s) == 6 * n and s[2 * n:3 * n] == a[2 * n:3 * n] else 1)
PY
then
	pass "a slider cue ramps (Mix 0 -> 1 over frames 0-4 is 0.5 on frame 2)"
else
	fail "a slider cue did not ramp"
fi
rm -f "$out.a" "$out.b"
# Resolume draws each instant two or more times (the output, the preview,
# thumbnails) with SetTime repeating the same time. Every frame drawn three
# times must be the once-drawn stream, byte for byte: a repeat moves nothing.
python3 -c "import sys; sys.stdout.buffer.write(bytes((i * 37 + (i >> 8) * 11) % 256 for i in range($W * $H * 4 * 30)))" > "$raw"
"$CUTEST" --pipe --size ${W}x${H} --set "Wear=1" --set "Tracking=0.5" --set "Generation=2" < "$raw" > "$out" 2>/dev/null
"$CUTEST" --pipe --size ${W}x${H} --set "Wear=1" --set "Tracking=0.5" --set "Generation=2" --repeat 3 < "$raw" > "$out.a" 2>/dev/null
if [ -s "$out" ] && cmp -s "$out" "$out.a"; then
	pass "every frame drawn three times at the same host time is the once-drawn stream, byte for byte (--repeat 3, 30 frames)"
else
	fail "drawing each frame three times (--repeat 3) changed the stream"
fi
rm -f "$out.a"
rm -f "$raw" "$cues" "$out"

step "sweep"
if out=$(python3 tools/sweep.py --binary "$CUTEST" 2>/dev/null); then
	pass "$( printf '%s\n' "$out" | tail -1 )"
else
	fail "tools/sweep.py reports a dead control"
	printf '%s\n' "$out" | grep -E '^DEAD|DEAD CONTROLS' | sed 's/^/      /'
fi

step "bench (for the record)"
"$CUTEST" --bench --frames 60 2>&1 | sed -n '3,6p' | sed 's/^/   /'

BUNDLE="$BUILD/Colourunder.bundle"
BIN="$BUNDLE/Contents/MacOS/Colourunder"

if [ "$(uname)" = "Darwin" ] && [ -d "$BUNDLE" ]; then
	step "registration"
	# `nm ... | grep -q X` FAILS when grep FINDS its match under `set -o pipefail`:
	# grep exits at once, nm takes SIGPIPE, and the pipeline reports failure.
	# Capture and match instead of piping.
	syms=$(nm -gU "$BIN" 2>/dev/null)
	case "$syms" in
		*_plugMain*) pass "exports plugMain" ;;
		*) fail "no plugMain -- the bundle contains no plugin" ;;
	esac

	step "lipo"
	archs=$(lipo -archs "$BIN" 2>/dev/null)
	case "$archs" in *arm64*) pass "arm64 present" ;; *) fail "no arm64 (got: $archs)" ;; esac
	case "$archs" in *x86_64*) pass "x86_64 present" ;; *) fail "no x86_64 (got: $archs) -- a universal build was asked for" ;; esac

	step "plist"
	exe=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$BUNDLE/Contents/Info.plist" 2>/dev/null)
	ident=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$BUNDLE/Contents/Info.plist" 2>/dev/null)
	if [ -n "$exe" ] && [ -f "$BUNDLE/Contents/MacOS/$exe" ]; then
		pass "CFBundleExecutable ($exe) is on disk"
	else
		fail "CFBundleExecutable is '$exe' but no such binary exists -- codesign will fail after the tag"
	fi
	if [ "$ident" = "com.stoatworks.ffgl.colourunder" ]; then
		pass "CFBundleIdentifier is $ident"
	else
		fail "CFBundleIdentifier is '$ident'"
	fi

	step "codesign"
	tmp=$(mktemp -d)
	cp -R "$BUNDLE" "$tmp/" 2>/dev/null
	if codesign --force --sign - --timestamp=none "$tmp/Colourunder.bundle" >/dev/null 2>&1; then
		pass "ad-hoc signs (the command the release job runs)"
	else
		fail "ad-hoc signing failed"
	fi
	rm -rf "$tmp"

	step "oxbow"
	OXBOW="${OXBOW:-$OXBOW_REPO/build/oxbow}"
	if [ -x "$OXBOW" ]; then
		probe=$("$OXBOW" probe "$BUNDLE" 2>&1)
		for want in "name:        SW Colourunder" "id:          CU01" "type:        effect"; do
			case "$probe" in
				*"$want"*) pass "host sees '$want'" ;;
				*) fail "host does not see '$want' -- see: $OXBOW probe $BUNDLE" ;;
			esac
		done
		self=$("$OXBOW" selftest "$BUNDLE" 2>&1)
		case "$self" in
			*"selftest:    PASS"*) pass "instantiates through plugMain and renders 120 frames" ;;
			*) fail "oxbow selftest did not pass -- see: $OXBOW selftest $BUNDLE" ;;
		esac
	else
		printf '   skipped: oxbow not built at %s\n' "$OXBOW"
	fi
fi

#---------------------------------------------------------------------------
# The OpenFX bundle.
#
# cmake/InfoOFX.plist.in is copied from repo to repo, and the version it was
# once copied from had the PREVIOUS plugin's name in CFBundleExecutable. That
# does not fail the build: the bundle assembles, lipo and nm both pass, a probe
# host loads it and renders. It fails at RELEASE time, in codesign, with a
# message about a "subcomponent" that never mentions the plist. So the plist is
# checked against the binary and the release job's codesign is run on a copy.
#
# ofxprobe scans /Library/OFX/Plugins as well as --dir and the first identifier
# match wins, so the check also asserts the bundle it rendered is this build's.
#---------------------------------------------------------------------------
OFXBUNDLE="$BUILD/Colourunder.ofx.bundle"
OFXBIN="$OFXBUNDLE/Contents/MacOS/Colourunder.ofx"
if [ "$(uname)" = "Darwin" ]; then
	step "openfx"
	if [ ! -f "$OFXBIN" ]; then
		fail "no OpenFX bundle at $OFXBUNDLE (configured with -DBUILD_OFX=OFF?)"
	else
		exe=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$OFXBUNDLE/Contents/Info.plist" 2>/dev/null)
		ident=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$OFXBUNDLE/Contents/Info.plist" 2>/dev/null)
		if [ -n "$exe" ] && [ -f "$OFXBUNDLE/Contents/MacOS/$exe" ]; then
			pass "CFBundleExecutable ($exe) is on disk"
		else
			fail "CFBundleExecutable is '$exe' but no such binary is in Contents/MacOS"
		fi
		if [ "$ident" = "com.stoatworks.colourunder.ofx" ]; then
			pass "CFBundleIdentifier is $ident"
		else
			fail "CFBundleIdentifier is '$ident'"
		fi
		syms=$(nm -gU "$OFXBIN" 2>/dev/null)
		case "$syms" in
			*_OfxGetPlugin*) pass "exports OfxGetPlugin" ;;
			*) fail "no OfxGetPlugin -- no OFX host will see a plugin" ;;
		esac
		archs=$(lipo -archs "$OFXBIN" 2>/dev/null)
		case "$archs" in *arm64*) pass "arm64 present" ;; *) fail "no arm64 (got: $archs)" ;; esac
		case "$archs" in *x86_64*) pass "x86_64 present" ;; *) fail "no x86_64 (got: $archs)" ;; esac
		tmp=$(mktemp -d)
		cp -R "$OFXBUNDLE" "$tmp/" 2>/dev/null
		if codesign --force --sign - --timestamp=none "$tmp/Colourunder.ofx.bundle" >/dev/null 2>&1; then
			pass "ad-hoc signs (the command the release job runs)"
		else
			fail "the OpenFX bundle will not codesign"
			codesign --force --sign - --timestamp=none "$tmp/Colourunder.ofx.bundle" 2>&1 | sed 's/^/      /'
		fi
		rm -rf "$tmp"

		OFXPROBE="${OFXPROBE:-$BRIDGE/build/ofxprobe}"
		if [ ! -x "$OFXPROBE" ]; then
			printf '   skipped: ofxprobe not built at %s -- the OpenFX render is unchecked\n' "$OFXPROBE"
		else
			summary=$("$OFXPROBE" --dir "$BUILD" --quiet 2>&1)
			listing=$(printf '%s\n' "$summary" | sed -n '/^com.stoatworks.colourunder$/,/^$/p')
			case "$listing" in
				*"bundle     : $BUILD/Colourunder.ofx.bundle"*) pass "ofxprobe finds com.stoatworks.colourunder in this build" ;;
				*) fail "ofxprobe does not find com.stoatworks.colourunder in $BUILD (another bundle with the identifier first?)"
				   printf '%s\n' "$listing" | sed 's/^/      /' ;;
			esac
			missing=""
			for name in standard speed tracking headSwitch wear generation doc chromaDelay chromaNoise mix; do
				# A here-string, not a pipe: `printf | grep -q` under pipefail
				# fails when grep FINDS its match and the writer takes SIGPIPE.
				grep -qE "^ +$name " <<<"$listing" || missing="$missing $name"
			done
			if [ -z "$missing" ]; then
				pass "the host sees all ten controls"
			else
				fail "the host does not see:$missing"
			fi
			out=$(mktemp -d)
			result=$("$OFXPROBE" --dir "$BUILD" --render com.stoatworks.colourunder --size 640x360 --out "$out/ofx.bmp" 2>&1)
			case "$result" in
				*"rendered 640x360"*)
					if grep -qE "^ *0 of [0-9]+ bytes differ" <<<"$result"; then
						fail "the OpenFX bundle renders its input unchanged"
					else
						pass "renders a frame ($(grep -oE '[0-9]+ of [0-9]+ bytes differ' <<<"$result"))"
					fi ;;
				*) fail "the OpenFX bundle does not render"
				   printf '%s\n' "$result" | sed 's/^/      /' ;;
			esac
			rm -rf "$out"
		fi
	fi
fi

# ---------------------------------------------------------------------------
# Arena presets: the XML compiled into the plugin (presets/arena/**.xml) must be
# what presets/arena.json says, built by the fleet kit in
# stoatworks-backend/resolume-presets. The kit lives outside this repo, so a
# machine without the backend checkout skips the check.
# ---------------------------------------------------------------------------
step "Arena presets"
KIT="${ARENA_PRESETS_KIT:-$HOME/Projects/infrastructure/stoatworks-backend/resolume-presets/arena_presets.py}"
if [[ ! -f "$KIT" ]]; then
	printf '   skipped: no kit at %s -- presets/arena/**.xml is UNCHECKED\n' "$KIT"
elif python3 "$KIT" build . --check >/dev/null 2>&1; then
	pass "presets/arena/**.xml agrees with presets/arena.json"
else
	fail "presets/arena/**.xml is stale: run $KIT build ."
fi

printf '\n'
if [ "$failures" -eq 0 ]; then
	printf '\033[32mall checks passed\033[0m\n'
else
	printf '\033[31m%d check(s) failed\033[0m\n' "$failures"
fi
exit $(( failures > 0 ? 1 : 0 ))
