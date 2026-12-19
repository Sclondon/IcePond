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
- Skate scratches building up on the ice over a long session (the live texture only ever brightens).
- Frame rate on a phone (trees with ornaments and bulbs are 6-11k triangles each, 16 trees), web build and the
  shader compile count in a browser (ice, snow, sky, cel, ornaments x2, lights).
- moves_probe.gd's stop check read 0 degrees in the first run: the stop most likely never started (too slow after
  the axel); recheck with a proper set-up.

### Rough

- The ice still reads a little grey: the brown bed shows through. Its numbers are uniforms in `shaders/ice.gdshader`.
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
- Skates: a red plate, two posts and a steel blade per foot, built in the same script, weighted to the foot bone.
  The model stands 0.775 m above the ice (blade edge).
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

### Decision: planet, pond and props in one Blender build (Claude's pick, the pond fork)
- `tools/build_pond.py`: the planet's ground (whole sphere, no edge), the pond basin, the ice shell, low rideable
  snowbanks, rim rocks and the frozen props, all with vertex colours. Its outline formula is the same as
  `Planet.pond_angle`. Stylised fish built new rather than GameCommon's cutthroat trout (its own shader and a
  realistic look would clash with the cel penguin).

### Decision: trees (Claude's pick, the trees fork)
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
