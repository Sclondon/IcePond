# Ice Pond: notes for Claude

Read README.md first. Notes file (the user's words, history): the memory store's `ice-pond.md`.

## The user's ask (2026-12-19)

"Using fish and slips as a base for assets, lets expand to an ice skating concept / scene. We'll need ice skating
animations for the penguins, and jumps (axels etc), as well as backwards skating and smooth transitions. Liquid metal
has a whole roller skating style movement system so that might be of some help. I want it to feel like the mario
galaxy 2 ice skating. We'll need an ice shader as well so we can see things under the frozen pond. As well as snow
covered and decorated trees"

Then, the same day: "It should be on a planetoid like Mario galaxy". The flat pond was reworked onto a planet (no
flat copy kept).

Mario Galaxy is a FEEL reference only: no Nintendo names, art, characters or music.

On the arcade as **Waddle Waltz** (2026-12-19). The user's calls since, in their words:
- "The ice skating doesn't work at all it just starts glitching out" (bug, fixed; see below).
- "They shouldnt be wearing skates, when you walk on snow you should waddle walk not skate. There should be
  other cpu skater penguins, and it should be an online multiplayer io arena". Bare feet slide on ice; snow is a
  waddle walk (snow_idle / waddle / waddle_run clips, a hop for the jump); six CPU penguins (`SkaterBot`);
  an online drop-in arena, free skating together (`Arena`, see its decision below).
- "The jump should just be a single axel spin, you should have to time the triple jumps like mario to get a
  triple axel". Every ice jump is an axel; jump again within `chain_early` before / `chain_late` after touching
  down for a double, then a triple. Toe loop and salchow clips are retired (still in the model, unused).
- "They should be wearing earmuffs beanies or scarves but no sweaters". Pieces `scarf`, `beanie`,
  `beanie_bobble`, `earmuffs`, coloured per penguin (`Skater.look`, `random_look`); Fish & Slips' jumper,
  goggles and cape are left out of the build.
- "The camera should be zoomed out a little more and pointed more down": SkateCam 6.8 m back, 4.3 m up,
  aiming 0.3 m over the penguin (about 30 degrees down; was 25).
- "The decoration need to be properly on the trees ... Same with the fish ... The ice needs to be more blue
  tinted or have variable fogginess ... proper trails in the ice that persist for a while ... skating particles
  need to spawn actually when they put their feet down ... shouldn't just be a simple square emitter".

## Bug: "it just starts glitching out" (fixed 2026-12-19)

Cause: tree bumping flattened the gap to each tree onto the skater's ground plane and nothing else, so a tree on
the far side of the planet, straight through it, counted as touching. Two far-side trees sit exactly opposite
spots in the pond (one about 6 m from the start), making invisible walls there; hitting one at speed knocked the
penguin over, and the push-out overshot (moving the skater moves where the far tree appears, twice as far), so
it was flung back and forth a metre every frame. Fix: trees more than 3 m off the skater's ground plane are
skipped (`_bump_obstacles`). Found with `tests/drive_log.gd` (scripted stick and buttons, per-frame position,
up, facing, mode; flags NaNs, jumps, flips). Also seen: the small pond is left in a few seconds and the old snow
drag (2.4 m/s^2) nearly cancelled pushes, a crawl in spurts; snow is now walking instead.

## State (2026-12-19): first shaping pass

Being shaped by the user: no test lists yet (their rule). Each change: see it load, look at one picture, record.

Claude's picks, not the user's: the name "Ice Pond" (placeholder), the planet's size (22 m radius), the pond's
shape and size (reaches ~53 degrees from the pole), the scarf as the only clothing, every speed and turn number,
the controls (four buttons; which jump comes from which button state), skating on snow allowed but slow, trees
knocking you over above 3.5 m/s, the evening sun with a cool fill and a starry violet sky, the frozen things
(perch, trout, minnows, weed, stones, branch, a red mitten).

### Tests owed (run once the layout is set)

- Play every move by hand in a window: strides, carves both ways, turn-arounds both ways, both stops, all three
  jumps, the spin held and tapped, the fall against a tree and getting up; watch for pops between clips.
- Pose sheets of every clip from four sides (only 11 key poses looked at so far); check the spin's raised foot and
  the air poses for clipping close up.
- The camera going right round the planet (over the far pole), and in landscape and desktop sizes.
- Touch: real fingers or sent touches in a window at 390x844 and 720x1170: stick plus a held button together.
- Trails in the ice on the web build (Compatibility on WebGL: the never-cleared SubViewport must keep its
  contents there too) and over a long session with seven penguins.
- The waddle and the snow/ice change seen in motion; the jump chain timing by hand (is 0.15 s / 0.22 s fair?);
  CPU penguins over a few minutes (stuck spots, piling up at the edge).
- Frame rate on a phone with seven penguins (each a skinned mesh, AnimationTree and 5 small emitters).
- Frame rate on a phone (trees with ornaments and bulbs are 6-11k triangles each, 16 trees), web build and the
  shader compile count in a browser (ice, snow, sky, cel, ornaments x2, lights).
- moves_probe.gd's stop check read 0 degrees in the first run: the stop most likely never started (too slow after
  the axel); recheck with a proper set-up.

