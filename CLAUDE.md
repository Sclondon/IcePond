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
- "The jump doesn't come late or anything, i mean you cant control him in the air or anything" and "The spin
  trick and turnaround buttons similarly disable your controls": no move takes the stick away (see "Decision: the
  stick works in every move").
- "There should just be one spin button, tapping it turns you around, and holding it does the spin". The turn
  key Q / pad Y now press spin too; the "turn" action is gone.
- "The jump icon should just be an arrow and the brake an x".
- "Seems like you didnt take the skate animation mechanics from liquid metal, tuning the skate animation to your
  speed and turns?" (see "Decision: the skating pose follows speed and turns").
- "The snow particles also move and turn with your character instead of being in world space": the falling
  snow was in the skater's own space; now world space, its box follows without turning, gravity to the centre.
  Shavings carry some of the penguin's speed.
- "they shouldnt be able to wear ear muffs and beanies at the same time" (enforced in `Skater._dress`, so
  network looks too) and "some should be wearing nothing" (a quarter bare: Claude's pick of the share).
- "we should have all penguin types, and the scarves need cloth physics so that react and flap in the wind while
  skating" (see "Decision: every kind of penguin, and cloth on the scarf and bobble").
- "How come he just always plays the skate animation at the same rate? Did you implement the liquid metal
  mechanics like I asked?" (see "Decision: the skating pose follows speed and turns").
- "the spin attack only happens when you hold when its supposed to be on tap", then "No, tap is both spin attack
  and reverse direction" and "Holding spin should stop your movement" (see "One spin button").
- "The spin attack effects look lame and also cause a hitch in the frame rate", "the crystals dont properly
  sort", "when you jump he faces the same direction every time before spinning when he should just do it from
  where hes facing", "the timing needs to be more natural and fluid with an apex with effects rather than
  robotic" (see "Decision: the spin attack's and jumps' effects, opaque crystals").
- "The score cards they hold up are too small, should just be square panels they hold over their head with
  both hands" (see the judges, below).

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
the controls (three buttons; which jump comes from which button state), skating on snow allowed but slow, trees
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
- Whole-body turns (turn-arounds 180, stops 90, axels 360/720/1080, toe loop and salchow 360, spins) are on the root bone and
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

### Decision: ice all over, snow islands (the user's call, 2026-12-19: "Theres too much snow most of the planet should be ice"; Claude's how)
- What: the ice is the whole sphere (91% of the surface); snow is 14 islands (`Planet.ISLANDS`, shared with
  `tools/build_pond.py` and the texture painter): 8 carry the 16 trees (3,3,2,2,2,2,1,1), 6 are bare drifts. Each
  island is a low dome of snow (0.3 m at the edge, ~0.5 m in the middle) whose edge tucks 6 cm under the ice, so the
  ice runs right up to it. Under the ice a bed 0.7-1.7 m down in the open, shoaling to 0.18 m by the islands.
  `Planet.inside_pond(p)` keeps its name (skater.gd uses it) but now means metres to the nearest island's edge,
  positive on ice. The one-pond planet is retired: `tools/retired/build_pond_one_pond.py`,
  `models/pond/retired/pond_one_pond.glb`, `blend/retired/pond_one_pond.blend`; the snowbanks went with it.
- Frozen things in 22 compact patches across the open ice (weed, stones, leaves: `frozen_life_<k>`,
  `frozen_stones_<k>`), the branch and the mitten near the start; ~31 fish in small groups (`PondFish`, seeded,
  4.5 m or more out from islands). CPU penguins pick targets 6-20 m on from wherever they are (1 in 5 on a
  snow island), so they wander the whole planet; they start round the player.
- Phone cost: the ice shader now covers most of the screen, but its map lost five acos/atan pairs per pixel
  (octahedral is a few abs and a divide), so a pixel is cheaper than before. The frozen patches and fish are not
  drawn past 20 m from the camera, the trees past 32 m (`visibility_range_end`; the planet's curve hides them
  anyway), so only the near side's things draw. Triangles: ice 20k, bed 5k, islands 12k, rocks 4.5k, frozen 27k
  in all (a few k drawn at once). Textures: ice_marks 2048 RGBA (16 MB), trails target 2048 RGBA (16 MB), fog
  1024 L8.
- Alternatives: cutting the ice shell out under the islands (saves little: opaque snow hides it by depth),
  one big frozen-things object (never culled), trees' low twins chosen by distance (two copies of every tree).

### Decision: the stick works in every move (the user's calls above; Claude's how)
- What: during takeoff, air, landing, turn-arounds, spins and hockey stops the stick pushes the velocity toward
  where it points (`Skater._drift`): air and landings `air_accel` 4 m/s^2 (up to `air_speed` 4.5 m/s, or the
  speed it had), turn-arounds `turn_accel` 9, spins and stops `spin_accel` 4 (a stop's slide is only steered,
  never sped up). The facing turns with the path, on top of whatever turn the clip's root motion is doing, so a
  jump lands and a turn-around ends facing the new way. Takeoff timing is unchanged (the user: the jump wasn't
  late). Turn-arounds play 1.6x (`turn_rate`, ~0.4 s). Only the fall and getting up lock the stick.
- One spin button (the user, 2026-12-19: "No, tap is both spin attack and reverse direction" and "Holding spin
  should stop your movement"): a press is the spin attack at once; let go, it spins out facing the other way
  (forward <-> backward, still going the same way: the spin-out eases round to it), so it is also the turn
  round. Held, it carries on spinning on the spot, braking to a stop (`spin_brake` 7 m/s^2, spraying ice; the
  stick does not move it), and spins out (turned round) on release. While the attack cools down a press gives
  the plain spin. The turn-around clips (turn_fb, turn_bf) are no longer played (kept in the model).
- Checked with `tests/jump_probe.gd` (each move with the stick held to one side, then let go): single axel
  bends 73 degrees, double 170, turn-around 43, spin 71, stop 136 against 90; let go, 0.
- Like Mario's air control: weaker than on the ground, can curve and slow but not reverse at once.

### Decision: the skating pose follows speed and turns (the user's call: like Liquid Metal; Claude's how)
- From Liquid Metal (`LiquidMetal/scripts/mercury_model.gd`, `art/build_mercury.py`): "pump, then hold the
  glide": quick strides while slow, long held ones at speed (its `hold` / `PUMP_RATE`); a deep speed-skater
  crouch with the weight swung over the gliding foot and arms swinging back (its `run` clip); lean into turns;
  every input eased (its `move_toward` / `exp` smoothing). Liquid Metal poses much in code; here, by the user's
  rule, all of it is Blender clips blended by the tree, with code feeding parameters only.
- Clips added: `stride_fast` (long pushes far out, deep crouch, flippers swinging behind; same 24-frame timing as
  `stride` so they blend in step), `tuck`, `tuck_l`, `tuck_r` (the tucked glide near top speed).
- Tree: coasting is a BlendSpace2D, lean x (carve_l/glide/carve_r) by tuck y (tuck_l/tuck/tuck_r); striding a
  BlendSpace1D stride -> stride_fast by speed, played at `stride_rate()` (below). Backward the same on the back
  clips. The push pulses in code run on the same phase as the clip (both advanced by the same rate, reset when
  the state starts), so the pushes land with the feet; a quicker pump pushes harder.
- The stride rate, mirroring Liquid Metal's `mercury_model.gd` exactly in kind (its PUMP_RATE, HOLD_SLOW,
  HOLD_FAST, LUNGE_WINDOW): there the run clip plays at a quick pump rate between lunges, and round each lunge
  (a window -0.03..+0.06 s) it is crawled through so the lunge is held `hold` seconds, 0.06 s from a standstill
  up to 0.9 s at top speed; the pump is faster from a standstill (effort) and in turns, and in a turn it stops
  dead on the inside leg's lunge till the turn ends. Here: the pump plays at `pump_slow` 1.0 to `pump_fast` 2.2
  x the clip by speed (x1.3 in a full turn), each push's end (0.4 and 0.9 of the clip, the leg out behind,
  gliding on the other) is held `hold_slow` 0.04 s to `hold_fast` 0.8 s by speed, and steering hard it holds
  the push into the turn. Let go of the stick, or above `cruise` 0.9 of top speed (till under `push_again`
  0.78), it stops pushing (stride fades out in 0.4 s) and coasts in the glide / tuck pose. What was wrong before
  (the user, 2026-12-19: "How come he just always plays the skate animation at the same rate? Did you implement
  the liquid metal mechanics like I asked?"): the clip played at one even rate that only went from 1.4 down to
  0.75 with speed, and with no held glide it read as one constant rate in play.
  `tests/stride_log.gd` prints speed, stride, the rate and lean through push, cruise, let go, turn, backward.
- The run-up (the user, 2026-12-20: "He doesn't have the run startup to get up to speed like in liquid metal like
  I asked"; the pump above went the wrong way round, 1.0x at slow speed): Liquid Metal's effort term
  (`player.gd`: effort = 1 - speed / run speed; `mercury_model.gd`: rate x (1 + effort x 2.5), holds shortened by
  effort, arms pumping hard till full speed). Here `Skater.effort()` is 1 from a standstill and 0 at
  `effort_until` 0.7 of top speed (forward or backward); the stride plays x (1 + `dig_rate` 2 x effort), its
  holds shortened, each push x (1 + `dig_push` 0.6 x effort); and the stride blend space reaches down to the
  Blender run-up clips (`stride_dig`: leaning well forward, toes turned out, quick short digs, the flippers
  pumping hard against the legs; `back_dig`: quick C-cut digs), blended by effort (eased) into the stride, then the
  long held glides. Every start from slow gets it (a standstill, after a fall, a slow landing, the held-spin
  stop, backward), CPU penguins too, since it comes from speed alone. `tests/stride_log.gd` prints effort.
- Skating backward (the user, 2026-12-20: "His backwards skating animation is either broken or just so bad it
  doesn't even look like hes skating"). Checked in play first: not broken. The backward tree was entered (state
  `back`, b_push 1, facing against the travel, no root motion fighting it), but the clips stood almost upright
  with tiny foot moves hidden by the body. Reworked from how backward skating is taught (hockey and figure
  skating guides: knees bent and sat low, chest up, looking back over a shoulder, C-cuts carved out in front of
  the body heel out and toe in, more teardrop than C, the heel back under the body, the glide foot under the
  weight, arms out; crossovers in turns, outside foot over in front, inside foot pushing out under): `back_glide`,
  `back_stride` (big C-cuts, the body swaying over the glide foot), `back_carve_l/r`, new `back_cross_l/r`
  (backward crossovers) and `back_dig` (the backward run-up). The backward pushes are a BlendSpace2D: x the
  crossovers by how hard it turns (from a lean of 0.3), y the run-up digs by effort. The same pump, hold and effort
  rules as forward; backward holds are half as long (C-cuts keep a steadier rhythm).
- Lean comes from the turn's sideways pull, turn rate x speed (`lean_pull` 7 m/s^2 = full carve), not the stick;
  the code's extra body roll the same. Tuck by speed from `tuck_from` 5 m/s. All eased (exp, 2.5-8 a second).
- Waddle: the clips' own walking speeds are 0.66 and 1.20 m/s (longer steps, quicker cycles: 16 and 12 frames);
  `w_rate` plays them at real speed / clip speed so the standing foot keeps pace with the ground (measured slide
  0.23 m/s at 1 m/s, was ~1.3). Walking speeds lowered to 1.1 / 2.0 m/s (Claude's pick: penguin legs can't
  plant faster without a frantic cadence).
- Checked with `tests/anim_probe.gd` and a pose sheet of the new clips (`tools/look_skater.py`).

### Decision: every kind of penguin, and cloth on the scarf and bobble (the user's calls; Claude's how)
- The user (2026-12-19): "we should have all penguin types, and the scarves need cloth physics so that react
  and flap in the wind while skating".
- Kinds: Fish & Slips' nine (gentoo, adelie, chinstrap, emperor, king, little blue, macaroni, magellanic, royal).
  Each kind's own body, rig and fitted clothes (its `tools/penguin_<kind>.blend`, copied to
  `blend/species/penguin_<kind>_source.blend`) gets the same 43 clips from `tools/build_skater.py --kind=<kind>`:
  the poses are worked out from each rig's own bones, so feet stay on the ice on the tiny and the tall ones
  (checked per clip by `--check`; every kind's soles are 0.700 m under its origin). Output
  `models/penguin/penguin_skater_<kind>.glb` (the gentoo keeps `penguin_skater.glb`); body textures
  `models/penguin/penguin_<kind>.png`. Only the gentoo saves a built .blend (17 MB each); the others' editable form
  is their source blend plus the script. Crested kinds show the loose crest, or Fish & Slips' tucked crests under a
  beanie or earmuffs. `look["kind"]`; random looks pick a kind evenly; online it rides as piece 7 in the look
  (`[7, kind number, 0]`, inside what the server already accepts). Online CPU penguins' looks are made in the game
  from their id and name (the same in every game), so the game's rules (kinds, a quarter bare, no earmuffs with a
  beanie) apply without a server change. A kind change rebuilds the model (`Skater._make_model`).
  Web download: the .pck went from 7.3 to 11.1 MB.
- Cloth: Fish & Slips' own cloth (`scripts/cloth.gd` + `cloth_pieces.gd`, copied; per-kind body shapes so tails
  don't pass through the body; GameCommon bunting's way of working: Verlet chains on the scarf's two 3-bone tails
  and the bobble's bone, run as a SkeletonModifier3D after the AnimationTree, the wearer's speed as wind, asleep
  when still, half rate or off for far penguins). One change: gravity pulls against the ground's normal (toward
  the planet's centre). Tuned livelier here (scarf catches more air and springs back less; the bobble swings).
  Cost ~10-25 microseconds a penguin a frame. Not Godot's SoftBody3D (costly, and not for the web build) and not
  SpringBoneSimulator3D (no per-kind body collision, no wind): the usual cheap way for web and phones is a few
  bones moved by a small Verlet or spring solver.
