# Waddle Waltz (repo and folder: IcePond / ice-pond)

A penguin ice skating on a little frozen planet in space (ice all over, snow islands with trees), after the feel of Mario Galaxy 2's
skating (gliding momentum, wide carves, gentle push strides, spins and jumps; our own game, art and sound).
Sister project of Fish & Slips (`../new-game-project`): the penguin, its rig, its cel shader and its textures are
copied from there. Godot 4.7+ (runs on 4.8), GL Compatibility, Jolt, phone first (portrait). On the arcade as
"Waddle Waltz" (open, featured; the leaderboard is the best single combo): github.com/Sclondon/IcePond, served at sclondon.github.io/IcePond/build/.
Web build: `"$G" --headless --path . --export-release "Web" build/index.html`, commit `build/`, push, bump the cart's `?v=`.

## Play

`Play_Ice_Pond.bat`, or `godot --path . res://scenes/main.tscn`.

| On screen | Keys | Pad | What |
| --- | --- | --- | --- |
| stick (left half, wherever the thumb lands) | WASD / arrows | left stick | skate that way; holding it pushes strides, steering carves |
| big button (an up arrow) | Space | A | jump: an axel; press again right as it lands for a double, then a triple. On snow, a hop |
| spiral | E or Q | X or Y | tap: spin attack, coming out turned round (forward <-> backward); hold: spin on the spot, braking to a stop, until let go |
| an X | Shift | B | hockey stop |
| a down arrow | C or Ctrl | right shoulder | belly slide: dive onto the belly (in the air: land into one); again or jump to pop up |

The stick steers in every move (in the air, the spin attack, stops) except a held spin, which stops you on the spot.

On the snow the penguin waddles (walks at the stick's pace); back on the ice it slides again. Hitting a tree fast
knocks it over.

Tricks make a combo (the number at the top): every trick refills a timer round it; different tricks raise the
multiplier, repeats add less; when the timer runs out the combo banks (points x multiplier), and a fall loses it.
The best single combo is kept on the device (the star, top right) and sent to the arcade's leaderboard.

Sleds stand about the planets: jump right by one to sit in it. The first on drives (stick: push along and steer;
jump: hop; spin: spin it round; belly: bail out); others ride behind (jump or belly to get off).

Three more planetoids hang round the home one: skate onto a gold star to be flung to another. Slalom gates light up
as you pass between them; rings float at the heights a single, double or triple axel reaches.

Online: opening the game drops you onto a shared pond with everyone else playing (free skating together), with
CPU penguins filling the room. Offline, or if the server can't be reached, six CPU penguins skate with you
(`--bots=N` to change). `--offline` / `?offline` skips the server; `--server=<url>` / `?server=` picks another.
Two copies on a local server: `sh tools/arena_net_test.sh <scareathon-v3>/server`.

## What's in it

- `scenes/main.tscn` + `scripts/main.gd`: builds the scene in code: space sky, sun and fill light, the planet
  (`models/pond/pond.glb`) with the snow and ice materials and trimesh collision, 16 decorated trees, the fish
  under the ice (`scripts/pond_fish.gd`), the player and CPU penguins, the camera, falling snow, the on-screen
  controls, and the trails in the ice (`scripts/ice_trails.gd`).
- `scripts/skater.gd` (`Skater`): the skating and waddling controller on the sphere, its clothes and its ice
  shavings. `scripts/skater_bot.gd` (`SkaterBot`) drives a CPU penguin. `scripts/skater_anim.gd` builds the
  AnimationTree. `scripts/skate_cam.gd` the follow camera. `scripts/touch_controls.gd`, `scripts/controls.gd`
  the controls. `scripts/planet.gd` the planet's size, its snow islands and the ice texture map (octahedral, whole sphere).
- `scripts/worlds.gd` (`Worlds`): the bodies (home and three planetoids) and the ridges' ramps. `scripts/galaxy.gd`
  (`Galaxy`): the planetoids (`tools/build_planetoids.py` -> `models/planets/planetoids.glb`) and the launch stars.
  `scripts/course.gd` (`Course`): slalom gates and rings (`models/props/course.glb`, `shaders/flag.gdshader`).
  `scripts/spin_fx.gd` (`SpinFx`): the spin attack's and jumps' effects. `scripts/judges.gd`, `scripts/ice_crystals.gd`.
  `scripts/combo.gd` (`Combo`): the combo, its readout and the best combo. `scripts/sleds.gd` (`Sleds`): the sleds
  (`tools/build_props.py` -> `models/props/sled.glb`). `tests/batch4_look.gd`: belly slide, sled and combo runs.
- `shaders/ice.gdshader` (the ice), `shaders/snow.gdshader` (snow, triplanar copy of Fish & Slips'),
  `shaders/space_sky.gdshader`, `shaders/penguin_cel.gdshader` (Fish & Slips', unchanged), `shaders/flag.gdshader`
  (the slalom pennants). With the trees'
  GameCommon ornaments and lights that is the whole shader list.
- Models (all Blender, editable `.blend` in `blend/`):
  - `tools/build_skater.py` -> `models/penguin/penguin_skater.glb`: the gentoo (bare feet), its clips (skating,
    waddling, axels single to triple), and the scarf, beanies and earmuffs.
    `tools/look_skater.py` renders a sheet of key poses from four sides.
  - `tools/build_pond.py` -> `models/pond/pond.glb`: planet: ice shell, bed, snow islands, rocks, patches of frozen things.
    `tools/pond_look.gd` checks and pictures it.
  - Trees: `scripts/decorated_tree.gd` (`DecoratedTree`) grows needles with GameCommon's PineTree and adds
    Blender snow caps and a mound (`tools/export_tree_fronds.gd` -> `pine_fronds.json` -> `tools/build_trees.py`
    -> `models/trees/snow_[abc].glb`), GameCommon ornaments, lights and a star. `tests/tree_look.gd`.
  - Fish: GameCommon's baked pond fish in `models/fish/` (`SOURCES.txt`).
- `scripts/space_sky.gd` (`SpaceSky`) + `shaders/space_sky.gdshader`: the sky: aurora, Christmas constellations,
  three moons (`tools/make_moon_textures.gd` paints `textures/sky/moons.png`), comets now and then.
  `tests/sky_look.gd` pictures it.
- `tools/make_ice_textures.gd` paints `textures/ice/ice_marks.png` (cracks, bubbles, frost, powder),
  `ice_fog.png` (clear and cloudy patches) and `noise.png`.
- `tests/drive_log.gd` drives the player with scripted input and logs every frame (NaNs, jumps, flips);
  `tests/ice_look.gd` pictures the pond from above with its trails.

## Commands

```sh
G="/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
"$G" --headless --path . --import
"$G" --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tests/moves_probe.gd     # each move's facing
"$G" --headless --path . --audio-driver Dummy -s res://tests/root_motion_probe.gd             # clips' root turns
"$G" --path . --audio-driver Dummy --position 400,1500 --resolution 450x800 res://scenes/main.tscn -- --demo --shot=out.png --frames=300
"/c/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b blend/penguin_gentoo_source.blend --python tools/build_skater.py -- --check
```

`--demo` steers the penguin by itself; `--shot=<png> --frames=<n>` saves a picture and quits.