### Rough

- Bubbles near the camera look like big white dots.
- The fish are simple stylised shapes. The trees' bulbs don't glow much.
- The spin's exit turn is shorter than the clip's (the fade eats its fast first frames); harmless, the facing after
  a spin is free anyway.

## Decisions

### Decision: skating on a planetoid (Claude's pick, after the user's "on a planetoid like Mario galaxy")
- What: `Skater` is a plain Node3D, not a physics body. Up is always away from the planet's centre. It keeps its
  facing and velocity in the tangent plane and carries them over the curve each step by the rotation from the old
  up to the new one (parallel transport), re-orthonormalising; no `look_at`. Height comes from a ray toward the
  centre against trimesh collision of the ground, banks and ice; jumps are a separate height and rise speed with
  gravity 22 m/s^2 toward the centre. Trees are circles it is pushed out of.
- Why: the surface is a known sphere with small bumps, so a ray and our own integration are exact and cheap, and
  skating needs its own velocity rules (grip, pushes) that a CharacterBody's slide would fight.
- Best practice followed: compute gravity direction per frame from the planet centre, set up from it, rotate the
  current basis rather than rebuild it with look_at, and jump against gravity (Godot forum threads on planet
  movement; Ivorforce's Godot4-Custom-Gravity).
- Alternatives: CharacterBody3D with `up_direction` set each frame and `move_and_slide` (worth it if the planet
  gets walls, ledges or other bodies); Area3D point gravity with a RigidBody (wobbly for a character).
- Camera (`SkateCam`): behind the velocity, its up eased toward the skater's up (so going over the curve rolls
  the view smoothly), held still during spins.

### Decision: skating clips (Claude's pick; the user's rule "Characters are animated in Blender")
- What: 27 clips keyframed in Blender by `tools/build_skater.py` on Fish & Slips' gentoo rig (copied blend, no
  changes to its rig): idle, glide, stride, carve_l/r, back_glide, back_stride (C-cuts), back_carve_l/r,
  turn_fb/bf, stop, stop_back (hockey stops), takeoff/air/land for axel, toe loop and salchow, spin_in/spin/
  spin_out, fall, get_up. Played by an AnimationTree: a Transition node (0.12 s cross-fades) over two blend trees
  (forward: idle / lean BlendSpace1D / stride with time scale; backward the same) and the one-shot clips.
- Whole-body turns (turn-arounds 180, stops 90, axel 540, toe loop and salchow 360, spins) are on the root bone and
  read as ROOT MOTION (`root_motion_track`), so the facing after any move is exactly what the clip did. Turning clips
  hold still over their first and last frames so a cross-fade never eats part of a turn. Checked with
  `tests/root_motion_probe.gd`: 180.1, 89.5, 539.6, 359.4 degrees.
- Code adds only what reacts live: a 10 degree body roll into carves, how much it strides, the lean blend, stride
  speed.