- Checked: `tests/kinds_look.gd` (all nine dressed, front and three-quarter), `tests/cloth_probe.gd` (tails move
  back at speed and out in the air against the clip alone).

### Decision: spin attack, ice crystals, snow watchers, judges (the user's asks via the coordinator, 2026-12-19; Claude's how)
- Spin attack (Mario-style feel, our own look): a press of spin (it was holding; the user: "the spin attack only
  happens when you hold when its supposed to be on tap") starts `Mode.SPIN_ATTACK`
  (clip `spin_attack`: a quick crouch the other way, then the flippers whip out wide as it whips round into the
  spin pose) with a little hop (`attack_hop` 2.8 m/s) at 0.12 s, the effects below and a quick widening of the
  view (`SkateCam`, +6 degrees of FOV easing back over 0.35 s; it was a shake), keeping its speed and
  steering (`_drift` at 0.7 of a turn-around's). Still held after it: the spin on the spot carries on; let go:
  the spin-out, turned round (see "One spin button"). Cooldown `attack_cool` 0.6 s after the clip; a press
  during it gives the plain spin. Puppets show the effects when their mode turns to it; CPU penguins' held spins are spin attacks too.
- Ice crystals (`IceCrystals`): 26 clusters (three Blender models, `tools/build_props.py` ->
  `models/props/crystals.glb`, vertex colours deep blue to pale, one opaque standard material, its translucency faked by a
  bright rim and a glow from inside, the ice's palette: see "Crystals opaque" below), seeded spots on ice and snow clear of trees and the start, the same in every
  game. A penguin in the spin attack or a spin within ~1 m of one breaks it: 14 Blender shards fly out (gravity
  to the planet's centre, bounce, slide, shrink away), a sparkle burst. (There was a 0.07 s hit-pause for the
  player's own: removed, it read as a hitch.)
  Back after 25 s, growing in over half a second. Penguins bump off a standing cluster but are never knocked
  over by one (`"soft"` obstacles; `"off"` while broken). No reward or counter (the coordinator: tell them if
  smashing needs one). Liquid Metal's crystal.gd / crystal_fall.gd were looked at, not used: code-built meshes,
  their own shaders, a falling hazard.
- Snow watchers: a CPU penguin heading for a snow island (3 in 10 of its picks) stands there 10-28 s turned to
  the nearest skater going by, shuffles a step now and then, then goes back to the ice (`SkaterBot._watch`).
- Judges (`Judges`): four panels of two penguins (random kinds and clothes) on bare snow islands 8, 10, 11 and
  13, facing out over the ice, turning to watch the player within 15 m. When the player lands an axel, spin
  attacks or falls within 15 m and in front of them, each holds up a card after its own 0.35-0.8 s: the Blender
  card (`models/props/score_card.glb`, a big plain square panel, 0.5 m, held over the head in both flippers, its lower edge between the
  flipper tips: the user, "The score cards they hold up are too small, should just be square panels they hold
  over their head with both hands"; bold numerals, Arial Black drawn into the texture once) with its face's UVs moved to
  a cell of `textures/props/card_numbers.png` (1-10, drawn once in Blender), raised by the Blender clip
  `card_show`. Scores: single 5, double 7, triple 9, spin attack 6; +1 clean (still gliding on landing), -1
  not; +1 or +2 for tricks in quick succession (within 4 s); each judge +-1; a fall 1-2. Local only: online,
  each game's judges react to its own player.
- Checked by `tests/stage_look.gd` (pictures: the spin attack's ring and sparkles, a crystal smashed, the cards).

### Decision: the spin attack's and jumps' effects, opaque crystals (the user's calls, 2026-12-19; Claude's how)
- The user: "The spin attack effects look lame and also cause a hitch in the frame rate", "the crystals dont
  properly sort", "when you jump he faces the same direction every time before spinning when he should just do
  it from where hes facing", "the timing needs to be more natural and fluid with an apex with effects rather
  than robotic".
- Effects (`SpinFx`, one per penguin, made with it and reused: nothing is made at the moment of a move): a
  swoosh ribbon trailing both flipper tips as they whip round (an ImmediateMesh rebuilt each tick from the
  tips' last 0.16 s, bright at the tip, fading toward the body), a flat ring of frost spreading over the ice,
  star sparkles flung out with drag and twinkling as they fade (a four-pointed star with a soft glow, painted
  once in code into a texture), a spray of ice off the surface, a soft glow and the penguin's own colours lit
  up for a moment (`Skater.flash`, the body material's tint). Jumps: a glint at the top of the arc, a spiral
  of sparkles off the flipper tips through the air, a ring, spray and flash on landing, bigger for doubles and
  triples. Four standard materials (unshaded, additive) shared by all; no new shader. Puppets get the same.
  No sound (the game has none yet).
- The hitch: the old effects made new nodes, a fresh material and a torus on every attack (a shader compile
  the first time, worst on the web), and a crystal smash froze the game for 0.07 s (`Engine.time_scale`). Now
  `SpinFx.prewarm` draws every effect material once at load, tiny, in front of the camera (the usual way to
  move a first-use compile into loading), the effects are pooled per penguin and the hit-pause is gone.
  `tests/attack_frames.gd` (windowed) prints the longest frame round three spin attacks: 17-18 ms before and
  after on this PC (the hitch showed on the web build, where compiles are slow).
- Trap: a code-made `ImageTexture` without mipmaps read as empty on Compatibility when the material samples
  with mipmaps (the default), so the effect textures call `generate_mipmaps()`.
- Crystals opaque: see-through crystals drew in the wrong order against each other, the ice shell and the
  penguins (sorting of transparent things is per object, by distance). They are opaque now and fake the
  translucency with a strong rim and a glow from inside on the vertex colours: they sort exactly, cost less on
  phones, and still read as ice (the usual answer when transparent sorting fails; a depth pre-pass would still
  let one cluster's back faces show through its front).
- Jumps start from where the penguin faces: a jump from backward skating used to swing round to forward during
  the takeoff (`_pivot`), so every jump turned to face the way it was going (away from the camera) first. Now
  it takes off just as it faces, forward or backward, and lands facing the same way: whole turns, 1, 2 and 3
  (the user, 2026-12-20: "The jump reverses your skate direction when you land"; they were 1.5, 2.5 and 3.5,
  landing backward from forward). The landing clips end gliding forward (`ready_pose`). `tests/jump_yaw.gd` logs
  the facing either side of takeoff; `tests/jump_land.gd` checks backward-or-not and facing against travel
  before and after single, double and triple, forward and backward (all match; the body turns at most 4
  degrees a frame from the landing into skating).
- Jump sparkles (the user, 2026-12-20: "The sparkles when you jump glitch out"): the top-of-the-jump glint and
  the landing burst shared one emitter whose sparkle count was changed for each, and changing a
  CPUParticles3D's amount wipes every live sparkle, so the glint vanished as it landed. Now the glint has its
  own emitter and ground bursts take turns between two, none changing their amount; the air spiral stands up
  the planet's way and falls toward its centre (it used the world's down). `tests/jump_fx_look.gd`: stills
  through a chained triple.
- The arc: gravity x `rise_grav` 1.0 going up, x `hang_grav` 0.5 while the rise speed is within `hang_speed`
  2 m/s of zero (a slight hang at the top), x `fall_grav` 1.45 coming down: a snappy rise, a hang, a quicker
  fall (Mario-style; the usual platformer arc). The takeoff speed is solved so the time in the air is the air
  clip's length on level ice (`_rise_for`), and in the air the clip's speed is set each tick to what is left of
  it over what is left of the flight (`_air_clip_rate`), so the turns always finish as it lands, however high.
  The air clips already ease the turn in and out with the flippers pulled in tight in the middle.

### Decision: the galaxy: planetoids, launch stars, slalom gates, rings (the coordinator's batch 3 brief, 2026-12-19; Claude's how)
- What: three more planetoids round home (`Worlds.BODIES`: rink, r 8, small smooth ice for speed; ridges, r 13,
  ice with kicker ramps (`Worlds.RAMPS`) and ridges; garden, r 12, six snow islands with crystals and two judge
  panels), built in Blender (`tools/build_planetoids.py` -> `models/planets/planetoids.glb`, editable
  `blend/planetoids.blend`), each with a low twin drawn past 40 m + its radius (`Galaxy`, `visibility_range`),
  so the others hang in the sky from home. Each body has its own centre and gravity: `Skater.body`; up is away
  from its body's centre. Ice: the home ice shader (one program) with a material per body (`centre` uniform)
  and a smaller trails target each. Frost by the islands' edges is home's painted marks only.
- Launch stars (`Galaxy`): 9 stars from `LINKS` (home to each; each back home and on to the next), on the side
  of their planet facing where they go. Skate onto one: drawn into its middle (0.3 s), a wind-up spinning on
  the spot (0.45 s), then a flight along a smooth arc (a Bezier out along the start's up and in along the
  landing's up, ~26 m/s) with a sparkly trail and the camera following the flight, up turning over to the new
  body's; it lands like a hop a few metres from that body's star back. The stick does nothing only during the
  flight. CPU penguins sometimes head for a star (`SkaterBot._pick_target`), and for course spots.
- Slalom gates and rings (`Course`; Blender poles, pennants and hoops in `models/props/course.glb`; pennants
  ripple in `shaders/flag.gdshader`): lines of six gates (lit gold with a rising chime as passed, missed ones stay
  unlit, all in order = sparkles, chimes and judges near by react; no timer); rings floating at the heights a
  single, double or triple axel reaches (`Skater.jump_apex` from the jump's own arc), some after ramps and where
  stars land; any penguin going through pops one (online too), the player's chime rising as it chains them;
  back after 20 s. Everything stands along its own planetoid's surface normal and is placed the same in every
  game (seeded).
- Online: positions travel in centimetres (still 26 bytes; ±327 m covers the galaxy) and the body in the flags
  (bits 3+), so puppets are drawn on the right planetoid and fly with their states.
- Checked by `tests/galaxy_look.gd` (launch: drawn in, flight, landing on another body; gates: lit in order;
  rings: popped by a timed jump; sky: a planetoid seen from home), `tools/arena_net_test.sh` (10 PASS).

### Decision: combos and the best-combo leaderboard (the coordinator's batch 4 brief, 2026-12-19; Claude's how)
- What (`Combo`, skate-game style): every trick adds its points (`Combo.POINTS`: axel 100, double 300, triple 700,
  +40 for a clean landing, spin attack 80, crystal 60, gate 50, ring 90, a whole slalom 400, launch 250, belly
  slide 60, sled hop 70, sled spin 150, a judge's card 30, each second skating backward 25) and refills a 2.6 s
  timer. The timer waits in the air, a launch and a belly slide. A repeat adds less each time (full, a half, a
  third...). The multiplier is the number of different tricks in the combo. When the timer runs out it banks
  (points x multiplier, capped at 2,000,000); a fall loses it. Only the player's own tricks count.
- Readout: drawn like the buttons (deep blue disc, ice-white rim, no words): the number counting up, the timer as
  a bright arc round the rim draining, the multiplier in a small lit disc on the rim, the best combo (a gold star
  and its number) top right, a banked total floating up (gold with a star when it is a new best).
- Best combo: `user://best_combo.cfg`. Leaderboard: a banked combo better than any sent this visit is posted
  (`PLAYER_DIED`, the arcade's usual message); the site keeps each player's best. Site (scareathon-v3): the cart's
  `hasLeaderboard` and listener, a score policy (`Waddle Waltz`: integers 0..2,000,000, tickets from 300, full at
  8000, Claude's guesses), a dated migration for the games row, and a validation test.
- Best practice: Tony Hawk-style combos (a base sum times a multiplier that grows with variety, a balance timer
  or meter, repeats worth less) are the usual way to score trick games; a server-side range check is the cheap
  guard against bogus scores from a page anyone can script.

### Decision: belly slide (the coordinator's batch 4 brief; Claude's how)
- Belly button (a down arrow on screen, C / Ctrl, pad right shoulder): from skating or waddling it dives
  (Blender clip `belly_dive`; no speed added: the user, 2026-12-20, "Belly sliding should not propel you",
  so it carries only the speed it had and from a standstill is a flop), then slides on its belly (`belly`, leaning `belly_l` / `belly_r` by a
  blend space as it turns), friction 0.22 m/s^2 on ice, 0.8 on snow (tobogganing), steered slowly. Press it again
  or jump to pop up (`belly_up`); it gets up by itself under 0.35 m/s. Pressed in the air, it lands straight into a
  slide. It counts as a trick and keeps the combo; the scarf's cloth still runs.
- The clips lie it flat with its head up and flippers swept back; the lift that puts each kind's belly on the ice
  is measured per kind in the build (the lowest body vertex in the pose: 0.14-0.23 m).
- Marks: a wide line in the ice trails (0.34 m) under it, fainter than a dug-in stop; on snow the snow shader reads
  the same trails map round home (`grooves`), so a groove shows in the snow, and spray flies off its front.
- CPU penguins dive now and then and get up after 1.5-4 s; online the lean rides in `steer`.

### Decision: sleds (the coordinator's batch 4 brief; Claude's how)
- What: five big wooden toboggans (`tools/build_props.py` -> `models/props/sled.glb`: seven slats in two woods,
  the curl, red bars and posts, rope rails; 2.3 m, three seats one behind another) at fixed spots (three on home,
  one each on the rink and the ridges). Jump right by one (or land on it) to sit on the nearest free seat; the
  first on takes the front and drives. Riding is `Skater.Mode.SLED` with the Blender clip `sled_sit`, lifted
  0.14 m onto the deck. The driver: stick pushes along (3 m/s^2, up to 9) and steers (the runners grip: its speed
  swings round to where it points), jump hops the sled (a trick), spin spins it round once (a trick), belly bails
  out. Passengers: jump or belly bails out (a hop off to the side; no climbing straight back on for 0.8 s). With
  no driver the front passenger of this game moves up. An empty sled waits 5 s, then drifts back to its spot.
- How: the driver is an ordinary penguin moved by its own sled rules (so its ground following, curve carrying,
  trees and the network all work as for skating), and the sled is placed under it each step (`Sleds.step`, after
  every penguin's). Online each game owns its own penguins, so a sled goes wherever its driver is, in every game;
  a rider sends its sled and seat in the byte the stride used (`net_state`). Not checked online yet: two players
  jumping on the same free sled in the same instant could both think they drive.
- Alternatives: a physics body for the sled (a RigidBody would need gravity to a planetoid's centre and would
  fight the penguins' own movement), a separate network message for sled state (a protocol change on the server).

### Decision: memory on phones (2026-12-20, after the user: "It just crashes now", Chrome on iPhone in Wayside Station, the page killed)
- Measured (`tests/mem_probe.gd`, desktop window 450x800, itemised textures): video memory 166 MB (130 before
  the planetoids, unchanged by the run-up and comet pushes); Close Encounters, which runs on the user's iPhone,
  72 MB. The big items: the sun's shadow map (4096 square on the web, 32 MB: the web does not get the phone
  app's 2048), the home trails target 16 MB, ice marks 16 MB, three planetoid trails 12 MB, the ornaments'
  sheets 16 MB, every penguin model's own two textures (never shown: the cel material replaces them) ~1.5 MB a
  kind, and the screen's 3D buffers (colour, depth, glow) about 17 bytes a pixel, ~50 MB on a three-times-dense
  phone screen. WASM heap 156 MB in the browser (the same in the older builds).
- What (Claude's pick): on phones in a browser (`Worlds.low_mem`: `web_ios`, `web_android`, an iPad, or
  `--lowmem`) the shadow map is 2048, the ice marks a 1024 copy (`textures/ice/ice_marks_1k.png`, made by
  resizing; repaint both if the painter changes), the planetoids' trails 512, and the 3D drawn at no more than
  1.3 million pixels and scaled up (`main._fit_3d`, `scaling_3d_scale`). Everywhere: the penguin models no longer
  import their unused textures (`embedded_image_handling` 0), and those PNGs are left out of the export. Home's
  trails stay 2048 (at 1024 the lines went thick and blocky). Kinds, CPU penguins and the sky are unchanged.
- Result at 450x800: video 166 -> 116 MB (desktop browsers 150), plus the 3D buffer cap on a real phone screen.
- Best practice: budget GPU memory per platform and lower render targets and resolution on phones (Godot's
  own `.mobile` overrides do the same for phone apps, but a browser on a phone gets the desktop defaults).

### Decision: the ice (Claude's pick)
- What: the ice is a thin transparent shell (`ice_surface` in pond.glb) over real models of the bed and the frozen
  things. One shader (`shaders/ice.gdshader`) draws the shell: tint, transparency that rises at glancing angles,
  a warm/cool sheen, and markings painted ONCE into `textures/ice/ice_marks.png` (R cracks, G bubbles, B frost by
  the islands' edges, A powder) read at three depths along the view ray (parallax layers) so bubbles hang just
  under the surface and cracks sit deeper. Depths go along the planet's normal and every read goes through one map
  of the whole sphere (`Planet.ice_uv`, below). The painter (`tools/make_ice_textures.gd`) places everything in
  metres on the sphere and draws it into the map, reading noise in 3D, so the map's folds don't show.
- The map (Claude's pick): an octahedral map, the sphere projected onto an octahedron and unfolded into one square
  (+Y half the middle diamond, -Y half folded into the corners): ~3.8 cm a pixel at 2048, cells within ~2x of each
  other in size, no poles to pinch, and cheap to compute (`Planet.ice_uv` / `uv_dir`, the same in the shader).
  The usual way to put a whole sphere into one 2D texture (octahedral normal and probe maps); alternatives: a cube
  map (six faces: the trails target would need six viewports), equirectangular (pinches at the poles, trig per
  pixel).
- No pure white on the ice (the user, 2026-12-19: "The ice should not have completely white spots"): the
  cloudiest ice stays a translucent pale blue (`cloudy_alpha` 0.72, `milky_col` blue), frost is capped at 0.7,
  bubbles and cracks are blue-white, every colour is clamped to `palest` (0.80, 0.90, 0.98), and the sun's glint is
  softer (specular 0.45, roughness at least 0.12). Only the snow islands are white.
- Why: real geometry under the ice gives true depth and parallax for free; layered parallax is the usual cheap ice
  interior (Unity's production ice sample, several UE breakdowns); colour and markings are in a texture, the shader
  only does what must be live (the user's rule).
- Alternatives: screen-texture refraction (blurring needs taps in Compatibility, more cost), planar reflections (a
  second camera, too costly for phones), parallax occlusion mapping (more reads).

### Decision: trails in the ice (Claude's pick, after the user's "proper trails ... that persist for a while")
- What: `IceTrails`, a 2048x2048 2D SubViewport in the ice's map of the whole planet (`Planet.ice_uv`, ~3.8 cm a
  pixel) that is never cleared. Each frame it draws only the new pieces of line under every foot that is down on
  the ice. Two channels: R where the ice was cut (never fades), G how fresh and deep (a stop digs in: wider and
  stronger); every 0.25 s a full-screen subtract of 1/255 on G alone, so lines fade linearly (a stride ~20 s, a
  stop ~60 s). The shader sharpens R into a clean edge (smoothstep) and takes the strength as G/R, so a line is
  crisp even when the map is magnified on a big screen. Pieces are drawn over what is there (mix), not added:
  added pieces doubled up where they joined and read as a string of beads (the user, 2026-12-19: "The skating
  marks look like a bunch of little circles rather than a line"). Width is set in metres (2.5 cm + 3.5 cm by
  strength, at least 1.3 px) and turned into pixels by the map's local scale; a piece across the map's fold is
  dropped (the line restarts). The ice shader reads it as `scratches`.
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
- Superseded 2026-12-19 by "ice all over, snow islands" (the same build script, rewritten; the one-pond version retired).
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

## The sky (the sky agent's section)

The user's asks (2026-12-19): "There should be moons comets in the sky and the aurora needs to be more realistic
looking and animated" and "there should be constellations in the shape of penguins, ornaments, trees, etc
christmasy stuff".

### Decision: the sky (Claude's pick of how)
- What (rebuilt 2026-12-20, see "The crash" below): the still sky is painted ONCE into two panoramas
  (azimuth across, elevation down) by `tools/make_sky_texture.gd` on the GPU with `tools/sky_paint.gdshader`:
  `textures/sky/sky_color.png` 2048x1024 (the violet night, nebula clouds, the two great comets' comae and tails;
  `sky_color_half.png` 1024x512 on phones) and `sky_stars.png` 4096x2048 grey (the constellations: faint lines
  up to 0.28, stars above 0.32). The one sky shader `shaders/space_sky.gdshader` reads them and adds only what
  moves or is brighter than a texture holds: the fine star field twinkling (two hashed cells), the constellation
  stars twinkling (rate and tint from their cell of the sky), the comets' heads, the sun's glow, the aurora.
  No loops over the screen but the aurora's layers inside its band. Rerun the painter after changing
  `SpaceSky.FIGURES`, `PLACES`, `COMETS` or `SUN_DIR` (the sun in main.gd).
- The moons are not in the sky (the user, 2026-12-20: "The moons should just be floating spheres I feel like the
  Sky shouldnt be drawing them"): three spheres (`SphereMesh`, a standard lit material, ambient off so the night
  side is dark: real phases from the sun) `MOON_DISTANCE` 700 m out, far past the planetoids (~90 m) and the
  launch stars' flights, sized to the same angles as before, orbiting and turning as before (`SpaceSky.moons`).
- The crash (2026-12-20): the user: "It just crashes now" (Chrome on iPhone, in Wayside Station: the page was
  killed), then "it was clearly the sky changes right because it was working before that". The great-comet
  shader was taken out at once (build bef25e1), then the sky rebuilt as above. Measured (`tests/sky_cost.gd`, only
  the sky, 2400x2400, desktop GPU): the 3387cda sky 0.50 ms, the great-comet sky 0.53 ms, the painted sky 0.42 ms;
  memory was the same before and after the comet push. So nothing here proves the comets were the cause; the
  painted sky is cheaper either way. Phones also got the memory cuts in "Decision: memory on phones".
- Aurora: two auroral ovals, one round each pole of the sky (+Y and -Y), so it shows from the top, bottom and
  sides of the planet. Each is 3 layers (2 on phones/mobile web: `aurora_layers`) of curtains in the oval's own
  azimuth/elevation: a lower edge that wanders and waves round the ring (whole-number sine frequencies so it joins
  up), a height function with a sharp lower edge and light falling off upward (Lawlor and Genetti, "Interactive
  Volume Rendering Aurora on the GPU": a 2D curtain footprint times a height energy function, since the aurora is
  only emissive), fine vertical rays of their own lengths from ring noise (600 and 1500 cells), folds that bunch
  the rays and brighten where the curtain is seen along its length, pulses of light running along it and a slow
  surge. Colour by height: a pink-violet fringe at the very bottom, green (oxygen 557.7 nm), red then violet at the
  top (as in photos). Cost: an asin and an atan per pixel inside the band, 2-3 loops of sines and 3 noise reads.
- Alternatives looked at: a raymarch through stacked noise planes (nimitz's Shadertoy "Auroras", godotshaders'
  volumetric aurora: 30-50 steps a pixel, too dear on phones and built for a flat ground under the sky); a painted
  aurora texture on a cylinder (no live rays or pulses, a mesh and a shader of its own).
- Moons' texture: painted ONCE into `textures/sky/moons.png` by `tools/make_moon_textures.gd` (three 512x256 rows,
  longitude by latitude, one per moon): a big pale grey one with dark seas and rayed craters, a small rust one with
  dusty bands, a tiny icy blue-green one with brown cracks. `SpaceSky.MOON_ORBITS`: sizes 0.085/0.048/0.030 rad,
  orbits of 15/10/7 minutes on tilted axes, each turning on itself.
- Great comets (the user, after the first version: "Theres no comet in the sky?", then "I said a comet
  not a shooting star"): two permanent great comets, like Hale-Bopp or McNaught in photos, fixed in the sky on
  opposite sides (`SpaceSky.COMETS`: azimuth 118 / 298, elevation 10 / 4 degrees) so one is up from anywhere on
  the planetoids (painted, so fixed). Heads about 90 degrees from the sun (clear of its glare),
  below the aurora band. Each spans about 40 degrees: a bright nucleus in a glowing coma, a long wide warm dust tail
  curving to one side with a brighter leading edge and faint striae, and a straight narrow blue ion tail with slow
  streaks, both pointing away from the sun (the sun's direction projected onto the sky round the head). If the
  sun is moved in main.gd, recheck COMETS and repaint.
  Retired: the first version's timed comets (one every 25-60 s, crossing at ~0.6 degrees a second). They were
  placed relative to the camera when they began, just above the horizon (the camera looks ~30 degrees down and the
  small planet's horizon dips ~33), so turning or skating on soon took them out of view; and moving, they read as
  shooting stars.
- Constellations: 8 figures (`SpaceSky.FIGURES`, strokes of points; `PLACES` says where): penguin, Christmas
  tree, bauble, five-point star round the sky's equator (seen from the planet's sides, upright for +Y); candy cane
  and snowflake over the +Y pole, present and mitten over -Y (upright seen from under their pole). Every stroke
  point is a brighter twinkling star (each its own rate and warm/cool tint); lines are faint, about a pixel wide
  and stop short of the stars like a star chart; no labels. Painted into sky_stars.png (lines are a little softer
  than when they were worked out per pixel). Kept out of the aurora's band (about 20-45 degrees above and below the sky's equator).
- The sky's light map (radiance) is not used (ambient is a colour, reflections off): `radiance_size` 32 and the
  shader returns only the plain background in the cubemap pass, so the live parts cost nothing there.
- Checked by: `tests/sky_look.gd` (pictures from the planet: horizon with aurora and the penguin, the tree side,
  over the north pole, each moon, each great comet); `tests/sky_cost.gd` (the sky's draw time). Not yet: a real
  iPhone (only the user can).
- Rough: the aurora is mostly rays with little continuous sheet, and its folds only brighten rather than curl back
  on themselves.
