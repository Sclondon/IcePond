"""The skating penguin: Fish & Slips' gentoo (its body, rig and clothes, copied into
blend/penguin_gentoo_source.blend; the original there is never touched), sliding on its bare
feet (no skates: the user, 2026-12-19, "They shouldnt be wearing skates"), with every skating
clip and the snow waddle keyframed on its rig.

    blender -b blend/penguin_gentoo_source.blend --python tools/build_skater.py [-- --check]
    blender -b blend/species/penguin_<kind>_source.blend --python tools/build_skater.py -- --kind=<kind>

Saves blend/penguin_skater.blend (editable) and models/penguin/penguin_skater.glb. The version
with skates is retired in blend/retired/ and models/penguin/retired/.
--check also prints, for every clip, flipper points found inside the torso, how far the feet
go below the ice, and hat/earmuff points inside the head; and checks the clothes for
inside-out faces.

Clothes (the user: "earmuffs beanies or scarves but no sweaters"): scarf, earmuffs, beanie,
beanie_bobble, each its own mesh on the clothes material (the code toggles them by name and
colours each with the cel shader's pattern). Fish & Slips' jumper, goggles and cape stay in
the source blend, unused.

Axes are Blender's: x to the penguin's right, +y forward (Godot -Z), z up. The soles rest at
GROUND, which is where the ice is; the game puts the model that far above the ice
(MODEL_LIFT, printed at the end).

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
# Which kind of penguin (all of Fish & Slips' kinds: the user, 2026-12-19, "we should have all penguin
# types"). The gentoo writes penguin_skater.blend/.glb; the others only their .glb (the editable form is
# their source blend plus this script: a built blend is 17 MB each).
KIND = next((a[7:] for a in sys.argv if a.startswith("--kind=")), "gentoo")
SUFFIX = "" if KIND == "gentoo" else "_" + KIND
FPS = 24
GROUND = -0.70
TURNOUT = 18.0      # degrees the feet point out at rest; the clips straighten them
FOOT_ROLL = 0.3     # bare feet slide flat: edge rolls from the skate poses are cut to this much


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

KEEP = {"penguin", "scarf", "earmuffs", "hat", "penguin_rig",
        "crest", "crest_tucked_hat", "crest_tucked_band"}     # not jumper, goggles, cape, skeleton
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


# ------------------------------------------------------------------ the clothes

def loose_pieces(bm):
    """The vertex sets of a bmesh's loose parts."""
    left, out = set(bm.verts), []
    while left:
        seed = left.pop()
        piece, todo = {seed}, [seed]
        while todo:
            v = todo.pop()
            for e in v.link_edges:
                o = e.other_vert(v)
                if o not in piece:
                    piece.add(o)
                    todo.append(o)
        left -= piece
        out.append(piece)
    return out


def make_beanies():
    """Fish & Slips' hat is a beanie with a bobble: kept as beanie_bobble, and a copy without the
    bobble and its stem (the loose parts weighted to bobble_1) as beanie."""
    hat = bpy.data.objects["hat"]
    hat.name = "beanie_bobble"
    hat.data.name = "beanie_bobble"
    plain = hat.copy()
    plain.data = hat.data.copy()
    plain.name = "beanie"
    plain.data.name = "beanie"
    bpy.context.collection.objects.link(plain)
    gi = plain.vertex_groups["bobble_1"].index
    bm = bmesh.new()
    bm.from_mesh(plain.data)
    deform = bm.verts.layers.deform.verify()
    gone = [v for piece in loose_pieces(bm) if any(v[deform].get(gi, 0.0) > 0.0 for v in piece) for v in piece]
    bmesh.ops.delete(bm, geom=gone, context="VERTS")
    bm.to_mesh(plain.data)
    bm.free()
    return [plain, hat]


CLOTHES = [bpy.data.objects["scarf"], bpy.data.objects["earmuffs"]] + make_beanies()
HEAD_WEAR = [o for o in CLOTHES if o.name in ("earmuffs", "beanie", "beanie_bobble")]
FOOT_VERTS = None   # set in check_clips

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
            @ about((0, 0, GROUND), ry(p["roll"]))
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
        q = (rz(-s * ft["yaw"]) @ rx(-ft["pitch"]) @ ry(-s * ft["roll"] * FOOT_ROLL) @ rz(s * TURNOUT))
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


FOOT_OWNER = None


def foot_lows():
    """The lowest point of each foot (the body's points owned by foot_r / foot_l) as posed now."""
    global FOOT_OWNER
    if FOOT_OWNER is None:
        names = {g.index: g.name for g in body_ob.vertex_groups}
        FOOT_OWNER = {}
        for v in body_ob.data.vertices:
            best = max(v.groups, key=lambda g: g.weight, default=None)
            if best and names[best.group] in ("foot_r", "foot_l"):
                FOOT_OWNER[v.index] = names[best.group][-1]
    bpy.context.view_layer.update()
    ev = body_ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    em = ev.to_mesh()
    low = {"r": 9.0, "l": 9.0}
    for i, tag in FOOT_OWNER.items():
        low[tag] = min(low[tag], em.vertices[i].co.z)
    ev.to_mesh_clear()
    return low