- No skates (the user's call, 2026-12-19): bare feet slide on the ice. The skated model is retired to
  `models/penguin/retired/` and `blend/retired/`. The model's origin is 0.700 m above the soles.
- Checks in the build (`--check`): flipper points inside the torso per clip (rest has 13 at the shoulder join; the
  air pose was 24, widened to 9), blades never below the ice, skates' inside-out faces 0.
- Best practice: root motion for authored turns (Godot AnimationMixer docs), state blending with cross-fades and
  blend spaces for locomotion.
- Alternatives: rotating the body in code (rejected: the user wants Blender-authored motion), a state machine node
  with transitions (more set-up for the same result).

### Decision: the ice (Claude's pick)
- What: the ice is a thin transparent shell (`ice_surface` in pond.glb) over real models of the bed and the frozen
  things. One shader (`shaders/ice.gdshader`) draws the shell: tint, transparency that rises at glancing angles,
  a warm/cool sheen, and markings painted ONCE into `textures/ice/ice_marks.png` (R cracks, G bubbles, B frost at
  the edge, A powder) read at three depths along the view ray (parallax layers) so bubbles hang just under the
  surface and cracks sit deeper. On the sphere, depths go along the planet's normal and reads go through the pond's
  own map (`Planet.ice_uv`). Skate scratches: a 512x512 L8 image the blades draw into, uploaded every 3 frames.
- Why: real geometry under the ice gives true depth and parallax for free; layered parallax is the usual cheap ice
  interior (Unity's production ice sample, several UE breakdowns); colour and markings are in a texture, the shader
  only does what must be live (the user's rule).
- Alternatives: screen-texture refraction (blurring needs taps in Compatibility, more cost), planar reflections (a
  second camera, too costly for phones), parallax occlusion mapping (more reads).

### Decision: trails in the ice (Claude's pick, after the user's "proper trails ... that persist for a while")
- What: `IceTrails`, a 1024x1024 2D SubViewport in the pond's own map (`Planet.ice_uv`, ~4 cm a pixel) that is
  never cleared. Each frame it draws only the new pieces of line under every foot that is down on the ice
  (additive), and every 0.25 s a full-screen subtract of 1/255 dims everything, so lines stay crisp, then fade
  linearly (a normal stride line lasts ~30 s, a hockey stop longer). The ice shader reads it as `scratches`.
  Feet are "down" from the foot bones' height in the clip playing (`Skater._feet_step`), so strides, C-cuts,
  spin circles and landings all draw what the feet really do, for every penguin (each its own pair of ids).
- Why: the usual cheap way to persist marks over a big surface is a render texture the surface samples (snow
  and grass trail techniques); decal ribbons cost a draw per trail and pile up. GPU fade costs one canvas pass;
  the old CPU image (512, never faded, re-uploaded every 3 frames) is gone.
- Alternatives: a ping-pong decay shader (needs two targets), per-penguin trail meshes.

### Decision: ice shavings (Claude's pick, after the user's "spawn actually when they put their feet down")
- Each penguin has 5 one-shot CPUParticles3D burst emitters used in turn. A burst goes off where a foot comes
  down (pushing stride on ice: off the side and behind; a small snow puff when waddling), every 0.07 s from
  each foot in a hockey stop, and a ring from both feet on landing. Flakes are soft round sprites (a radial
  GradientTexture2D), shrinking and fading, falling toward the planet. Standard material, no new shader.

### Decision: walking on snow (Claude's pick of how, the user's call that snow is walking)
- Off the ice the penguin waddles: speed straight from the stick (1.6 m/s walk, 3 m/s run), no glide; ice speed
  dies at 7 m/s^2; it turns to face where it walks. Overlap at the edge (onto ice past 0.3 m in, onto snow
  past 0.05 m out) so it doesn't flicker; the snow/ice change blends over 0.3 s, moves over 0.12 s. On snow the
  jump is a hop (steerable) and spins, turn-arounds and stops are off.

### Decision: CPU penguins (Claude's pick)
- `SkaterBot` (RefCounted) is a head for an ordinary `Skater`: it returns stick and buttons each step, the same
  as the player's. It wanders to points (mostly on the pond, 1 in 5 out on the snow), steers away from trees and
  other penguins near where it's heading, and every few seconds does an axel (sometimes chained to a double or
  triple by pressing on landing), a turn-around to skate backward a while, a held spin, or a stop. Penguins push
  apart when closer than 0.8 m (`main._separate`). Six by default (`--bots=N`).

### Decision: the online arena (the user's call: "it should be an online multiplayer io arena"; Claude's how)
- What: one shared pond on the Scareathon server, `/waddle-waltz/ws` (scareathon-v3 `server/waddleWaltz/arena.js`
  + `server/routes/waddleWaltz.js`, a lean copy of Liquid Metal's arena). Opening the game drops you straight in:
  no lobby, no name entry; the fullest room with a place (12 players), a new one when all are full. **Free
  skating only: no goal, no score, no rounds** (a goal is for the user to name). CPU penguins make each room up
  to 7; the room's host (the game in longest) runs them, the next one takes over if it leaves.
- How: each game is the authority for its own penguin (it plays it exactly as offline, no prediction or
  rollback needed since nothing is contested) and sends 15 states a second (`Skater.net_state`, 26 bytes:
  position, facing, velocity, height, mode, clip, steer, stride, flags); the server relays them as they are and
  checks each game only speaks for its own penguins. Everyone else is a puppet (`Skater.puppet_step`): drawn
  0.12 s behind the newest state, between the two states either side (snapshot interpolation), carried on by
  its speed for up to 0.25 s if states stop; it plays the same AnimationTree from the clip number, and its feet
  draw trails and throw shavings here like a local penguin. Penguins push apart; only this game's give way to
  puppets. Clothes travel as palette numbers in `join` (`Skater.look_to_net`); each visit picks a random look.
- Offline (no server, it drops, `--offline` / `?offline`, or any test script without `--server`): this game's
  own six CPU penguins, as before. `--server=<url>` / `?server=` points at another server.
- Best practice: entity interpolation for remote players at a fixed delay behind the newest snapshot
  (Gabriel Gambetta's "Fast-Paced Multiplayer", Valve's Source networking), client authority for cosmetic,
  uncontested movement (common in social .io and hangout games); WebSocket because browsers can't do UDP.
- Alternatives: server-authoritative simulation with client prediction (needed only once players can affect
  each other in ways worth cheating); WebRTC data channels (needs signalling and TURN).
- Test: `sh tools/arena_net_test.sh <scareathon-v3>/server` (two headless copies on `tools/dev_relay.mjs`: 10 PASS).

### Decision: planet, pond and props in one Blender build (Claude's pick, the pond fork)
- `tools/build_pond.py`: the planet's ground (whole sphere, no edge), the pond basin, the ice shell, low rideable
  snowbanks, rim rocks and the frozen props, all with vertex colours. Its outline formula is the same as
  `Planet.pond_angle`. Stylised fish built new rather than GameCommon's cutthroat trout (its own shader and a
  realistic look would clash with the cel penguin). Superseded 2026-12-19 by the user ("Same with the fish we
  have assets for that"): real fish assets under the ice (`PondFish`).

### Decision: the ice's colour and cloudiness (the user's call, Claude's how)
- More blue, and patches: `textures/ice/ice_fog.png` (painted once by `tools/make_ice_textures.gd`) says how
  milky the ice is across the pond; clear patches are a deep see-through blue, cloudy ones milky and near solid.
  Same shader, one more texture read.

### Decision: trees on GameCommon's generator (the user's call, 2026-12-19: "we have a tree generator")
- Needles from GameCommon's PineTree (installed as `scripts/pine_tree.gd`), 6-8 drooping tiers; thick rounded
  snow caps and a mound modelled in Blender to fit each tree's own boughs (drawn with the ground's snow shader);
  lights swagged across the bough tips, ornaments hanging under them, a star. ~12-20k triangles a tree, 5-9k for
  the low twins. Not GameCommon's ChristmasTree (its fir has 16 thin rings, no tiers). Obstacle radii unchanged.
  The old low-poly trees below are retired.
- Fish: GameCommon's baked pond fish (perch, cutthroat trout, pike, walleye, carp, two koi), frozen still under
  the ice, standard material with their painted textures (no swim shader); ~28k triangles for all 11.

### Decision: trees (Claude's pick, the trees fork; retired 2026-12-19)
- Blender-built stacked tiers of drooping scalloped bough skirts with separate closed snow caps, vertex colours,
  standard material, a low twin each. Decorations reuse GameCommon's ornaments and Christmas lights (installed into
  this project), low models, no bulb wire, no real lights. Not GameCommon's ChristmasTree (code-built PineTree
  fronds; the brief asked for Blender), never LeafyTree.

## GameCommon candidates (not moved yet)

- The skating controller + AnimationTree layout (planet or flat), the planet follow camera, the ice shader with its
  texture painter, the decorated snowy trees. Also: a wire-step setting for christmas-lights (its wire costs ~6k
  triangles a tree).

## Conventions and traps

- Penguin assets copied from Fish & Slips: never edit, commit or rebuild anything in `../new-game-project`.
- Bones are found by name. The model faces Blender +Y = Godot -Z.
- `CPUParticles3D` has no `amount_ratio` (GPUParticles only).
- A var and a func with the same name is a parse error that hides behind "Could not parse global class".
