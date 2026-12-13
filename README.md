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

## Licence

VODKA is GPL-3.0-or-later, and so are this patch and the build made from it. See `LICENSE`.