def pose_on_ice(p):
    """Poses p, then lifts any foot whose sole went below the ice so it just touches (bare feet
    can't dig in the way a blade's edge did). Feet off the ice are left alone."""
    act = rig.animation_data.action
    rig.animation_data.action = None      # so the keys already made don't overwrite the pose
    try:
        apply(p)
        for _ in range(3):
            low = foot_lows()
            fix = {t: GROUND - z for t, z in low.items() if z < GROUND - 0.0003}
            if not fix:
                return
            p = dict(p)
            for tag, dz in fix.items():
                p["foot_" + tag] = dict(p["foot_" + tag], z=p["foot_" + tag]["z"] + dz)
            apply(p)
    finally:
        rig.animation_data.action = act


def make_clip(name, frames, at, loop):
    """frames: how many; at(f) gives the pose spec at frame f. A looping clip's last key is its first."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data.action = act
    LAST_Q.clear()
    last = frames if loop else frames - 1
    for f in range(0, last + 1):
        pose_on_ice(at(f % frames if loop and f == frames else f) if not loop else at(f))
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


def stride_foot(p, out=0.13, back=0.20, lift=0.07, fore=0.08):
    """One foot's push through the stride, p 0..1: push out and back, lift and swing in, glide.
    The push is always the first 0.4 of the foot's cycle (the game times its pushes to it)."""
    if p < 0.4:
        k = sm(p / 0.4)
        return foot_spec(x=out * k, y=-back * k, yaw=28 * k, roll=12 * math.sin(math.pi * min(1.0, p / 0.36)))
    if p < 0.62:
        r = (p - 0.4) / 0.22
        s = sm(r)
        return foot_spec(x=out * (1 - s), y=lerp(-back, fore, s), z=lift * math.sin(math.pi * r), yaw=28 * (1 - s),
                         pitch=12 * math.sin(math.pi * r))
    g = (p - 0.62) / 0.38
    return foot_spec(y=fore * (1 - g))


def stride(f):
    u = f / 24.0
    w = math.sin(cyc(f, 24, 0.05))
    return P(lean=16 + 2 * abs(w), drop=0.07, sway=-0.05 * w, roll=-7 * w, byaw=6 * math.sin(cyc(f, 24)),
             neck=-8, head=-4, head_roll=4 * w,
             fr=flip_spec(42, -22 * math.sin(cyc(f, 24, 0.08))), fl=flip_spec(42, 22 * math.sin(cyc(f, 24, 0.08))),
             foot_r=stride_foot(u % 1.0), foot_l=stride_foot((u + 0.5) % 1.0))


def stride_fast(f):
    """Striding at speed (after Liquid Metal's speed-skater lunge): long pushes far out to the
    side, a deep crouch with the weight swung over the gliding foot, flippers swinging back
    behind rather than pumping. Same 24-frame timing as stride so the two blend in step; the
    game slows its cadence at speed, so each push is held into a long glide."""
    u = f / 24.0
    w = math.sin(cyc(f, 24, 0.05))
    swing = math.sin(cyc(f, 24, 0.08))
    return P(lean=26 + 3 * abs(w), drop=0.12, sway=-0.08 * w, roll=-10 * w, byaw=9 * math.sin(cyc(f, 24)),
             neck=-16, head=-10, head_roll=5 * w,
             fr=flip_spec(30, 38 + 16 * swing, 10), fl=flip_spec(30, 38 - 16 * swing, 10),
             foot_r=stride_foot(u % 1.0, out=0.19, back=0.28, lift=0.09, fore=0.10),
             foot_l=stride_foot((u + 0.5) % 1.0, out=0.19, back=0.28, lift=0.09, fore=0.10))


def dig_foot(p):
    """A run-up step from a standstill: a short quick dig back with the toes turned out (duck
    feet), then the foot picked well up and stamped down ahead. Same timing as stride_foot (the
    push in the first 0.4), so the game's pushes land with it."""
    if p < 0.4:
        k = sm(p / 0.4)
        return foot_spec(x=0.07 * k, y=lerp(0.06, -0.14, k), yaw=40, pitch=-14 * math.sin(math.pi * k),
                         roll=8 * math.sin(math.pi * k))
    r = (p - 0.4) / 0.6
    s = sm(r)
    return foot_spec(x=0.07 * (1 - s), y=lerp(-0.14, 0.06, s), z=0.11 * math.sin(math.pi * r), yaw=40,
                     pitch=-20 * math.sin(math.pi * r))


def stride_dig(f):
    """The run-up (the user: a run start to get up to speed, as in Liquid Metal): from a standstill
    it scrambles, leaning well forward, toes out, quick short digs, the flippers pumping hard
    against the legs. The game blends it in by effort (1 from a standstill, 0 at speed) and plays
    the stride far quicker at first, so it reads as a driving run-up that settles into the glide."""
    u = f / 24.0
    w = math.sin(cyc(f, 24, 0.05))
    pump = math.sin(cyc(f, 24, 0.02))
    return P(lean=30 + 3 * abs(w), drop=0.09 + 0.02 * abs(w), sway=-0.035 * w, roll=-6 * w,
             byaw=10 * math.sin(cyc(f, 24)), neck=-14, head=-6, head_roll=3 * w,
             fr=flip_spec(46, -62 * pump, 6), fl=flip_spec(46, 62 * pump, 6),
             foot_r=dig_foot(u % 1.0), foot_l=dig_foot((u + 0.5) % 1.0))


