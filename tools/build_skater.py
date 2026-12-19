"""The skating penguin: Fish & Slips' gentoo (its body, rig and scarf, copied into
blend/penguin_gentoo_source.blend; the original there is never touched), with a pair of
skates on its feet and every skating clip keyframed on its rig.

    blender -b blend/penguin_gentoo_source.blend --python tools/build_skater.py [-- --check]

Saves blend/penguin_skater.blend (editable) and models/penguin/penguin_skater.glb.
--check also prints, for every clip, flipper points found inside the torso and blade points
below the ice, and checks the skates for inside-out faces.

Axes are Blender's: x to the penguin's right, +y forward (Godot -Z), z up. The sole rests at
z = -0.70; the blades' edges reach BLADE_BOTTOM, which is where the ice is. The game puts the
model that far above the ice.

How the clips work (see CLAUDE.md, "Decision: skating clips"): every bone is keyed on every
frame from a pose spec (pose()). The root bone carries the whole body's turns (turn-arounds,
stops, jump rotations, spins): the game reads it as root motion and turns the penguin by it,
so a clip's turns blend and the facing stays right. Clips that turn hold still for their
first and last frames (longer than the game's cross-fades), so no turn is lost in a fade.
"""
import bpy, bmesh, sys, os, math
from mathutils import Vector, Quaternion, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
CHECK = "--check" in sys.argv
FPS = 24
GROUND = -0.70
BLADE_H = 0.075
BLADE_BOTTOM = GROUND - BLADE_H
TURNOUT = 18.0      # degrees the feet point out at rest; the clips straighten them


def rx(d):
    return Quaternion((1, 0, 0), math.radians(d))


def ry(d):
    return Quaternion((0, 1, 0), math.radians(d))


def rz(d):
    return Quaternion((0, 0, 1), math.radians(d))


def about(point, q):
    point = Vector(point)
    return Matrix.Translation(point) @ q.to_matrix().to_4x4() @ Matrix.Translation(-point)


