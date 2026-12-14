# vodka-fw

[VODKA](https://github.com/skuza-oss/vodka) v0.7.0 with a patch for running NVIDIA Reflex 2 Frame Warp together
with DLSS frame generation, plus a one-command setup.

**Experimental.** NVIDIA does not support Frame Warp and frame generation together. This is a local build, not
an official VODKA release, and the VODKA authors have nothing to do with it.

## Setup

You need your own dump of the game and an NVIDIA RTX card. In PowerShell:

```powershell
irm https://raw.githubusercontent.com/tomk134/vodka-fw/main/install.ps1 | iex
```

It asks for your game folder (the one with `game_scarlett_master.exe`) and then:

1. downloads VODKA v0.7.0 from `skuza-oss/vodka` and checks its SHA-256
2. runs VODKA's own `scripts\get-runtimes.ps1`, which fetches D3D12, DLSS, Ray Reconstruction, Streamline, FSR
   and SDL3 from their publishers and checks each
3. downloads the patched `vodka-fw.exe` and the settings from this repo's release and checks their SHA-256
4. copies `nvngx_latewarp.dll` from your own THE FINALS install if it finds one
5. writes `play.cmd`, `launch.ps1` and the settings

It installs into `%USERPROFILE%\Vodka-FW` (set `VODKA_FW_DIR` first to change that) and nothing system-wide.
No game files and no NVIDIA files are in this repo.

Start the game with `play.cmd`. `play.cmd -NoWarp` leaves Frame Warp out while frame generation runs;
`play.cmd -Stock` runs the unpatched VODKA v0.7.0; `play.cmd -Orbit 1` is described below.

### The Frame Warp DLL

Frame Warp needs NVIDIA's `nvngx_latewarp.dll`, which ships with THE FINALS (Steam) under
`Engine\Plugins\Runtime\Nvidia\StreamlineCore\Binaries\ThirdParty\Win64\`. The setup looks there. Without the
file everything else works and Frame Warp stays idle; put it in `Vodka-FW\dlss` later to turn it on.

### Settings it applies

DLSS Quality, Ray Reconstruction on, DLSS frame generation (4x on RTX 50, 2x on RTX 40, off on older cards),
Reflex boost, Frame Warp on, motion blur off. Change any of them in game with F10. If you already had VODKA
settings, a copy is kept beside them before these nine values are set.

## What the patch changes

Five changes to `crates/larp-gpu`, all in `patches/vodka-v0.7.0-framewarp-fg.patch` (applies to tag `v0.7.0`):

- **Distortion field for DLSS-G.** With Frame Warp and frame generation both on, VODKA warps the picture but
  hands DLSS-G the depth, motion vectors and camera of the unwarped frame. The patch tags Streamline's
  `kBufferTypeBidirectionalDistortionField` with the mapping between the rendered and the warped camera.
  `LARP_FRAME_WARP_FG_FIELD=0` turns it off.
- **Mirrored margin for the warp.** Along the edges the picture moves away from, the warp repeats the edge
  line, a strip of streaks a few pixels wide that frame generation then smears. The patch gives the warp a
  picture and depth with a mirrored margin (96 pixels a side) and keeps the middle of the result.
  `LARP_FRAME_WARP_EDGE_PAD=0` turns it off.
- **Turn-only warp in third person.** VODKA moves the eye around the character while the warp turns. That
  uncovers a strip beside the character and every other near thing, and NVIDIA's runtime does not fill what it
  uncovers: it leaves the old pixels there behind a dotted fade, which frame generation then smears. With
  `LARP_FRAME_WARP_ORBIT=0` (what `play.cmd` sets) the warp only turns the picture, so no pixel depends on its
  depth and nothing is uncovered inside the picture. The character then leans with a turn by at most the
  warp's angle. `play.cmd -Orbit 1` gives VODKA's own behaviour, values between blend the two.
- **No foretold up/down turn from the stick.** A stick pushed sideways is rarely level, and a third-person
  camera that levels itself does not follow what is left of it. The warp then pushed the whole picture up or
  down by a turn the game never made, which left a band at the top or the bottom of the screen with no
  picture (in a recording: the top 20 to 25 pixels in about 16% of the frames while the scene was not
  tilting). With `LARP_FRAME_WARP_PITCH=0` (what `play.cmd` sets) the warp makes no up/down turn foretold
  from the stick; left/right is warped as before and the mouse is not affected. `play.cmd -Pitch 1` gives
  VODKA's own behaviour.
- **The fixes are the defaults (build 5).** Warp under frame generation, `LARP_FRAME_WARP_ORBIT=0` and
  `LARP_FRAME_WARP_PITCH=0` are now what the build does with no variables set; the variables still override.
  Before, a launcher that never received `LARP_FRAME_WARP_WITH_FG=1` left the warp off under frame generation
  and F10 at "calibrating camera..." for good.

Build it yourself: check out VODKA `v0.7.0`, `git am` the patch, then build as VODKA's
`scripts/build-release.ps1` does.

## VODKA v0.7.2 (build 12 moved)

`patches/vodka-v0.7.2-framewarp.patch`: build 12 moved to VODKA tag `v0.7.2`, as one diff (`git apply`). Nothing
new in Frame Warp itself; only what v0.7.2 changed around it:

- `crates/larp-gpu/src/barriers.rs`: v0.7.2 queues a list's barriers and records them together
  (`LARP_COALESCE_LIST_BARRIERS`). The water outline fix ([skuza-oss/vodka#1596](https://github.com/skuza-oss/vodka/pull/1596),
  still not in VODKA) has to put its zeroing copy between the two halves of a barrier, so a call that has one
  flushes the queued barriers first and is recorded directly, as before. Its check reads `copies.get(at)`, since
  two v0.7.2 tests push a texture with no host copy.
- `crates/larp-gpu/src/dlssfg.rs`: this patch's distortion field path, plus v0.7.2's retirement of the Neural
  Rendering output (`shown.rest()`).
- `apps/larp/src/hooks.rs`: the shared camera hook next to v0.7.2's mip limits comment.
- Launcher: v0.7.2 moved `getFieldDimState` from `main.ts` to `render.ts`; `frame_warp_ahead` is added there.

Built with `scripts/build-release.ps1`'s settings for `vodka.exe` (fat LTO, one codegen unit,
`-C target-cpu=x86-64-v3`), build id `58cf71c1f247-fw-v0.7.2-20261214162014`. The unit tests of `larp-gpu`,
`larp-hle`, `larp-game` and `larp` pass, except `shader_output::incomplete_promoted_replacement_falls_back_to_translation`,
which fails the same way on unpatched `v0.7.2`. Played on one PC (Windows 11, truekeys v0.4.4 installed) and reported
running without problems; which Frame Warp settings were on there was not recorded. Not a release: the exe still needs building and attaching here, and the setup in
[vodka-reflex2-framewarp-public](https://github.com/tomk134/vodka-reflex2-framewarp-public) still installs build 12
on v0.7.1.

## Build 16: Whiskey v0.1.2

The current release, [`v0.7.1-fw16`](https://github.com/tomk134/vodka-fw/releases/tag/v0.7.1-fw16):
`whiskey-fw.exe` build 16 for [Whiskey](https://github.com/nerofrizzy/Whiskey) v0.1.2, with `vodka-fw.exe`
build 12 for VODKA v0.7.1 unchanged. Build 16 is build 11 moved to the Whiskey v0.1.2 source (which is on the
VODKA v0.7.1 foundation), plus an opt-in, experimental rain fix (`LARP_RAIN_FIX=1` with `LARP_WEATHER_FIX=1`,
the rain part of [skuza-oss/vodka#1652](https://github.com/skuza-oss/vodka/pull/1652); it does not bring
falling drops yet). **Build 16 builds clean and starts, but it has not been played through yet.**

Source: `patches/whiskey-v0.1.2-fw16.patch` (one diff for the Whiskey v0.1.2 source); the release also carries
the patched source as `whiskey-0.1.2-fw16-source.zip`.

## Build 12: VODKA v0.7.1

The release before it, [`v0.7.1-fw12`](https://github.com/tomk134/vodka-fw/releases/tag/v0.7.1-fw12):
`vodka-fw.exe` for VODKA v0.7.1. It is build 11 (below) moved to the v0.7.1 source, plus the fix from
[skuza-oss/vodka#1596](https://github.com/skuza-oss/vodka/pull/1596) for coloured outlines at water.
**It builds clean and its unit tests pass, but it has not been played yet.** The setup in
[vodka-reflex2-framewarp-public](https://github.com/tomk134/vodka-reflex2-framewarp-public) installs it on
VODKA v0.7.1.

VODKA v0.7.1 ships its own opt-in adaptation of build 4 of this patch (its `docs/frame-warp.md`). Build 12 keeps
this patch's Frame Warp whole in its place: draw ahead, steady pans, the truekeys option, 6x frame generation
and the F10 settings, with build 11's defaults.

Source: `patches/vodka-v0.7.1-framewarp.patch`, the whole change as one diff for VODKA tag `v0.7.1`
(`git apply`). Whiskey is unchanged and stays on build 11. The one-command setup at the top of this page still
installs VODKA v0.7.0 with build 5.

## Build 11: Frame Warp with truekeys (optional)

The release before it, [`v0.7.0-fw11`](https://github.com/tomk134/vodka-fw/releases/tag/v0.7.0-fw11):
`vodka-fw.exe` for VODKA v0.7.0 and `whiskey-fw.exe` for [Whiskey](https://github.com/nerofrizzy/Whiskey)
v0.1.1. It is build 10 plus one setting, **Frame Warp with truekeys (Experimental)** on the F10 Picture page
(`frame_warp_truekeys = on` under `[picture]` in `settings.ini`). It is off unless you turn it on, and with it
off nothing changes from build 10. `install.ps1` here still installs build 5; the setup in
[vodka-reflex2-framewarp-public](https://github.com/tomk134/vodka-reflex2-framewarp-public) installs build 11
for either one and asks about truekeys.

[truekeys](https://github.com/FiveNine/truekeys) is a separate keyboard and mouse mod. With it the host's own
mouse look is off (`Enabled = 0` in `bindings.ini`), so Frame Warp got no mouse counts and never warped for a
mouse. With the setting on:

- `crates/larp-hle/src/truekeys.rs` finds truekeys' message-only raw input window (class
  `TruekeysRawMouseInput`) in this process and wraps its window procedure. Each `WM_INPUT` is read here too
  (relative moves only, only while the game has the focus) and then passed on unchanged, so truekeys gets
  everything it got before. A process has one raw mouse registration, which is why this reads at truekeys'
  window and registers nothing of its own.
- Once a frame, where the shared camera is stored (`apps/larp/src/hooks.rs`), the counts are marked as taken
  with no scale given (`framewarp::mark_foreign_look`), so the mouse calibrators learn radians per count from
  the camera's own turns. truekeys' sensitivity settings need no copying and may change while playing.
- It says once in the log when the window is found, and warns once if it is not found after 1,800 frames or
  if the host's own mouse look is on as well.

**Tested:** unit tests and a simulation of the scale being learned and relearned; one session with truekeys
v0.4.4 on Whiskey on one PC (RTX 5070 Ti): truekeys' log and this build's log clean, the warp was created
after the first mouse turns, and of 677 turning frames with a lead 583 had it in the turn direction.
**Not tested:** the VODKA build started with truekeys, other truekeys versions, other PCs, Linux.

Source: `patches/vodka-v0.7.0-framewarp-truekeys.patch` (nine commits, for VODKA tag `v0.7.0`) and
`patches/whiskey-v0.1.1-framewarp-truekeys.patch` (four commits, for Whiskey's v0.1.1 `whiskey-source.zip`);
the release also carries the whole patched Whiskey source as `whiskey-0.1.1-fw11-source.zip`.

## Build 10: steady slow pans, VODKA and Whiskey

The release before it, [`v0.7.0-fw10`](https://github.com/tomk134/vodka-fw/releases/tag/v0.7.0-fw10):
`vodka-fw.exe` for VODKA v0.7.0 and `whiskey-fw.exe` for [Whiskey](https://github.com/nerofrizzy/Whiskey)
v0.1.1, built from the same changes. `install.ps1` here still installs build 5; the setup in
[vodka-reflex2-framewarp-public](https://github.com/tomk134/vodka-reflex2-framewarp-public) installs build 10
for either one, or put the exe over yours by hand (keep a copy).

**Reflex 2 Frame Warp is off in build 10 until you turn it on:** in the game press F10, and on the Picture page
set *Reflex 2 Frame Warp (Experimental)* to on (or `frame_warp = on` under `[picture]` in `settings.ini`).
That setup no longer turns it on for you unless you ask it to.

What changed from build 6, in `crates/larp-gpu/src/framewarp.rs`:

- **The stick is foretold from the title's own camera.** Each frame the camera's turn a second is measured
  (`cam_rate`: the observed turn over a smoothed frame time, followed with a time constant of 0.27 s under
  4 degrees a second down to 0.037 s from 40), and the turn foretold is that rate times how the stick is held
  now against its mean over the last frame, per axis (0 if let go or reversed, at most 1.25). The stick's two
  calibrators are gone: on a 12,800-frame log of build 6 they had no scale for 84 to 90% of slow and medium
  pan frames, because the title eases its stick camera and no fixed scale follows it.
- **The mouse's rate** (`mouse_rate`) is read over as many reports as make sixteen counts, back to 150 ms, and
  ends when nothing has come for three report intervals (12 ms at least). At the warp, more than eight counts
  since the frame are the turn itself; fewer blend into that rate over the even time, so a slow pan no longer
  steps by a count more or less each frame.
- **The even time** (the smoothed time from a frame's input to its warp) scales what is foretold with draw
  ahead and without; before it was only used with draw ahead.
- **Stops**: `take_back`, the most of a lead that is given up in a frame, is the camera's whole own step (it
  was 35% of the lead), and input that has stopped or reversed asks for all of it at once. The title's camera
  stops within a frame or two of the stick being let go, so a lead given up slowly was still there with the
  camera at rest and the picture slid back (simulated at 40 degrees a second: 0.17 to 0.25 degrees over 8 to
  10 frames; now none). In play it is shorter but not gone: where the title stops its camera dead within one
  frame, a lead of up to 1 degree still drains at 35% a frame over about seven frames with the camera at rest
  (42 such stops in a 110-second controller session). A lead under 0.001 degrees is none, so it cannot hold
  back a turn the other way.
- **A slow fade**: a foretold turn under 4 degrees a second fades out, to nothing under 1.
- **A calibrator's weight is eased** (the mouse's), so trust won and lost a frame at a time does not shake the lead.
- **Settings**: `frame_warp` is listed in F10 (it was settings.ini only), with `frame_warp_ahead` (off, 0.4,
  0.7, 1.0, 1.5, 2.0; `LARP_FRAME_WARP_AHEAD` wins) and the new `frame_warp_reach` (1.0 to 4.0 degrees, 1.9
  unless set; `LARP_FRAME_WARP_MAX_DEG` wins). Frame generation's choices go to 6x.

Simulated at 29 frames a second with frame times of 34 +- 3 ms and the warp 13 +- 4 ms after the input, the
lead's change from one frame to the next, as a share of the camera's own step:

| | build 6 | build 10 |
|---|---|---|
| Mouse, 0.8 degrees a second | 82% | 0% (faded out) |
| Mouse, 5 degrees a second | 10.2% | 0.6% |
| Mouse, 15 degrees a second | 4.3% | 0.6% |
| Mouse, 300 degrees a second | 0.0% | 0.0% |
| Stick, 3 / 12 / 60 degrees a second | off / 0.2% / 0.1% (with a perfect calibration, which play did not give it) | 2.5% / 1.1% / 0.2% |

**Not tested:** any other PC or card, Linux, long play (it had one short controller session on one PC).

Source: `patches/vodka-v0.7.0-framewarp-steady-experimental.patch` (seven commits, for VODKA tag `v0.7.0`) and
`patches/whiskey-v0.1.1-framewarp-steady-experimental.patch` (two commits, for Whiskey's v0.1.1
`whiskey-source.zip`); the release also carries the whole patched Whiskey source as
`whiskey-0.1.1-fw10-source.zip`. The launcher sources in the VODKA patch list the new settings; no launcher was built.

## Experimental: draw ahead (build 6)

A pre-release, [`v0.7.0-fw6-experimental`](https://github.com/tomk134/vodka-fw/releases/tag/v0.7.0-fw6-experimental):
build 5 plus **draw ahead**, on by default. `install.ps1` above still installs build 5. To try build 6, download
`vodka-fw.exe` from that release and put it over the one in `Vodka-FW` (keep a copy of the old one to go back).
The idea comes from chasm's [reflex2-framewarp-reshade](https://github.com/chasmlol/reflex2-framewarp-reshade).

### How it works

Frame Warp shifts the finished picture, just before it is shown, to where your newest camera input says the
camera is by now. It may only shift a little (about 0.7 degrees on foot in third person at some 37 real frames
a second), because a shift uncovers parts of the scene that were never drawn. In a fast turn the camera moves
several degrees while a frame is made, so the warp makes up only a small part of the delay.

Draw ahead works one step earlier:

1. **Before the game draws a frame**, the build takes how fast you are turning (mouse counts over the last
   8 to 40 ms, or the stick's position) and how long it will be until this frame is warped (measured, about
   12 to 17 ms here), and turns the camera the frame is drawn with that far ahead, times 0.7.
2. **Only the camera everything draws from is turned** (the game's shared camera, for the moment it is stored).
   The camera the game itself keeps, which the next frame starts from, is left alone, so nothing drifts and the
   character, the hair and the aim are all drawn from the same turned camera.
3. **The turn is capped at what the warp can shift.** If the guess was wrong (you let go of the stick), the warp
   can take the whole of it back, so the picture does not run past your input.
4. **The warp then makes up only what is left** between the frame as drawn and your newest input. Drawn ahead
   and warp add up, so the picture can lead the game's own camera by up to twice the warp's limit, and the
   drawn-ahead half is a real render: it uncovers nothing and smears nothing.
5. **The lead is built up and wound down gently.** It grows over about 50 ms and is taken back no faster than
   the camera itself is still moving, so starting, stopping and reversing a turn do not show as a jump.

### What it measured

Measured on one PC (Ryzen 7 9800X3D, RTX 5070 Ti, 2560x1440, DLSS Quality + Ray Reconstruction + 4x frame
generation, 36 to 41 real frames a second, third person), from the build's own per-frame log:

| | turning frames | one-frame jumps over 0.4 degrees | backward steps |
|---|---|---|---|
| Stick, on foot | 942 | 17 (1.8%) | 0 |
| Stick, in a car | 398 | 0 | 0 |
| Mouse | 166 | 8 (4.8%) | 0 |

The stick-on-foot row is from the build before the last one, which has the same stick code; the other rows are
from the released file. The biggest draw-ahead turn was 0.84 degrees. On recordings the hair and the character
stay attached through turns, and on the shooting range shots land on the reticle.

**Not tested:** any other PC or graphics card, first person, frame rates far from 37, Linux. The real
end-to-end delay was not measured (that needs a camera or NVIDIA LDAT), so "feels more direct" is all that
can be said for it. If the camera feels jerky or floaty, go back to build 5.

### Settings and source

Settings, as environment variables: `LARP_FRAME_WARP_AHEAD` (0 to 2, 0.7 unless set, **0 turns draw ahead
off**), `LARP_FRAME_WARP_AHEAD_REACH` (the cap, in warp limits, 0 to 4, 1 unless set; above 1 the picture can
run past the input) and `LARP_FRAME_WARP_AHEAD_ORBIT` (how much of the orbit around the character the turned
camera follows on foot, 0 to 1, 1 unless set).

The whole series (the five changes above plus draw ahead) is
`patches/vodka-v0.7.0-framewarp-draw-ahead-experimental.patch`, for tag `v0.7.0`. Draw ahead hooks the game at
`title+0xF51CB0` (the store of the shared camera at `title+0xA02CF40`), so it only runs on the game build VODKA
v0.7.0 knows; on any other nothing is drawn ahead.

## Licence

VODKA is GPL-3.0-or-later, and so are this patch and the build made from it. See `LICENSE`.