def back_dig(f):
    """Backward run-up: short quick C-cut digs (ccut_foot made small and lifted higher), sat lower
    and further over them, the flippers pumping hard against the legs, looking back."""
    u = f / 24.0
    w = math.sin(cyc(f, 24, 0.1))
    pump = math.sin(cyc(f, 24))
    p = back_base(f * 2)
    p.update(lean=20 + 2 * abs(w), drop=0.15, sway=-0.05 * w, roll=-7 * w,
             fr=flip_spec(56, 46 * pump, 4), fl=flip_spec(56, -46 * pump, 4),
             foot_r=ccut_foot(u % 1.0, out=0.13, fore=0.11, lift=0.07),
             foot_l=ccut_foot((u + 0.5) % 1.0, out=0.13, fore=0.11, lift=0.07))
    return p


def tuck(s):
    """The tucked glide at top speed: crouched low, flippers swept back along the body, feet
    together; s = 1 carving left, -1 right, 0 straight (the code blends these by turn and speed)."""
    def at(f):
        b = math.sin(cyc(f, 48))
        return P(lean=32 + 1.5 * b, drop=0.15 + 0.005 * b, roll=-16 * s, sway=-0.035 * s, neck=-22, head=-14,
                 head_yaw=10 * s, head_roll=5 * s,
                 fr=flip_spec(16 + (10 if s > 0 else 0), 46, 12), fl=flip_spec(16 + (10 if s < 0 else 0), 46, 12),
                 foot_r=foot_spec(x=-0.01, y=0.02 - 0.04 * s, roll=12 * s),
                 foot_l=foot_spec(x=-0.01, y=-0.02 + 0.06 * s, roll=-12 * s))
    return at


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


# Skating backward, after how it is taught (hockey and figure skating guides: knees well bent, sat
# low as if on a chair, chest up, looking back over a shoulder the way it goes; C-cuts carved out in
# front of the body, heel out and toe in, extended through the toe, the heel drawn back in under the
# body, a teardrop more than a C; the glide foot straight under the body, the weight over it; arms
# out for balance; backward crossovers in turns, the outside foot crossing in front, the inside one
# pushing out under the body). Reworked 2026-12-20 after the user: "His backwards skating animation
# is either broken or just so bad it doesn't even look like hes skating" (the old pose stood nearly
# upright with tiny foot moves hidden by the body).

def back_base(f):
    """Coasting backward: sat low, chest up, head turned right round over the left shoulder, flippers
    held out wide, feet a little apart and parallel."""
    b = math.sin(cyc(f, 48))
    return P(lean=13, drop=0.12 + 0.008 * b, neck_yaw=26, head_yaw=66, head=-6, head_roll=-8, byaw=10,
             fr=flip_spec(68 + 3 * b, 8), fl=flip_spec(68 - 3 * b, -6),
             foot_r=foot_spec(x=0.035, y=-0.02), foot_l=foot_spec(x=0.035, y=0.02))


def back_glide(f):
    return back_base(f)


def ccut_foot(p, out=0.21, fore=0.19, lift=0.035):
    """One foot's backward C-cut, p 0..1 (the push is the first 0.4, as the game times it): the heel
    swings out and the foot carves out in front of the body, toe turned in, pressing on its inside
    edge, extended through the toe; then the heel is drawn back in under the body, just clear of the
    ice, and it glides there."""
    if p < 0.4:
        k = sm(p / 0.4)
        return foot_spec(x=out * math.sin(math.pi * 0.5 * k), y=fore * k, yaw=-34 * math.sin(math.pi * min(1.0, k * 1.2)),
                         pitch=-10 * k, roll=16 * math.sin(math.pi * k))
    if p < 0.66:
        r = (p - 0.4) / 0.26
        s = sm(r)
        return foot_spec(x=out * (1 - s), y=lerp(fore, -0.02, s), z=lift * math.sin(math.pi * r), yaw=-8 * (1 - s),
                         pitch=-10 * (1 - s))
    g = (p - 0.66) / 0.34
    return foot_spec(x=0.02, y=-0.02 * (1 - g))


def back_stride(f):
    """Backward C-cuts, one foot then the other, the body swaying over the glide foot."""
    u = f / 24.0
    w = math.sin(cyc(f, 24, 0.1))
    p = back_base(f * 2)
    p.update(lean=15 + 2 * abs(w), drop=0.14 + 0.015 * abs(w), sway=-0.07 * w, roll=-9 * w,
             fr=flip_spec(66 + 6 * w, 10 * math.sin(cyc(f, 24))), fl=flip_spec(66 - 6 * w, -10 * math.sin(cyc(f, 24))),
             foot_r=ccut_foot(u % 1.0), foot_l=ccut_foot((u + 0.5) % 1.0))
    return p


def back_carve(s):
    """Coasting backward round a turn (s = 1 its left): leant in, the inside flipper low."""
    def at(f):
        p = back_base(f * 2)
        p.update(roll=-14 * s, sway=-0.035 * s, drop=0.13,
                 foot_r=foot_spec(x=0.03, y=-0.05 * s, roll=14 * s), foot_l=foot_spec(x=0.03, y=0.07 * s, roll=-14 * s))
        inner, outer = flip_spec(36, 0), flip_spec(74, 10)
        p["fr"], p["fl"] = (outer, inner) if s > 0 else (inner, outer)
        return p
    return at