def sm(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def lerp(a, b, k):
    return a + (b - a) * k


# ------------------------------------------------------------------ scene clean-up

KEEP = {"penguin", "scarf", "penguin_rig"}
for ob in list(bpy.data.objects):
    if ob.name not in KEEP:
        bpy.data.objects.remove(ob, do_unlink=True)
for act in list(bpy.data.actions):
    bpy.data.actions.remove(act)
rig = bpy.data.objects["penguin_rig"]
body_ob = bpy.data.objects["penguin"]
bones = rig.data.bones
REST = {b.name: b.matrix_local.copy() for b in bones}
HEAD = {b.name: b.head_local.copy() for b in bones}
rig.animation_data_create()
bpy.context.scene.render.fps = FPS


# ------------------------------------------------------------------ the skates

def foot_sole(tag):
    """Where the sole of one foot is: its middle, the way it points, half its length and width."""
    gi = body_ob.vertex_groups["foot_" + tag].index
    pts = []
    for v in body_ob.data.vertices:
        w = next((g.weight for g in v.groups if g.group == gi), 0.0)
        if w > 0.6 and v.co.z < GROUND + 0.035:
            pts.append(v.co.copy())
    b = bones["foot_" + tag]
    d = Vector((b.tail_local.x - b.head_local.x, b.tail_local.y - b.head_local.y, 0)).normalized()
    side = Vector((d.y, -d.x, 0))
    mid = sum(pts, Vector()) / len(pts)
    along = [(p - mid).dot(d) for p in pts]
    across = [(p - mid).dot(side) for p in pts]
    centre = mid + d * (max(along) + min(along)) / 2 + side * (max(across) + min(across)) / 2
    return Vector((centre.x, centre.y, GROUND)), d, (max(along) - min(along)) / 2, (max(across) - min(across)) / 2


def material(name, colour, metal, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*colour, 1.0)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    return m


STEEL = material("skate_steel", (0.78, 0.82, 0.88), 0.9, 0.22)
LEATHER = material("skate_red", (0.72, 0.10, 0.12), 0.0, 0.6)


def add_box(bm, centre, d, side, half_len, half_wide, z0, z1):
    out = []
    for a in (-1, 1):
        for s in (-1, 1):
            for z in (z0, z1):
                out.append(bm.verts.new(centre + d * a * half_len + side * s * half_wide + Vector((0, 0, z - centre.z))))
    idx = lambda a, s, z: out[((a > 0) * 2 + (s > 0)) * 2 + (z > 0)]
    faces = [((-1, -1, 0), (-1, 1, 0), (1, 1, 0), (1, -1, 0)), ((-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)),
             ((-1, -1, 0), (1, -1, 0), (1, -1, 1), (-1, -1, 1)), ((-1, 1, 0), (-1, 1, 1), (1, 1, 1), (1, 1, 0)),
             ((-1, -1, 0), (-1, -1, 1), (-1, 1, 1), (-1, 1, 0)), ((1, -1, 0), (1, 1, 0), (1, 1, 1), (1, -1, 1))]
    made = []
    for f in faces:
        made.append(bm.faces.new([idx(*c) for c in f]))
    return made


def blade_outline(half_len):
    """(along, up) round the blade's side: a long gently rocked edge, the toe curling up."""
    pts = []
    n = 14
    for i in range(n + 1):      # the running edge, heel to toe, rocked
        a = lerp(-half_len, half_len * 0.86, i / n)
        rock = 0.006 * (a / half_len) ** 2
        pts.append((a, BLADE_BOTTOM + rock))
    for i in range(1, 6):        # the toe curl
        t = i / 5 * math.pi * 0.75
        r = 0.032
        cx, cz = half_len * 0.86, BLADE_BOTTOM + r
        pts.append((cx + math.sin(t) * r, cz - math.cos(t) * r))
    pts.append((half_len * 0.80, GROUND - 0.018))
    pts.append((-half_len, GROUND - 0.018))
    return pts


def make_skate(tag):
    centre, d, half_len, half_wide = foot_sole(tag)
    side = Vector((d.y, -d.x, 0))
    bm = bmesh.new()
    # the holder: a red plate under the sole and two posts down to the blade
    plate = add_box(bm, centre, d, side, half_len * 0.82, half_wide * 0.55, GROUND - 0.018, GROUND + 0.004)
    posts = []
    for a in (-0.62, 0.55):
        posts += add_box(bm, centre + d * a * half_len, d, side, 0.022, 0.016, GROUND - 0.03, GROUND - 0.017)
    for f in plate + posts:
        f.material_index = 1
    # the blade: its outline extruded 12 mm thick
    t = 0.006
    ring_a, ring_b = [], []
    for a, z in blade_outline(half_len * 0.95):
        p = centre + d * a
        ring_a.append(bm.verts.new(Vector((p.x, p.y, z)) - side * t))
        ring_b.append(bm.verts.new(Vector((p.x, p.y, z)) + side * t))
    n = len(ring_a)
    blade = [bm.faces.new(ring_a), bm.faces.new(list(reversed(ring_b)))]
    for i in range(n):
        j = (i + 1) % n
        blade.append(bm.faces.new([ring_a[i], ring_b[i], ring_b[j], ring_a[j]]))
    for f in blade:
        f.material_index = 0
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    me = bpy.data.meshes.new("skate_" + tag)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(STEEL)
    me.materials.append(LEATHER)
    ob = bpy.data.objects.new("skate_" + tag, me)
    bpy.context.collection.objects.link(ob)
    ob.vertex_groups.new(name="foot_" + tag).add(list(range(len(me.vertices))), 1.0, "REPLACE")
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig
    return ob


SKATES = [make_skate("r"), make_skate("l")]


def inside_out(ob):
    """Faces whose normal points into their own closed part (a ray out along it crosses the
    mesh an odd number of times). Each piece is closed, so any count is a fault."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.faces.ensure_lookup_table()
    bad = 0
    # each loose piece by itself (the posts go into the plate and the blade)
    left = set(bm.faces)
    while left:
        seed = left.pop()
        piece, todo = {seed}, [seed]
        while todo:
            f = todo.pop()
            for e in f.edges:
                for g in e.link_faces:
                    if g not in piece:
                        piece.add(g)
                        todo.append(g)
        left -= piece
        bad += _inside_out_piece(list(piece))
    bm.free()
    return bad


def _inside_out_piece(faces):
    verts = list({v for f in faces for v in f.verts})
    index = {v: i for i, v in enumerate(verts)}
    tree = BVHTree.FromPolygons([v.co for v in verts], [[index[v] for v in f.verts] for f in faces])
    bad = 0
    for f in faces:
        c = f.calc_center_median()
        n = f.normal
        hits, start = 0, c + n * 1e-5
        while True:
            hit = tree.ray_cast(start, n, 5.0)
            if hit[0] is None:
                break
            hits += 1
            start = hit[0] + n * 1e-5
            if hits > 20:
                break
        if hits % 2 == 1:
            bad += 1
    return bad


# ------------------------------------------------------------------ posing

def foot_spec(**k):
    base = dict(x=0.0, y=0.0, z=0.0, yaw=0.0, pitch=0.0, roll=0.0)
    base.update(k)
    return base


def flip_spec(spread=10.0, sweep=0.0, twist=0.0):
    return dict(spread=spread, sweep=sweep, twist=twist)


def P(**k):
    """A pose spec with every default filled in. Degrees and metres. yaw: the whole penguin turns
    left (+). Body: lean forward, roll (+ top to its right), byaw (+ left), drop (down), sway (+
    right), fwd. neck/head: + looks down. Feet: x out from the middle, y forward, z up, yaw toe
    out, pitch toe down, roll onto the inside edge. follow=True: the feet go with the body (air)."""
    base = dict(yaw=0.0, lean=0.0, roll=0.0, byaw=0.0, drop=0.0, sway=0.0, fwd=0.0, neck=0.0, neck_yaw=0.0,
                head=0.0, head_yaw=0.0, head_roll=0.0, fr=flip_spec(), fl=flip_spec(),
                foot_r=foot_spec(), foot_l=foot_spec(), follow=False, tail=0.0)
    base.update(k)
    return base


def mix(a, b, k):
    """Blends two pose specs."""
    out = {}
    for key, va in a.items():
        vb = b[key]
        if isinstance(va, dict):
            out[key] = {kk: lerp(va[kk], vb[kk], k) for kk in va}
        elif isinstance(va, bool):
            out[key] = vb if k > 0.5 else va
        else:
            out[key] = lerp(va, vb, k)
    return out


def moves(p):
    """Armature-space moves (applied to each bone's rest) for one pose spec."""
    m = {}
    m["root"] = about((0, 0, 0), rz(p["yaw"]))
    body = (Matrix.Translation((p["sway"], p["fwd"], -p["drop"]))
            @ about((0, 0, BLADE_BOTTOM), ry(p["roll"]))
            @ about((0, 0, -0.45), rz(p["byaw"]) @ rx(-p["lean"])))
    m["body"] = m["root"] @ body
    m["neck"] = m["body"] @ about(HEAD["neck"], rz(p["neck_yaw"]) @ rx(p["neck"]))
    m["head"] = m["neck"] @ about(HEAD["head"], rz(p["head_yaw"]) @ ry(p["head_roll"]) @ rx(p["head"]))
    m["tail"] = m["body"] @ about(HEAD["tail"], rx(p["tail"]))
    for tag, s in (("r", 1), ("l", -1)):
        f = p["f" + tag]
        q = rz(s * f["twist"]) @ rx(f["sweep"]) @ ry(-s * f["spread"])
        m["flipper_" + tag] = m["neck"] @ about(HEAD["flipper_" + tag], q)
        ft = p["foot_" + tag]
        q = (rz(-s * ft["yaw"]) @ rx(-ft["pitch"]) @ ry(-s * ft["roll"]) @ rz(s * TURNOUT))
        base = m["body"] if p["follow"] else m["root"]
        m["foot_" + tag] = base @ Matrix.Translation((s * ft["x"], ft["y"], ft["z"])) @ about(HEAD["foot_" + tag], q)
    return m


LAST_Q = {}


def apply(p):
    m = moves(p)
    for pb in rig.pose.bones:
        b = pb.bone
        own = m.get(b.name)
        parent = b.parent
        pm = None
        while parent is not None and pm is None:
            pm = m.get(parent.name)
            parent = parent.parent
        pm = pm if pm is not None else Matrix.Identity(4)
        own = own if own is not None else pm
        basis = REST[b.name].inverted() @ pm.inverted() @ own @ REST[b.name]
        loc, q, _ = basis.decompose()
        last = LAST_Q.get(b.name)
        if last is not None and last.dot(q) < 0:
            q = -q
        LAST_Q[b.name] = q
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = q
        pb.location = loc


def make_clip(name, frames, at, loop):
    """frames: how many; at(f) gives the pose spec at frame f. A looping clip's last key is its first."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data.action = act
    LAST_Q.clear()
    last = frames if loop else frames - 1
    for f in range(0, last + 1):
        apply(at(f % frames if loop and f == frames else f) if not loop else at(f))
        for pb in rig.pose.bones:
            pb.keyframe_insert("rotation_quaternion", frame=f, group=pb.name)
            pb.keyframe_insert("location", frame=f, group=pb.name)
    CLIPS.append((name, last, loop))
    rig.animation_data.action = None


CLIPS = []


# ------------------------------------------------------------------ the poses

def cyc(f, n, off=0.0):
    return 2 * math.pi * (f / n + off)


def idle(f):
    b = math.sin(cyc(f, 48))
    return P(lean=2, drop=0.01 + 0.006 * b, head=-2 + 1.5 * b, head_yaw=4 * math.sin(cyc(f, 48, 0.2)),
             fr=flip_spec(12 + 3 * b, 2), fl=flip_spec(12 + 3 * b, 2),
             foot_r=foot_spec(yaw=10, x=-0.02), foot_l=foot_spec(yaw=10, x=-0.02))


def glide(f):
    b = math.sin(cyc(f, 48))
    return P(lean=10, drop=0.045 + 0.008 * b, neck=-5, head=-3, sway=0.008 * math.sin(cyc(f, 48, 0.25)),
             fr=flip_spec(40 + 4 * b, -6), fl=flip_spec(40 - 4 * b, -6),
             foot_r=foot_spec(y=0.03), foot_l=foot_spec(y=-0.03))


def stride_foot(p):
    """One foot's push through the stride, p 0..1: push out and back, lift and swing in, glide."""
    if p < 0.4:
        k = sm(p / 0.4)
        return foot_spec(x=0.13 * k, y=-0.20 * k, yaw=28 * k, roll=12 * math.sin(math.pi * min(1.0, p / 0.36)))
    if p < 0.62:
        r = (p - 0.4) / 0.22
        s = sm(r)
        return foot_spec(x=0.13 * (1 - s), y=lerp(-0.20, 0.08, s), z=0.07 * math.sin(math.pi * r), yaw=28 * (1 - s),
                         pitch=12 * math.sin(math.pi * r))
    g = (p - 0.62) / 0.38
    return foot_spec(y=0.08 * (1 - g))


def stride(f):
    u = f / 24.0
    w = math.sin(cyc(f, 24, 0.05))
    return P(lean=16 + 2 * abs(w), drop=0.07, sway=-0.05 * w, roll=-7 * w, byaw=6 * math.sin(cyc(f, 24)),
             neck=-8, head=-4, head_roll=4 * w,
             fr=flip_spec(42, -22 * math.sin(cyc(f, 24, 0.08))), fl=flip_spec(42, 22 * math.sin(cyc(f, 24, 0.08))),
             foot_r=stride_foot(u % 1.0), foot_l=stride_foot((u + 0.5) % 1.0))


def carve(s):
    """A carve to the left (s = 1) or right (s = -1); the code adds the rest of the lean."""
    def at(f):
        b = math.sin(cyc(f, 24))
        inner, outer = flip_spec(24, -12), flip_spec(62 + 3 * b, 10)
        fr, fl = (outer, inner) if s > 0 else (inner, outer)
        ri, ro = (12, -12)
        return P(lean=12, drop=0.08 + 0.006 * b, roll=-14 * s, sway=-0.03 * s, head_yaw=16 * s, neck=-6, head=-3,
                 head_roll=6 * s, fr=fr, fl=fl,
                 foot_r=foot_spec(y=-0.04 * s, roll=ri * s), foot_l=foot_spec(y=0.08 * s, roll=ro * s))
    return at


def back_base(f):
    b = math.sin(cyc(f, 48))
    return P(lean=6, drop=0.05 + 0.008 * b, neck_yaw=15, head_yaw=50, head=-4, head_roll=-6,
             fr=flip_spec(50 + 3 * b, 6), fl=flip_spec(50 - 3 * b, -8),
             foot_r=foot_spec(y=-0.05), foot_l=foot_spec(y=0.05))


def back_glide(f):
    return back_base(f)


def ccut_foot(p):
    """A C-cut while skating backward: the foot swings out and forward, then draws back in."""
    if p < 0.45:
        k = sm(p / 0.45)
        return foot_spec(x=0.14 * math.sin(math.pi * 0.5 * k), y=0.16 * k, yaw=-20 * math.sin(math.pi * k),
                         roll=12 * math.sin(math.pi * k))
    if p < 0.72:
        r = sm((p - 0.45) / 0.27)
        return foot_spec(x=0.14 * (1 - r), y=lerp(0.16, -0.04, r), yaw=-6 * (1 - r))
    g = (p - 0.72) / 0.28
    return foot_spec(y=-0.04 * (1 - g))


def back_stride(f):
    u = f / 24.0
    w = math.sin(cyc(f, 24, 0.1))
    p = back_base(f * 2)
    p.update(lean=9, drop=0.075, sway=-0.045 * w, roll=-6 * w,
             fr=flip_spec(52, 14 * math.sin(cyc(f, 24))), fl=flip_spec(52, -14 * math.sin(cyc(f, 24))),
             foot_r=ccut_foot(u % 1.0), foot_l=ccut_foot((u + 0.5) % 1.0))
    return p


def back_carve(s):
    def at(f):
        p = back_base(f * 2)
        p.update(roll=-12 * s, sway=-0.03 * s, drop=0.08,
                 foot_r=foot_spec(y=-0.04 * s, roll=12 * s), foot_l=foot_spec(y=0.06 * s, roll=-12 * s))
        inner, outer = flip_spec(28, 0), flip_spec(64, 8)
        p["fr"], p["fl"] = (outer, inner) if s > 0 else (inner, outer)
        return p
    return at


TURN_FRAMES = 16


def turn(start, end):
    """A step turn of half a circle to the left: holds 3 frames, turns over 10, holds 3."""
    def at(f):
        k = sm((f - 3) / 9.0)
        p = mix(start(0), end(0), k)
        lift = math.sin(math.pi * min(1.0, max(0.0, (f - 3) / 9.0)))
        p["yaw"] = 180 * k
        p["byaw"] += 18 * lift
        p["head_yaw"] += 30 * lift
        p["drop"] = p["drop"] * (1 - 0.6 * lift)
        p["fr"] = flip_spec(lerp(p["fr"]["spread"], 62, lift), p["fr"]["sweep"])
        p["fl"] = flip_spec(lerp(p["fl"]["spread"], 62, lift), p["fl"]["sweep"])
        first = math.sin(math.pi * min(1.0, max(0.0, (f - 3) / 5.0)))
        second = math.sin(math.pi * min(1.0, max(0.0, (f - 7) / 5.0)))
        p["foot_l"]["z"] += 0.05 * first
        p["foot_r"]["z"] += 0.05 * second
        return p
    return at


def stop(s):
    """Hockey stop: the penguin swings side-on (s = 1 to the left), sinks and leans back off its
    sliding blades, then comes up a little."""
    def at(f):
        k = sm((f - 2) / 5.0)
        settle = sm((f - 8) / 6.0)
        p = mix(glide(0), glide(0), 0)
        travel = s       # the side the old way of travel is now on: +x for both
        p.update(yaw=90 * s * k, drop=lerp(0.045, 0.16, k) - 0.08 * settle, lean=lerp(10, 16, k),
                 roll=-20 * k * (1 - 0.6 * settle), sway=-0.06 * k,
                 neck=-4, head=-4, head_yaw=lerp(0, -30, k),
                 fr=flip_spec(lerp(40, 70, k), lerp(-6, 22, k)), fl=flip_spec(lerp(40, 66, k), lerp(-6, 18, k)),
                 foot_r=foot_spec(x=0.03 * k, y=0.06 * k, roll=20 * k * (1 - 0.5 * settle)),
                 foot_l=foot_spec(x=-0.03 * k, y=-0.06 * k, roll=-20 * k * (1 - 0.5 * settle)))
        return p
    return at


def tight(p, k):
    """Pulls the flippers in to the chest and crosses the feet (the air position), by k."""
    p = dict(p)
    p["fr"] = {kk: lerp(p["fr"][kk], v, k) for kk, v in flip_spec(9, 18, 0).items()}
    p["fl"] = {kk: lerp(p["fl"][kk], v, k) for kk, v in flip_spec(9, 18, 0).items()}
    fr, fl = dict(p["foot_r"]), dict(p["foot_l"])
    for key, v in foot_spec(x=-0.10, y=0.04, z=0.05, pitch=18).items():
        fr[key] = lerp(fr[key], v, k)
    for key, v in foot_spec(x=0.02, y=-0.02, z=0.0, pitch=22).items():
        fl[key] = lerp(fl[key], v, k)
    p["foot_r"], p["foot_l"] = fr, fl
    p["lean"] = lerp(p["lean"], 0, k)
    p["drop"] = lerp(p["drop"], -0.02, k)
    p["head"] = lerp(p["head"], -6, k)
    p["head_yaw"] = lerp(p["head_yaw"], 20, k)
    p["neck_yaw"] = lerp(p["neck_yaw"], 0, k)
    p["roll"] = lerp(p["roll"], 0, k)
    p["sway"] = lerp(p["sway"], 0, k)
    p["byaw"] = lerp(p["byaw"], 0, k)
    return p


def landing_pose(arm_up):
    """Landing backward on the right blade, the left leg stretched out behind, flippers wide."""
    fl = flip_spec(70, 4) if not arm_up else flip_spec(110, 10)
    return P(lean=14, drop=0.07, neck=-8, head=-6, head_yaw=10, fr=flip_spec(70, 4), fl=fl,
             foot_r=foot_spec(x=0.04, roll=-6), foot_l=foot_spec(x=0.04, y=-0.30, z=0.14, pitch=30, yaw=10))


def takeoff(kind):
    def at(f):
        k = f / 7.0
        if kind == "axel":
            base = glide(0)
            crouch = math.sin(math.pi * min(1.0, k / 0.75))
            kick = sm((k - 0.55) / 0.45)
            p = dict(base)
            p.update(drop=lerp(0.05, 0.14, crouch) - 0.10 * kick, lean=lerp(10, 18, crouch) - 10 * kick,
                     neck=-6, head=-4,
                     fr=flip_spec(lerp(40, 30, crouch), lerp(-6, -40, crouch) + 80 * kick),
                     fl=flip_spec(lerp(40, 30, crouch), lerp(-6, -40, crouch) + 80 * kick),
                     foot_r=foot_spec(y=0.03 + 0.20 * kick, z=0.16 * kick, pitch=-10 * kick),
                     foot_l=foot_spec(y=-0.03, roll=8 * crouch))
            return p
        base = back_glide(0)
        crouch = math.sin(math.pi * min(1.0, k / 0.8))
        rise = sm((k - 0.6) / 0.4)
        p = dict(base)
        if kind == "toe_loop":
            p.update(drop=lerp(0.05, 0.13, crouch) - 0.08 * rise, lean=lerp(6, 16, crouch),
                     fr=flip_spec(lerp(50, 30, crouch), lerp(6, -30, crouch) + 70 * rise),
                     fl=flip_spec(lerp(50, 30, crouch), lerp(-8, -30, crouch) + 70 * rise),
                     foot_r=foot_spec(y=-0.02, roll=6 * crouch),
                     foot_l=foot_spec(y=lerp(0.05, -0.28, sm(k / 0.55)), z=0.04 * (1 - sm(k / 0.55)),
                                      pitch=lerp(0, 40, sm(k / 0.55))))
        else:   # salchow: the free leg sweeps round from behind to in front, the body winds against it
            sweep = sm(k)
            p.update(drop=lerp(0.05, 0.14, crouch) - 0.09 * rise, lean=lerp(6, 14, crouch),
                     byaw=-22 * crouch, roll=6 * crouch,
                     fr=flip_spec(lerp(50, 34, crouch), -20 * crouch + 60 * rise),
                     fl=flip_spec(lerp(50, 34, crouch), 20 * crouch + 60 * rise),
                     foot_l=foot_spec(roll=10 * crouch),
                     foot_r=foot_spec(x=lerp(0.18, -0.06, sweep), y=lerp(-0.22, 0.14, sweep),
                                      z=0.06 * math.sin(math.pi * sweep)))
        return p
    return at


def air(kind, frames, turns):
    """The jump's flight: holds 2 frames, pulls in and turns (turns x 360 degrees left), opens
    out for the landing over the last frames, which hold the turn."""
    start = takeoff(kind)(7)
    land = landing_pose(kind == "toe_loop")
    land["follow"] = True
    open_at = frames - 5

    def at(f):
        k_in = sm((f - 1) / 3.0)
        k_out = sm((f - open_at) / 4.0)
        k_turn = (f - 2) / float(open_at - 1)
        k_turn = min(1.0, max(0.0, k_turn))
        spin = 0.5 - 0.5 * math.cos(math.pi * k_turn)       # eases in and out
        p = tight(start, k_in)
        p["follow"] = True
        p = mix(p, land, k_out)
        p["follow"] = True
        p["yaw"] = 360 * turns * spin
        return p
    return at


def land(kind):
    def at(f):
        k = f / 11.0
        p = landing_pose(kind == "toe_loop")
        absorb = math.sin(math.pi * min(1.0, k / 0.45))
        p["drop"] += 0.07 * absorb
        p["lean"] += 6 * absorb
        p["foot_l"]["z"] -= 0.04 * absorb
        return mix(p, back_glide(0), sm((k - 0.6) / 0.4))
    return at


def spin_pose(k_up):
    p = glide(0)
    p = mix(p, P(lean=0, drop=0.01, head=-3,
                 fr=flip_spec(112, 18), fl=flip_spec(112, 18),
                 foot_r=foot_spec(x=-0.02), foot_l=foot_spec(x=-0.12, y=0.05, z=0.20, pitch=30, yaw=-10)), k_up)
    return p


def spin_in(f):
    n = max(0, f - 2)
    p = spin_pose(sm(f / 10.0))
    p["yaw"] = 0.5 * 5.0 * n * n
    return p


def spin_loop(f):
    p = spin_pose(1.0)
    p["yaw"] = 45.0 * f
    p["drop"] += 0.005 * math.sin(cyc(f, 8))
    return p


def spin_out(f):
    n = min(9, f)
    p = spin_pose(1.0 - sm(f / 10.0))
    p["yaw"] = 45.0 * n - 0.5 * 5.0 * n * n
    return p


def fall(f):
    if f < 6:
        w = math.sin(f * 1.7)
        return P(lean=-4 + 6 * w, roll=10 * w, drop=0.03, head=-8 * w, head_yaw=12 * w,
                 fr=flip_spec(80 + 30 * w, 30 * w), fl=flip_spec(80 - 30 * w, -30 * w),
                 foot_r=foot_spec(y=0.05 * w, z=0.03 * max(0, w)), foot_l=foot_spec(y=-0.05 * w, z=0.03 * max(0, -w)))
    k = sm((f - 6) / 7.0)
    bounce = 0.03 * math.sin(math.pi * min(1.0, max(0.0, (f - 13) / 5.0)))
    sit = P(lean=-24, drop=0.30 - bounce, head=10, neck=6, fr=flip_spec(58, -30), fl=flip_spec(58, -30),
            foot_r=foot_spec(x=0.03, y=0.26, z=0.10, pitch=-35, yaw=15),
            foot_l=foot_spec(x=0.03, y=0.24, z=0.10, pitch=-35, yaw=15))
    return mix(fall(5), sit, k)


def get_up(f):
    k = f / 19.0
    sit = fall(19)
    lean_in = P(lean=26, drop=0.16, head=-10, fr=flip_spec(40, 30), fl=flip_spec(40, 30),
                foot_r=foot_spec(y=0.05), foot_l=foot_spec(y=-0.02))
    if k < 0.5:
        return mix(sit, lean_in, sm(k / 0.5))
    return mix(lean_in, idle(0), sm((k - 0.5) / 0.5))


def build_clips():
    make_clip("idle", 48, idle, True)
    make_clip("glide", 48, glide, True)
    make_clip("stride", 24, stride, True)
    make_clip("carve_l", 24, carve(1), True)
    make_clip("carve_r", 24, carve(-1), True)
    make_clip("back_glide", 48, back_glide, True)
    make_clip("back_stride", 24, back_stride, True)
    make_clip("back_carve_l", 24, back_carve(1), True)
    make_clip("back_carve_r", 24, back_carve(-1), True)
    make_clip("turn_fb", TURN_FRAMES, turn(glide, back_glide), False)
    make_clip("turn_bf", TURN_FRAMES, turn(back_glide, glide), False)
    make_clip("stop", 16, stop(1), False)
    make_clip("stop_back", 16, stop(-1), False)
    for kind, frames, turns in (("axel", 18, 1.5), ("toe_loop", 14, 1.0), ("salchow", 14, 1.0)):
        make_clip(kind + "_takeoff", 8, takeoff(kind), False)
        make_clip(kind + "_air", frames, air(kind, frames, turns), False)
        make_clip(kind + "_land", 12, land(kind), False)
    make_clip("spin_in", 12, spin_in, False)
    make_clip("spin", 8, spin_loop, True)
    make_clip("spin_out", 12, spin_out, False)
    make_clip("fall", 20, fall, False)
    make_clip("get_up", 20, get_up, False)


# ------------------------------------------------------------------ checks

def dominant(ob):
    names = {g.index: g.name for g in ob.vertex_groups}
    out = []
    for v in ob.data.vertices:
        best = max(v.groups, key=lambda g: g.weight, default=None)
        out.append(names[best.group] if best else "")
    return out


def check_clips():
    owner = dominant(body_ob)
    torso_bones = {"body", "neck", "head", "nape", "tail", "root"}
    me = body_ob.data
    torso_faces = [p for p in me.polygons if all(owner[i] in torso_bones for i in p.vertices)]
    flip_verts = [i for i, o in enumerate(owner) if o.startswith("flipper")]
    worst = []
    base = None
    for name, last, loop in [("REST", 0, False)] + CLIPS:
        rig.animation_data.action = bpy.data.actions.get(name)
        if name == "REST":
            for pb in rig.pose.bones:
                pb.matrix_basis = Matrix.Identity(4)
        deep, low = 0, 0.0
        for f in range(0, last + 1):
            bpy.context.scene.frame_set(f)
            dg = bpy.context.evaluated_depsgraph_get()
            ev = body_ob.evaluated_get(dg)
            em = ev.to_mesh()
            pts = [v.co.copy() for v in em.vertices]
            ev.to_mesh_clear()
            tree = BVHTree.FromPolygons(pts, [list(p.vertices) for p in torso_faces])
            inside = 0
            for i in flip_verts:
                c, hits, start = pts[i], 0, pts[i]
                d = Vector((0.0123, 0.0071, 1.0)).normalized()
                while hits < 20:
                    h = tree.ray_cast(start, d, 3.0)
                    if h[0] is None:
                        break
                    hits += 1
                    start = h[0] + d * 1e-5
                if hits % 2 == 1:
                    inside += 1
            deep = max(deep, inside)
            if name in ("idle", "glide", "stride", "carve_l", "carve_r", "back_glide", "back_stride", "stop"):
                for sk in SKATES:
                    es = sk.evaluated_get(dg)
                    sm_ = es.to_mesh()
                    low = min(low, min(v.co.z for v in sm_.vertices) - BLADE_BOTTOM)
                    es.to_mesh_clear()
        print(f"CLIP {name}: flipper points inside the torso, worst frame {deep}; blade below the ice {low * 1000:.1f} mm")
        worst.append(deep)
    rig.animation_data.action = None
    for sk in SKATES:
        print(f"SKATE {sk.name}: inside-out faces {inside_out(sk)}")


def main():
    build_clips()
    if CHECK:
        check_clips()
    rig.animation_data.action = bpy.data.actions["idle"]
    bpy.context.scene.frame_set(0)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "blend", "penguin_skater.blend"), check_existing=False)
    rig.animation_data.action = None
    out = os.path.join(ROOT, "models", "penguin", "penguin_skater.glb")
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB",
                              export_animations=True, export_animation_mode="ACTIONS",
                              export_force_sampling=True, export_optimize_animation_size=False,
                              export_def_bones=False, export_yup=True, export_image_format="AUTO")
    print("CLIPS", len(CLIPS), "BLADE_BOTTOM", BLADE_BOTTOM)
    print("BUILT", out)


main()