def back_cross(s):
    """Backward crossovers round a turn (s = 1 its left): the outside foot steps across in front of
    the inside one; the inside foot pushes out from under the body toward the outside, then comes
    back under. Same 24-frame timing as back_stride (pushes in the first 0.4 of each half) so they
    blend in step; the game blends these in by how hard it turns."""
    def outside(p):
        # crossing: picked up and set down across in front, then drawn back out to the side
        if p < 0.4:
            k = sm(p / 0.4)
            return foot_spec(x=lerp(0.06, -0.10, k), y=lerp(-0.02, 0.10, k), z=0.07 * math.sin(math.pi * k),
                             yaw=-10 * k, roll=-10 * k)
        r = sm((p - 0.4) / 0.6)
        return foot_spec(x=lerp(-0.10, 0.06, r), y=lerp(0.10, -0.02, r), roll=-10 * (1 - r))

    def inside(p):
        # the under-push: out from under the body to the outside, on its outside edge, then back
        if p < 0.4:
            k = sm(p / 0.4)
            return foot_spec(x=lerp(0.02, -0.20, k), y=lerp(0.02, -0.06, k), roll=-14 * math.sin(math.pi * k),
                             yaw=12 * k)
        r = (p - 0.4) / 0.6
        e = sm(r)
        return foot_spec(x=lerp(-0.20, 0.02, e), y=lerp(-0.06, 0.02, e), z=0.05 * math.sin(math.pi * r), yaw=12 * (1 - e))

    def at(f):
        u = f / 24.0
        w = math.sin(cyc(f, 24, 0.1))
        p = back_base(f * 2)
        a, b = outside(u % 1.0), inside((u + 0.5) % 1.0)
        fo, fi = ("foot_r", "foot_l") if s > 0 else ("foot_l", "foot_r")
        p.update(lean=15, drop=0.14 + 0.01 * abs(w), roll=-15 * s - 3 * w, sway=-0.04 * s - 0.02 * w)
        p[fo], p[fi] = a, b
        inner, outer = flip_spec(40, -4), flip_spec(76, 12 + 8 * w)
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


AXELS = {"axel": 0.0, "axel2": 0.5, "axel3": 1.0}     # how big: the double and triple crouch and land deeper


def landing_pose(arm_up, big=0.0):
    """Landing on the right foot, the left leg stretched out behind, flippers wide.
    big (0..1): the triple's landing, deeper knees, flippers further out."""
    fl = flip_spec(70 + 20 * big, 4) if not arm_up else flip_spec(110, 10)
    return P(lean=14 + 5 * big, drop=0.07 + 0.05 * big, neck=-8, head=-6, head_yaw=10, fr=flip_spec(70 + 20 * big, 4),
             fl=fl, foot_r=foot_spec(x=0.04, roll=-6),
             foot_l=foot_spec(x=0.04, y=-0.30 - 0.04 * big, z=0.14, pitch=30, yaw=10))


def ready_pose():
    """Where every axel landing ends: gliding forward (whole turns: it faces the way it took off),
    knees bent and weight back, ready to go straight into the next takeoff (the game chains jumps
    off a landing)."""
    p = glide(0)
    p.update(drop=0.10, lean=12, fr=flip_spec(46, -10), fl=flip_spec(46, -10))
    return p


def takeoff(kind):
    def at(f):
        k = f / 7.0
        if kind in AXELS:
            big = AXELS[kind]
            base = glide(0)
            crouch = math.sin(math.pi * min(1.0, k / 0.75))
            kick = sm((k - 0.55) / 0.45)
            p = dict(base)
            p.update(drop=lerp(0.05, 0.14 + 0.03 * big, crouch) - 0.10 * kick, lean=lerp(10, 18, crouch) - 10 * kick,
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
    big = AXELS.get(kind, 0.0)
    land = landing_pose(kind == "toe_loop", big)
    land["follow"] = False     # feet placed from the root, as in the takeoff and landing clips
    open_at = frames - 5

    def at(f):
        k_in = sm((f - 1) / 3.0)
        k_out = sm((f - open_at) / 4.0)
        k_turn = (f - 2) / float(open_at - 1)
        k_turn = min(1.0, max(0.0, k_turn))
        spin = 0.5 - 0.5 * math.cos(math.pi * k_turn)       # eases in and out
        p = tight(start, k_in)
        if big > 0.0:       # higher and tighter: stretched tall, chin in, feet drawn up
            p["drop"] -= 0.04 * big * k_in
            p["head"] -= 6 * big * k_in
            p["foot_r"] = dict(p["foot_r"], z=p["foot_r"]["z"] + 0.04 * big * k_in)
        for t in ("foot_r", "foot_l"):      # the feet rise with the body when it stretches up
            p[t] = dict(p[t], z=p[t]["z"] + max(0.0, -p["drop"]))
        p["follow"] = False
        p = mix(p, land, k_out)
        p["follow"] = False
        p["yaw"] = 360 * turns * spin
        return p
    return at


def land(kind, frames=12):
    big = AXELS.get(kind, 0.0)

    def at(f):
        k = f / float(frames - 1)
        p = landing_pose(kind == "toe_loop", big)
        absorb = math.sin(math.pi * min(1.0, k / 0.45))
        p["drop"] += (0.07 + 0.04 * big) * absorb
        p["lean"] += (6 + 4 * big) * absorb
        p["foot_l"]["z"] -= 0.04 * absorb
        end = ready_pose() if kind in AXELS else back_glide(0)
        return mix(p, end, sm((k - 0.6) / 0.4))
    return at


def spin_pose(k_up):
    p = glide(0)
    p = mix(p, P(lean=0, drop=0.01, head=-3,
                 fr=flip_spec(94, 24), fl=flip_spec(94, 24),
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


def spin_attack(f):
    """The spin attack (the user: "more like marios spin attack with some oomph weight and effects";
    our own move): a quick coil and crouch the other way (frames 0-3), then the flippers whip out wide
    and the body springs up (3-7) as it whips round, reaching the spin's own speed (45 degrees a
    frame) by frame 5, ending in the spin pose so the held spin carries straight on."""
    crouch = P(lean=18, drop=0.13, neck=-10, head=-6, fr=flip_spec(14, 30, -10), fl=flip_spec(14, 30, -10),
               foot_r=foot_spec(x=0.03, yaw=6), foot_l=foot_spec(x=0.03, yaw=6))
    if f <= 3:
        k = sm(f / 3.0)
        p = mix(glide(0), crouch, k)
        p["yaw"] = -14 * k
        return p
    n = f - 3
    k = sm(n / 4.0)
    p = mix(crouch, spin_pose(1.0), k)
    whip = math.sin(math.pi * min(1.0, n / 5.0))
    for side in ("fr", "fl"):
        p[side] = flip_spec(lerp(p[side]["spread"], 112, whip), lerp(p[side]["sweep"], 4, whip), 0)
    p["drop"] -= 0.05 * whip
    p["head"] -= 6 * whip
    p["yaw"] = -14 + (11.25 * n * n if n <= 2 else 45 + 45 * (n - 2)) * (1 + 14 / 360.0)
    return p


def card_show(f):
    """A judge holds its score panel up over its head in both flippers (the user: "should just be
    square panels they hold over their head with both hands"): both flippers swing up and a little
    forward over frames 0-7, held high with a little bob to frame 48, down by 58; stands on the snow
    throughout, looking up and out at the ice under it. The game puts the panel's lower edge between
    the flipper tips."""
    up = sm(f / 7.0) * (1 - sm((f - 48) / 10.0))
    b = math.sin(cyc(f, 24))
    p = snow_idle(f)
    for side in ("fr", "fl"):
        p[side] = flip_spec(lerp(20, 152, up), lerp(4, -22, up), 0)
    p["head"] = lerp(p["head"], -4, up)
    p["head_yaw"] = lerp(p["head_yaw"], 0, up)
    p["lean"] = lerp(p["lean"], -3, up)
    p["drop"] += 0.006 * b * up
    p["roll"] = lerp(p["roll"], 0, up)
    p["sway"] = lerp(p["sway"], 0, up)
    return p


BELLY_LIFT = None


def belly_lift():
    """How far a penguin lying on its belly (lean 84) must be raised so its belly just rests on the
    ice: posed once, the lowest point of the body (not flippers or feet) measured, per kind."""
    global BELLY_LIFT
    if BELLY_LIFT is None:
        names = {g.index: g.name for g in body_ob.vertex_groups}
        own = []
        for v in body_ob.data.vertices:
            best = max(v.groups, key=lambda g: g.weight, default=None)
            if best and not names[best.group].startswith(("flipper", "foot")):
                own.append(v.index)
        act = rig.animation_data.action
        rig.animation_data.action = None
        apply(P(lean=84, follow=True, head=44, neck=22))
        bpy.context.view_layer.update()
        ev = body_ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
        em = ev.to_mesh()
        low = min(em.vertices[i].co.z for i in own)
        ev.to_mesh_clear()
        rig.animation_data.action = act
        BELLY_LIFT = GROUND - low + 0.01
        print("BELLY LIFT", round(BELLY_LIFT, 3))
    return BELLY_LIFT


def belly(f, side=0.0):
    """Sliding on its belly (the user's batch 4 brief via the coordinator): lying flat, head up
    looking ahead, flippers swept back along its sides, feet trailing together; a slow wiggle of
    the feet. side +1 leans into a left turn (rolls left, the inside flipper out as a rudder)."""
    w = math.sin(cyc(f, 24))
    b = math.sin(cyc(f, 24, 0.25))
    p = P(lean=84, drop=-belly_lift() + 0.004 * b, roll=-14 * side, head=44 + 2 * b, neck=22,
          head_yaw=10 * side, follow=True,
          fr=flip_spec(lerp(8, 48, max(0.0, -side)), 60 + 4 * b), fl=flip_spec(lerp(8, 48, max(0.0, side)), 60 + 4 * b),
          foot_r=foot_spec(x=-0.04, z=0.03 + 0.03 * max(0.0, w), pitch=-40), foot_l=foot_spec(x=-0.04, z=0.03 + 0.03 * max(0.0, -w), pitch=-40),
          tail=-10)
    return p


def belly_dive(f):
    """From a glide, a crouch and a dive forward onto the belly (10 frames)."""
    k = f / 9.0
    crouch = math.sin(math.pi * min(1.0, k / 0.4))
    lie = sm((k - 0.2) / 0.7)
    p = glide(0)
    p["drop"] += 0.08 * crouch
    p["lean"] += 14 * crouch
    p["fr"] = flip_spec(lerp(p["fr"]["spread"], 70, crouch), lerp(p["fr"]["sweep"], -40, crouch))
    p["fl"] = flip_spec(lerp(p["fl"]["spread"], 70, crouch), lerp(p["fl"]["sweep"], -40, crouch))
    out = mix(p, belly(0), lie)
    out["follow"] = lie > 0.3
    return out


def belly_up(f):
    """Pops back up off the belly with a push of the flippers, onto its feet gliding (12 frames)."""
    k = f / 11.0
    push = math.sin(math.pi * min(1.0, k / 0.5))
    p = belly(0)
    p["fr"] = flip_spec(lerp(18, 40, push), lerp(70, 10, push))
    p["fl"] = flip_spec(lerp(18, 40, push), lerp(70, 10, push))
    end = glide(0)
    out = mix(p, end, sm((k - 0.15) / 0.75))
    out["follow"] = k < 0.5
    return out


def sled_sit(f):
    """Sitting on a sled (the game lifts it onto the seat): bottom down, feet out in front braced,
    flippers forward holding on, a gentle rock."""
    b = math.sin(cyc(f, 48))
    return P(lean=-18 + 2 * b, drop=0.30, head=6 - 2 * b, neck=4, roll=1.5 * b,
             fr=flip_spec(40, -38), fl=flip_spec(40, -38),
             foot_r=foot_spec(x=0.04, y=0.26, z=0.08, pitch=-30, yaw=10),
             foot_l=foot_spec(x=0.04, y=0.26, z=0.08, pitch=-30, yaw=10))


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


# ------------------------------------------------------------------ on snow: walking, not skating

def snow_idle(f):
    """Standing on snow: weight shifting slowly from foot to foot, flippers a little out."""
    w = math.sin(cyc(f, 64))
    b = math.sin(cyc(f, 32, 0.1))
    return P(lean=3, drop=0.008 + 0.004 * b, roll=-2.5 * w, sway=-0.012 * w, head=-2 + 1.5 * b,
             head_yaw=6 * math.sin(cyc(f, 64, 0.3)), head_roll=1.5 * w,
             fr=flip_spec(20 + 2 * b, 4), fl=flip_spec(20 + 2 * b, 4),
             foot_r=foot_spec(yaw=12, x=0.01), foot_l=foot_spec(yaw=12, x=0.01))


def waddle_foot(p, step, lift):
    """One foot through a waddle cycle (p 0..1): it swings forward, lifted a little, over the
    first half while the other foot bears the weight, then stands and slides back under the
    body over the second half. The root stays put; the game moves the penguin."""
    if p < 0.5:
        r = p / 0.5
        return foot_spec(y=lerp(-step, step, sm(r)), z=lift * math.sin(math.pi * r), yaw=8,
                         pitch=-8 * math.sin(math.pi * r))
    r = (p - 0.5) / 0.5
    return foot_spec(y=lerp(step, -step, r), yaw=8)


def waddle_gait(n, rock, step, lift, spread, lean, bob):
    """The penguin waddle: the body rocks over whichever foot is down, short steps, flippers out
    for balance and swinging a little against the rock. n frames per cycle (two steps)."""
    def at(f):
        u = f / float(n)
        w = math.sin(cyc(f, n))          # + while the right foot swings (weight on the left)
        up_ = abs(math.sin(cyc(f, n)))    # highest over the standing foot
        return P(lean=lean, drop=bob * (1.0 - up_) + 0.005, roll=-rock * w, sway=-0.035 * w * rock / 10.0,
                 byaw=5 * math.sin(cyc(f, n, 0.25)), head_roll=0.6 * rock * w, head=-3,
                 fr=flip_spec(spread + 6 * up_, 10 * w), fl=flip_spec(spread + 6 * up_, -10 * w),
                 foot_r=waddle_foot(u % 1.0, step, lift), foot_l=waddle_foot((u + 0.5) % 1.0, step, lift))
    return at


WADDLE_N = 16          # 0.67 s a cycle
WADDLE_RUN_N = 12      # 0.5 s
# How fast each clip's standing foot slides back under the body (m/s): the clip's own walking
# speed. The game plays them faster or slower so this matches its real speed (no foot slide).
#   speed = 2 * step / (half a cycle)
waddle = waddle_gait(WADDLE_N, rock=10, step=0.11, lift=0.045, spread=30, lean=5, bob=0.02)
waddle_run = waddle_gait(WADDLE_RUN_N, rock=14, step=0.15, lift=0.065, spread=48, lean=12, bob=0.03)
print("WADDLE SPEEDS walk %.3f run %.3f" % (2 * 0.11 / (WADDLE_N / 2 / FPS), 2 * 0.15 / (WADDLE_RUN_N / 2 / FPS)))


def hop_crouch(k):
    p = snow_idle(0)
    p.update(drop=0.008 + 0.10 * k, lean=3 + 10 * k, fr=flip_spec(20 + 10 * k, -20 * k), fl=flip_spec(20 + 10 * k, -20 * k))
    return p


def hop_takeoff(f):
    """A plain two-footed hop: crouch, then spring (no turn)."""
    k = f / 5.0
    p = hop_crouch(math.sin(math.pi * min(1.0, k / 0.7)))
    rise = sm((k - 0.6) / 0.4)
    p["drop"] -= 0.05 * rise
    p["fr"] = flip_spec(lerp(p["fr"]["spread"], 60, rise), lerp(p["fr"]["sweep"], 25, rise))
    p["fl"] = flip_spec(lerp(p["fl"]["spread"], 60, rise), lerp(p["fl"]["sweep"], 25, rise))
    return p


def hop_air(f):
    b = math.sin(cyc(f, 8))
    p = snow_idle(0)
    p.update(drop=-0.04, lean=2, head=-5, fr=flip_spec(62 + 6 * b, 22), fl=flip_spec(62 + 6 * b, 22),
             foot_r=foot_spec(z=0.07, pitch=12, yaw=12), foot_l=foot_spec(z=0.07, pitch=12, yaw=12))
    return p


def hop_land(f):
    k = f / 7.0
    absorb = math.sin(math.pi * min(1.0, k / 0.5))
    p = hop_crouch(0.7 * absorb)
    p["fr"] = flip_spec(lerp(45, 20, sm(k)), 0)
    p["fl"] = flip_spec(lerp(45, 20, sm(k)), 0)
    return mix(p, snow_idle(0), sm((k - 0.6) / 0.4))


def build_clips():
    make_clip("idle", 48, idle, True)
    make_clip("glide", 48, glide, True)
    make_clip("stride", 24, stride, True)
    make_clip("stride_fast", 24, stride_fast, True)
    make_clip("stride_dig", 24, stride_dig, True)
    make_clip("tuck", 48, tuck(0), True)
    make_clip("tuck_l", 48, tuck(1), True)
    make_clip("tuck_r", 48, tuck(-1), True)
    make_clip("carve_l", 24, carve(1), True)
    make_clip("carve_r", 24, carve(-1), True)
    make_clip("back_glide", 48, back_glide, True)
    make_clip("back_stride", 24, back_stride, True)
    make_clip("back_dig", 24, back_dig, True)
    make_clip("back_carve_l", 24, back_carve(1), True)
    make_clip("back_carve_r", 24, back_carve(-1), True)
    make_clip("back_cross_l", 24, back_cross(1), True)
    make_clip("back_cross_r", 24, back_cross(-1), True)
    make_clip("turn_fb", TURN_FRAMES, turn(glide, back_glide), False)
    make_clip("turn_bf", TURN_FRAMES, turn(back_glide, glide), False)
    make_clip("stop", 16, stop(1), False)
    make_clip("stop_back", 16, stop(-1), False)
    # the axels are whole turns, 1, 2 and 3, so a jump lands facing the way it took off (the user,
    # 2026-12-20: "The jump reverses your skate direction when you land"; they were 1.5, 2.5, 3.5).
    # toe loop and salchow are kept but no longer used by the game (retired: one axel button,
    # timed again off the landing for the double and the triple)
    for kind, frames, turns, land_n in (("axel", 18, 1.0, 12), ("axel2", 22, 2.0, 12), ("axel3", 26, 3.0, 14),
                                        ("toe_loop", 14, 1.0, 12), ("salchow", 14, 1.0, 12)):
        make_clip(kind + "_takeoff", 8, takeoff(kind), False)
        make_clip(kind + "_air", frames, air(kind, frames, turns), False)
        make_clip(kind + "_land", land_n, land(kind, land_n), False)
    make_clip("snow_idle", 64, snow_idle, True)
    make_clip("waddle", WADDLE_N, waddle, True)
    make_clip("waddle_run", WADDLE_RUN_N, waddle_run, True)
    make_clip("hop_takeoff", 6, hop_takeoff, False)
    make_clip("hop_air", 8, hop_air, True)
    make_clip("hop_land", 8, hop_land, False)
    make_clip("spin_in", 12, spin_in, False)
    make_clip("spin", 8, spin_loop, True)
    make_clip("spin_out", 12, spin_out, False)
    make_clip("spin_attack", 15, spin_attack, False)
    make_clip("card_show", 59, card_show, False)
    make_clip("fall", 20, fall, False)
    make_clip("get_up", 20, get_up, False)
    make_clip("belly_dive", 10, belly_dive, False)
    make_clip("belly", 24, belly, True)
    make_clip("belly_l", 24, lambda f: belly(f, 1.0), True)
    make_clip("belly_r", 24, lambda f: belly(f, -1.0), True)
    make_clip("belly_up", 12, belly_up, False)
    make_clip("sled_sit", 48, sled_sit, True)


# ------------------------------------------------------------------ checks

def dominant(ob):
    names = {g.index: g.name for g in ob.vertex_groups}
    out = []
    for v in ob.data.vertices:
        best = max(v.groups, key=lambda g: g.weight, default=None)
        out.append(names[best.group] if best else "")
    return out


def odd_hits(tree, start, d=Vector((0.0123, 0.0071, 1.0)).normalized()):
    """Whether a point is inside a closed surface: a ray from it crosses an odd number of times."""
    hits = 0
    while hits < 20:
        h = tree.ray_cast(start, d, 3.0)
        if h[0] is None:
            break
        hits += 1
        start = h[0] + d * 1e-5
    return hits % 2 == 1


def evaluated_points(ob, dg):
    ev = ob.evaluated_get(dg)
    em = ev.to_mesh()
    pts = [v.co.copy() for v in em.vertices]
    ev.to_mesh_clear()
    return pts


def check_clips():
    """Per clip, the worst frame of: flipper points inside the torso, how far the feet go below
    the ice (mm; feet = the body's points owned by the foot bones), and hat/earmuff points inside
    the body plus their smallest gap to it (mm; the beanie's cuff sits snug on the head at rest)."""
    owner = dominant(body_ob)
    torso_bones = {"body", "neck", "head", "nape", "tail", "root"}
    me = body_ob.data
    torso_faces = [list(p.vertices) for p in me.polygons if all(owner[i] in torso_bones for i in p.vertices)]
    all_faces = [list(p.vertices) for p in me.polygons]
    flip_verts = [i for i, o in enumerate(owner) if o.startswith("flipper")]
    foot_verts = [i for i, o in enumerate(owner) if o.startswith("foot")]
    flip_faces = [list(p.vertices) for p in me.polygons if all(owner[i].startswith("flipper") for i in p.vertices)]
    for name, last, loop in [("REST", 0, False)] + CLIPS:
        rig.animation_data.action = bpy.data.actions.get(name)
        if name == "REST":
            for pb in rig.pose.bones:
                pb.matrix_basis = Matrix.Identity(4)
        deep, low, worn_in, gap, worn_flip = 0, 1.0, 0, 1.0, 0
        for f in range(0, last + 1):
            bpy.context.scene.frame_set(f)
            dg = bpy.context.evaluated_depsgraph_get()
            pts = evaluated_points(body_ob, dg)
            torso = BVHTree.FromPolygons(pts, torso_faces)
            deep = max(deep, sum(1 for i in flip_verts if odd_hits(torso, pts[i])))
            low = min(low, min(pts[i].z for i in foot_verts) - GROUND)
            whole = BVHTree.FromPolygons(pts, all_faces)
            flips = BVHTree.FromPolygons(pts, flip_faces)
            n_in = 0
            n_flip = 0
            for ob in HEAD_WEAR:
                for c in evaluated_points(ob, dg):
                    near_f = flips.find_nearest(c)
                    if near_f[0] is not None and near_f[3] < 0.012:
                        n_flip += 1
                    if odd_hits(whole, c):
                        n_in += 1
                    else:
                        near = whole.find_nearest(c)
                        if near[0] is not None:
                            gap = min(gap, near[3])
            worn_in = max(worn_in, n_in)
            worn_flip = max(worn_flip, n_flip)
        print(f"CLIP {name}: flipper points in torso {deep}; feet lowest {low * 1000:+.1f} mm from the ice; "
              f"hat/earmuff points in body {worn_in}, within 12 mm of a flipper {worn_flip}, smallest gap {gap * 1000:.1f} mm")
    rig.animation_data.action = None
    for ob in CLOTHES:
        print(f"CLOTHES {ob.name}: inside-out faces {inside_out(ob)}")


def rest_lift():
    """How far the feet's lowest point is below the model's origin at rest: the game lifts the
    model by this much so the soles sit on the ice."""
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    owner = dominant(body_ob)
    pts = evaluated_points(body_ob, bpy.context.evaluated_depsgraph_get())
    return -min(pts[i].z for i, o in enumerate(owner) if o.startswith("foot"))


def main():
    build_clips()
    if CHECK:
        check_clips()
    lift = rest_lift()
    rig.animation_data.action = bpy.data.actions["idle"]
    bpy.context.scene.frame_set(0)
    if KIND == "gentoo":
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "blend", "penguin_skater.blend"), check_existing=False)
    rig.animation_data.action = None
    out = os.path.join(ROOT, "models", "penguin", "penguin_skater" + SUFFIX + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB",
                              export_animations=True, export_animation_mode="ACTIONS",
                              export_force_sampling=True, export_optimize_animation_size=False,
                              export_def_bones=False, export_yup=True, export_image_format="AUTO")
    for name, last, loop in CLIPS:
        # the root's total turn, unwrapped frame by frame (a jump turns more than half a circle)
        rig.animation_data.action = bpy.data.actions[name]
        yaw, prev = 0.0, None
        for f in range(0, last + 1):
            bpy.context.scene.frame_set(f)
            fwd = rig.pose.bones["root"].matrix.to_3x3() @ REST["root"].to_3x3().inverted() @ Vector((0, 1, 0))
            a = math.atan2(-fwd.x, fwd.y)
            if prev is not None:
                yaw += (a - prev + math.pi) % (2 * math.pi) - math.pi
            prev = a
        print(f"CLIPINFO {name} frames {last} length {last / FPS:.3f} s loop {loop} root yaw {math.degrees(yaw):.1f}")
    rig.animation_data.action = None
    print("CLIPS", len(CLIPS))
    print(f"MODEL_LIFT {lift:.3f}")
    print("BUILT", out)


main()
