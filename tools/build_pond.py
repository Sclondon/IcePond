"""Builds the little snowy planet: its frozen pond, the pond's basin and the things frozen
under the ice (the user, 2026-12-19: "It should be on a planetoid like Mario galaxy").

    blender -b --factory-startup --python tools/build_pond.py

Saves blend/pond.blend (editable) and exports models/pond/pond.glb. Prints triangle counts,
the inside-out check of every closed part (CLOSED BAD lines; ALL PARTS OK at the end), how
many faces of the open sheets face inward (FACES IN) and TREE lines: spots for trees as
(position, normal) in Godot coordinates.

Layout (shared with the game's code, keep it exact): metres, Godot Y up. The planet's centre
is the origin and the pond sits on the +Y pole. For a point p, theta = acos(p.y / |p|) (from
+Y) and phi = atan2(p.z, p.x). The ice is the cap of the sphere of radius R_ICE = 22 with
theta < pond_a(phi). Godot (x, y, z) is Blender (x, -z, y), which the glTF exporter undoes.

Things near the pond are laid out on a "flat map" first, (x, h, z): x and z are metres of
arc from the pole (theta = |(x, z)| / R_ICE, phi = atan2(z, x)) and h is metres above the
ice's sphere; place() wraps them onto the planet along its normals.

Objects: ice_surface (the cap, UV = 0.5 + 0.5 * theta * (cos phi, sin phi)), pond_bed,
ground (the whole rest of the sphere), snowbanks, rim_rocks, and frozen_* (fish, minnows,
weed clumps, stones, a branch with leaves, a mitten). Colours are vertex colours; ground and
snowbanks are drawn by the game's snow shader, which ignores their material.
"""
import bpy, bmesh, math, os, random
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
GLB = os.path.join(ROOT, "models", "pond", "pond.glb")
BLEND = os.path.join(ROOT, "blend", "pond.blend")
TAU = math.tau
random.seed(7)


# ------------------------------------------------------------------ layout

R_ICE = 22.0


def pond_a(phi):
    """The ice's outline: its angle from the +Y pole (radians) at phi = atan2(z, x)."""
    e = 1.0 / math.sqrt((math.cos(phi) / 0.85) ** 2 + (math.sin(phi) / 0.65) ** 2)
    return e * (1 + 0.06 * math.sin(3 * phi + 0.7) + 0.04 * math.sin(5 * phi + 2.1))


def pond_r(phi):
    """The outline on the flat map: metres of arc from the pole."""
    return R_ICE * pond_a(phi)


def B(x, y, z):
    """Godot coordinates to Blender's."""
    return Vector((x, -z, y))


def G2B(v):
    return Vector((v.x, -v.z, v.y))


def dir_g(theta, phi):
    """The unit direction from the planet's centre (Godot axes)."""
    s = math.sin(theta)
    return Vector((s * math.cos(phi), math.cos(theta), s * math.sin(phi)))


def flat_to_g(x, h, z):
    """A flat-map point (metres of arc from the pole, height above the ice's sphere) on the planet."""
    return (R_ICE + h) * dir_g(math.hypot(x, z) / R_ICE, math.atan2(z, x))


def smooth(a, b, v):
    t = min(1.0, max(0.0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)


def n2(x, z, s=1.0, seed=0.0):
    return noise.noise(Vector((x * s + seed, z * s - seed * 0.7, seed * 0.31)))


def n3(d, s, seed):
    """Seamless noise over the sphere: read at the direction itself."""
    return noise.noise(d * s + Vector((seed, -seed * 0.7, seed * 0.31)))


# Low rounded hummocks on the far half: (theta, phi, height, radius in metres)
HUMMOCKS = [(2.15, 0.5, 0.6, 3.5), (2.6, 2.4, 0.8, 4.0), (1.95, 3.9, 0.45, 3.0), (2.45, 5.2, 0.7, 3.5),
            (2.95, 1.4, 0.5, 3.0), (1.75, 1.6, 0.4, 2.5)]


def ground_h(theta, phi):
    """Snow height above the ice's sphere anywhere outside the pond (metres)."""
    d = max(0.0, (theta - pond_a(phi)) * R_ICE)
    h = 0.30 * smooth(0.0, 0.5, d)
    v = dir_g(theta, phi)
    # gentle rolls: very gentle by the pond (the trees' ring), a little more beyond
    amp = 0.08 * smooth(1.0, 4.0, d) + 0.14 * smooth(8.0, 16.0, d)
    h += amp * (n3(v, 2.6, 3.1) * 0.6 + n3(v, 6.5, 8.4) * 0.4)
    for th, ph, hh, rr in HUMMOCKS:
        k = R_ICE * v.angle(dir_g(th, ph)) / rr
        if k < 1.0:
            h += hh * (1 - k * k) ** 2
    return h


def ground_flat(phi, d):
    """Snow height d metres (of arc) out from the outline at phi."""
    return ground_h(pond_a(phi) + d / R_ICE, phi)


BED_PROFILE = [(1.0, 0.0), (0.975, -0.30), (0.93, -0.62), (0.85, -0.95), (0.72, -1.20), (0.55, -1.38),
               (0.38, -1.50), (0.2, -1.58), (0.0, -1.62)]


def bed_y(theta, s):
    """Basin height (below the ice's sphere) at s (0 middle .. 1 outline) along phi = theta."""
    for (s0, y0), (s1, y1) in zip(BED_PROFILE, BED_PROFILE[1:]):
        if s1 <= s <= s0:
            t = (s0 - s) / (s0 - s1)
            t = t * t * (3 - 2 * t)
            y = y0 + (y1 - y0) * t
            break
    else:
        y = BED_PROFILE[-1][1]
    r = pond_r(theta) * s
    wob = 0.12 * n2(r * math.cos(theta), r * math.sin(theta), 0.22, 5.5) * smooth(0.98, 0.85, s)
    return y + wob


def bed_at(x, z):
    th = math.atan2(z, x)
    return bed_y(th, min(1.0, math.hypot(x, z) / pond_r(th)))


# ------------------------------------------------------------------ meshes

def lin(c):
    return tuple(max(0.0, v) for v in c)        # written as picked: Godot shows them as chosen


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def make_object(name, verts, faces, colours=None, uvs=None, mat=None, smooth_shade=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    if uvs is not None:
        layer = me.uv_layers.new(name="UVMap")
        for poly in me.polygons:
            for li in poly.loop_indices:
                layer.data[li].uv = uvs[me.loops[li].vertex_index]
    if colours is not None:
        me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        attr = me.color_attributes["Col"]
        for i, c in enumerate(colours):
            attr.data[i].color = (*lin(c), 1.0)
        me.color_attributes.active_color = attr
        me.color_attributes.render_color_index = me.color_attributes.find("Col")
    me.polygons.foreach_set("use_smooth", [smooth_shade] * len(me.polygons))
    if mat:
        me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def face_up(verts, f):
    a, b, c = verts[f[0]], verts[f[1]], verts[f[2]]
    return (b - a).cross(c - a).dot(a + b + c)


def upward(verts, faces):
    """Open sheets seen from outside the planet: wind every face to face away from its centre."""
    out = []
    for f in faces:
        out.append(f if face_up(verts, f) >= 0 else list(reversed(f)))
    return out


def material(name, rough, vertex=True):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = rough
    if vertex:
        attr = m.node_tree.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        m.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    return m


# ------------------------------------------------------------------ closed parts

class Accum:
    """Closed parts gathered into one object: each part is checked alone, then added."""

    def __init__(self, name):
        self.name, self.v, self.f, self.c = name, [], [], []

    def add(self, bm, matrix, colour, label):
        bm.verts.ensure_lookup_table()
        bm.normal_update()
        local = [v.co.copy() for v in bm.verts]
        normals = [v.normal.copy() for v in bm.verts]
        bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)
        bad = inside_out(bm)
        if bad:
            print("CLOSED BAD", self.name, label, bad, "of", len(bm.faces))
            BAD.append((self.name, label, bad))
        base = len(self.v)
        self.v += [v.co.copy() for v in bm.verts]
        self.c += [colour(p, n) for p, n in zip(local, normals)]
        self.f += [[base + v.index for v in f.verts] for f in bm.faces]
        bm.free()

    def make(self, mat):
        return make_object(self.name, self.v, self.f, self.c, mat=mat)


BAD = []


def inside_out(bm):
    """How many faces point into their own part: a ray from each face's middle along its normal
    must leave the skin an even number of times (BVH of a triangulated copy)."""
    tri = bm.copy()
    bmesh.ops.triangulate(tri, faces=tri.faces)
    tri.normal_update()
    tree = BVHTree.FromBMesh(tri)
    bad = 0
    for f in tri.faces:
        n = f.normal
        if n.length < 1e-9:
            continue
        o = f.calc_center_median() + n * 1e-5
        hits = 0
        for _ in range(64):
            loc, _nn, _i, _d = tree.ray_cast(o, n)
            if loc is None:
                break
            hits += 1
            o = loc + n * 1e-5
        if hits % 2:
            bad += 1
    tri.free()
    return bad


def sphere(u, v, r=1.0):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=r)
    return bm


def ico(sub, r=1.0):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
    return bm


def cone(seg, r1, r2, depth):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r1, radius2=r2, depth=depth)
    return bm


def deform(bm, fn):
    for v in bm.verts:
        v.co = fn(v.co.copy())
    return bm


def place(at_flat, yaw=0.0, pitch=0.0, roll=0.0, scale=1.0):
    """A matrix putting a part (built in Blender axes, length along +X, its up +Z) at a flat-map
    point, wrapped onto the planet: its up turned to the planet's normal there."""
    x, h, z = at_flat
    theta = math.hypot(x, z) / R_ICE
    tilt = Matrix.Identity(4)
    if theta > 1e-6:
        n = dir_g(theta, math.atan2(z, x))
        axis = Vector((n.z, 0.0, -n.x)).normalized()       # +Y x n: turns +Y onto n
        tilt = Matrix.Rotation(theta, 4, G2B(axis))
    return (Matrix.Translation(G2B(flat_to_g(x, h, z))) @ tilt @ Matrix.Rotation(yaw, 4, "Z")
            @ Matrix.Rotation(pitch, 4, "Y") @ Matrix.Rotation(roll, 4, "X") @ Matrix.Scale(scale, 4))


# ------------------------------------------------------------------ fish

FISH = {
    # length, height, width (of the body), colours
    "perch": dict(L=0.36, H=0.115, W=0.055, back=(0.22, 0.30, 0.10), side=(0.70, 0.66, 0.22),
                  belly=(0.93, 0.88, 0.72), fin=(0.92, 0.42, 0.12), bars=True),
    "trout": dict(L=0.55, H=0.12, W=0.065, back=(0.18, 0.24, 0.14), side=(0.62, 0.58, 0.32),
                  belly=(0.92, 0.88, 0.80), fin=(0.55, 0.42, 0.28), band=(0.86, 0.46, 0.46), spots=True),
    "minnow": dict(L=0.085, H=0.02, W=0.012, back=(0.40, 0.44, 0.40), side=(0.78, 0.80, 0.76),
                   belly=(0.95, 0.95, 0.92), fin=(0.62, 0.64, 0.58), stripe=True),
}


def fish(acc, kind, at, yaw, bend=0.25, pitch=0.0):
    p = FISH[kind]
    L, H, W = p["L"], p["H"], p["W"]

    def body_shape(co):
        t = co.x                                   # -1 tail .. 1 head
        f = 0.28 + 0.72 * math.sqrt(max(0.0, 1 - ((t - 0.25) / 1.25) ** 2))
        x = t * L / 2
        y = co.y * W / 2 * f
        z = co.z * H / 2 * f + (0.08 * H * (1 - t * t))      # a slightly humped back
        y += bend * L * 0.18 * (1 - t) ** 2 * 0.5           # the tail swung aside, frozen mid-swish
        return Vector((x, y, z))

    def colour(co, n):
        zr = co.z / (H / 2)
        c = mix(p["belly"], p["side"], smooth(-0.75, -0.1, zr))
        c = mix(c, p["back"], smooth(0.15, 0.8, zr))
        xr = co.x / (L / 2)
        if p.get("bars") and zr > -0.35 and math.sin(xr * 11.0 + 1.0) > 0.45 and xr < 0.55:
            c = mix(c, (0.12, 0.14, 0.06), 0.7)
        if p.get("band") and abs(zr + 0.05) < 0.22:
            c = mix(c, p["band"], 0.6)
        if p.get("spots") and zr > -0.3 and noise.noise(co * 60.0) > 0.38:
            c = (0.06, 0.06, 0.05)
        if p.get("stripe") and abs(zr - 0.02) < 0.16 and xr < 0.7:
            c = mix(c, (0.18, 0.18, 0.18), 0.8)
        if xr > 0.72 and abs(co.y) > W * 0.18 and abs(zr - 0.25) < 0.22 and abs(xr - 0.8) < 0.06:
            c = (0.03, 0.03, 0.03)                   # the eye
        return c

    M = place(at, yaw, pitch)
    small = kind == "minnow"
    acc.add(deform(sphere(10 if small else 18, 6 if small else 10), body_shape), M, colour, kind + " body")
    fin = lambda co, n: p["fin"]
    # tail: a thin flattened ball splayed into a fan behind the tail
    tail_x = -L / 2
    swing = bend * L * 0.18 * 2.0

    def tail_shape(co):
        t = (1 - co.x) / 2                         # 0 root .. 1 edge (kept unmirrored)
        return Vector((tail_x - t * L * 0.22, swing + co.y * W * 0.12, co.z * H * (0.12 + 0.48 * t)))
    tail = bmesh.new()
    bmesh.ops.create_cube(tail, size=2.0)          # a fanned wedge: short at the root, tall at the edge
    acc.add(deform(tail, tail_shape), M, fin, kind + " tail")

    def dorsal(co):
        t = (co.x + 1) / 2
        return Vector((-L * 0.05 + co.x * L * 0.18, co.y * W * 0.08, H * 0.42 + (co.z + 1) * H * 0.22 * (1 - t * 0.6)))
    acc.add(deform(sphere(8, 5), dorsal), M, fin, kind + " dorsal")
    for s in (1, -1):
        def pect(co, s=s):
            return Vector((L * 0.18 + co.x * L * 0.07, s * W * 0.5 + (co.y + s) * W * 0.35, -H * 0.18 + co.z * H * 0.05))
        if not small:
            acc.add(deform(sphere(6, 4), pect), M, fin, kind + " fin")


# ------------------------------------------------------------------ weed, stones, branch, mitten

def frond(acc, base_g, height, lean, twist, seed):
    """A ribbon of pond weed: a long flat ellipsoid bent along a gentle wave."""
    rnd = random.Random(seed)
    w, th = rnd.uniform(0.025, 0.045), 0.004
    phase = rnd.uniform(0, TAU)

    def shape(co):
        t = (co.z + 1) / 2                         # 0 foot .. 1 tip
        x = co.x * w * (0.5 + 0.5 * math.sin(math.pi * min(1.0, t * 1.15)))
        y = co.y * th
        z = t * height
        bx = lean * t * t * height + 0.07 * math.sin(t * 5.0 + phase) * t
        by = 0.05 * math.sin(t * 3.5 + phase * 1.3) * t
        a = twist * t
        return Vector((x * math.cos(a) - y * math.sin(a) + bx, x * math.sin(a) + y * math.cos(a) + by, z))

    def colour(co, n):
        t = (co.z + 1) / 2
        return mix((0.10, 0.20, 0.08), (0.36, 0.52, 0.16), smooth(0.0, 0.8, t))
    bm = sphere(4, 14)
    acc.add(deform(bm, shape), place(base_g, yaw=rnd.uniform(0, TAU)), colour, "frond")


def weed_clump(name, x, z, top, seed):
    acc = Accum(name)
    rnd = random.Random(seed)
    for k in range(rnd.randint(6, 9)):
        bx, bz = x + rnd.uniform(-0.35, 0.35), z + rnd.uniform(-0.35, 0.35)
        by = bed_at(bx, bz) - 0.03
        h = max(0.3, (top + rnd.uniform(-0.25, 0.05)) - by)
        frond(acc, (bx, by, bz), h, rnd.uniform(-0.25, 0.25), rnd.uniform(-1.5, 1.5), seed * 31 + k)
    return acc


def stone(acc, at, size, seed, sub=2, flat=0.55, palette=None, snow=False):
    rnd = random.Random(seed)
    tones = palette or [(0.34, 0.33, 0.30), (0.42, 0.38, 0.32), (0.28, 0.30, 0.31), (0.48, 0.44, 0.38)]
    tone = rnd.choice(tones)
    off = Vector((rnd.uniform(0, 50), rnd.uniform(0, 50), rnd.uniform(0, 50)))

    def shape(co):
        d = co.normalized()
        k = 1 + 0.22 * noise.noise(d * 1.6 + off) + 0.08 * noise.noise(d * 4.0 + off)
        return Vector((d.x * size * k * rnd_x, d.y * size * k, d.z * size * k * flat))
    rnd_x = rnd.uniform(0.9, 1.4)

    def colour(co, n):
        c = mix(tone, (tone[0] * 0.6, tone[1] * 0.6, tone[2] * 0.6), 0.5 + 0.5 * noise.noise(co * 9.0 + off))
        if snow and n.z > 0.45 and co.z > size * flat * 0.15:
            return (0.93, 0.95, 1.0)
        return c
    acc.add(deform(ico(sub), shape), place(at, yaw=rnd.uniform(0, TAU)), colour, "stone")


def branch(acc, at, yaw, pitch):
    bark = lambda co, n: mix((0.22, 0.16, 0.11), (0.34, 0.26, 0.18), 0.5 + 0.5 * noise.noise(co * 40.0))
    M = place(at, yaw, pitch)
    # the main stick, along +X, and two side twigs
    parts = [((0, 0, 0), 0.0, 0.022, 0.012, 0.9), ((0.25, 0, 0), 0.7, 0.012, 0.005, 0.35),
             ((0.55, 0, 0), -0.6, 0.009, 0.004, 0.25)]
    for (px, py, pz), ang, r1, r2, ln in parts:
        bm = cone(7, r1, r2, ln)
        # the cone stands along Z centred on the origin: lay it along +X from its foot
        rot = Matrix.Translation((px, py, pz)) @ Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "Y") \
            @ Matrix.Translation((0, 0, ln / 2))
        bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)
        acc.add(bm, M, bark, "twig")


def leaf(acc, at, yaw, tilt, seed):
    rnd = random.Random(seed)
    tone = rnd.choice([(0.62, 0.34, 0.12), (0.52, 0.30, 0.14), (0.70, 0.50, 0.18), (0.45, 0.22, 0.10)])
    size = rnd.uniform(0.05, 0.08)

    def shape(co):
        t = (co.x + 1) / 2
        wide = math.sin(math.pi * t ** 0.8)
        return Vector((co.x * size, co.y * size * 0.62 * wide, co.z * 0.003 + 0.01 * math.sin(t * math.pi) * size * 6))
    colour = lambda co, n: mix(tone, (0.28, 0.16, 0.07), 1.0 if abs(co.y) < size * 0.04 else 0.0)
    acc.add(deform(sphere(10, 6), shape), place(at, yaw, tilt, rnd.uniform(-0.3, 0.3)), colour, "leaf")


def mitten(acc, at, yaw):
    red, dark, cream = (0.78, 0.10, 0.10), (0.55, 0.05, 0.06), (0.95, 0.92, 0.84)
    M = place(at, yaw, 0.08, 0.2)

    def knit(co, n):
        row = int((co.x + 1.0) * 60)               # knitted rows across the hand
        c = red if row % 2 == 0 else dark
        if 0.035 < co.x < 0.06:                    # a cream stripe across the back of the hand
            c = cream
        return mix(c, red, 0.35)

    # the hand: a flattened ball, the finger end rounded
    hand = deform(sphere(16, 10), lambda co: Vector((co.x * 0.085, co.y * 0.055, co.z * 0.025)))
    acc.add(hand, M, knit, "hand")
    thumb = deform(sphere(10, 7), lambda co: Vector((co.x * 0.04, co.y * 0.018, co.z * 0.018)))
    bmesh.ops.transform(thumb, matrix=Matrix.Translation((-0.005, 0.058, 0.0)) @ Matrix.Rotation(0.75, 4, "Z"),
                        verts=thumb.verts)
    acc.add(thumb, M, knit, "thumb")
    cuff = cone(16, 0.044, 0.046, 0.05)
    bmesh.ops.transform(cuff, matrix=Matrix.Translation((-0.105, 0, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
                        @ Matrix.Scale(1.0, 4) @ Matrix.Diagonal((1.0, 1.0, 1.0, 1.0)), verts=cuff.verts)
    deform(cuff, lambda co: Vector((co.x, co.y, co.z * 0.55)))

    def ribbed(co, n):
        rib = round(math.atan2(co.z, co.y) / (math.tau / 16))     # knitted ribs, one a segment
        return cream if rib % 2 == 0 else red
    acc.add(cuff, M, ribbed, "cuff")


# ------------------------------------------------------------------ the build

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


AROUND = 96          # the ice, the bed and the ground share their edge ring point for point


def build_ice():
    rings = 16
    verts, uvs, faces = [B(0, R_ICE, 0)], [None], []

    def uv_of(theta, phi):
        u, v = 0.5 + 0.5 * theta * math.cos(phi), 0.5 + 0.5 * theta * math.sin(phi)
        return (u, 1.0 - v)                       # the exporter writes V as 1 - v
    uvs[0] = uv_of(0.0, 0.0)
    for k in range(1, rings + 1):
        s = k / rings
        for i in range(AROUND):
            phi = TAU * i / AROUND
            theta = pond_a(phi) * s
            verts.append(G2B(R_ICE * dir_g(theta, phi)))
            uvs.append(uv_of(theta, phi))
    for i in range(AROUND):
        faces.append([0, 1 + i, 1 + (i + 1) % AROUND])
    for k in range(1, rings):
        a0, b0 = 1 + (k - 1) * AROUND, 1 + k * AROUND
        for i in range(AROUND):
            j = (i + 1) % AROUND
            faces.append([a0 + i, a0 + j, b0 + j, b0 + i])
    return make_object("ice_surface", verts, upward(verts, faces), uvs=uvs, smooth_shade=True)


def build_bed(mat):
    ss = [1.0, 0.985, 0.97, 0.95, 0.92, 0.88, 0.82, 0.74, 0.64, 0.52, 0.40, 0.28, 0.16, 0.06]
    verts, cols, faces = [], [], []
    for s in ss:
        for i in range(AROUND):
            th = TAU * i / AROUND
            r = pond_r(th) * s
            x, z = r * math.cos(th), r * math.sin(th)
            y = 0.0 if s == 1.0 else bed_y(th, s)
            verts.append(G2B(flat_to_g(x, y, z)))
            silt = 0.5 + 0.5 * n2(x, z, 0.35, 1.7)
            dark = smooth(0.15, 0.55, n2(x, z, 0.12, 9.2))
            c = mix((0.36, 0.33, 0.24), (0.30, 0.34, 0.27), silt)
            c = mix(c, (0.17, 0.17, 0.13), dark * 0.8)
            c = mix(c, (0.46, 0.42, 0.33), smooth(0.9, 1.0, s) * 0.6)   # paler sand round the edge
            cols.append(c)
    centre = len(verts)
    verts.append(G2B(flat_to_g(0, bed_y(0, 0), 0)))
    cols.append((0.20, 0.20, 0.15))
    for k in range(len(ss) - 1):
        a0, b0 = k * AROUND, (k + 1) * AROUND
        for i in range(AROUND):
            j = (i + 1) % AROUND
            faces.append([a0 + i, a0 + j, b0 + j, b0 + i])
    last = (len(ss) - 1) * AROUND
    for i in range(AROUND):
        faces.append([last + i, last + (i + 1) % AROUND, centre])
    return make_object("pond_bed", verts, upward(verts, faces), cols, mat=mat)


# Rings near the pond by metres of arc out from the outline; then even steps to the far pole
GROUND_D = [0.0, 0.12, 0.25, 0.4, 0.6, 0.85, 1.15, 1.5, 1.9, 2.4, 3.0, 3.7, 4.5, 5.4, 6.4, 7.5, 8.8, 10.2]
GROUND_FAR = 30


def ground_point(theta, phi):
    return G2B((R_ICE + ground_h(theta, phi)) * dir_g(theta, phi))


def build_ground(mat):
    verts, faces = [], []
    rings = len(GROUND_D) + GROUND_FAR
    for k in range(rings):
        for i in range(AROUND):
            phi = TAU * i / AROUND
            a = pond_a(phi)
            if k < len(GROUND_D):
                theta = a + GROUND_D[k] / R_ICE
            else:
                u0 = a + GROUND_D[-1] / R_ICE
                theta = u0 + (math.pi - u0) * (k - len(GROUND_D) + 1) / (GROUND_FAR + 1)
            verts.append(ground_point(theta, phi))
    pole = len(verts)
    verts.append(ground_point(math.pi, 0.0))
    for k in range(rings - 1):
        a0, b0 = k * AROUND, (k + 1) * AROUND
        for i in range(AROUND):
            j = (i + 1) % AROUND
            faces.append([a0 + i, a0 + j, b0 + j, b0 + i])
    last = (rings - 1) * AROUND
    for i in range(AROUND):
        faces.append([last + i, last + (i + 1) % AROUND, pole])
    return make_object("ground", verts, upward(verts, faces), mat=mat)


# where the banks are (phi, radians) and how tall at their tallest: low, to ride over
BANKS = [(0.25, 2.0, 0.42), (2.45, 4.1, 0.5), (4.6, 5.95, 0.35)]


def bank_height(th):
    for a, b, top in BANKS:
        if a <= th <= b:
            ends = smooth(a, a + 0.3, th) * smooth(b, b - 0.3, th)
            return top * ends * (0.75 + 0.25 * (0.5 + 0.5 * noise.noise(Vector((math.cos(th) * 3, math.sin(th) * 3, 1.3)))))
    return 0.0


BANK_IN, BANK_OUT = 0.4, 3.6          # metres of arc out from the outline


def build_banks(mat):
    verts, faces = [], []
    cross = [0.4, 0.75, 1.1, 1.45, 1.8, 2.15, 2.5, 2.85, 3.2, 3.6]
    mid, half = (BANK_IN + BANK_OUT) / 2, (BANK_OUT - BANK_IN) / 2
    for a, b, _top in BANKS:
        n = max(8, int((b - a) * 17.0 / 0.5))
        base = len(verts)
        for i in range(n + 1):
            th = a + (b - a) * i / n
            hb = bank_height(th)
            r0 = pond_r(th)
            for d in cross:
                t = (d - mid) / half
                bump = (1 - t * t) ** 2 if abs(t) < 1 else 0.0
                lump = 1 + 0.12 * noise.noise(Vector((r0 * math.cos(th) * 0.9, r0 * math.sin(th) * 0.9, d)))
                y = ground_flat(th, d) + hb * bump * lump - 0.04 * (1 - bump)
                verts.append(G2B(flat_to_g((r0 + d) * math.cos(th), y, (r0 + d) * math.sin(th))))
        m = len(cross)
        for i in range(n):
            for k in range(m - 1):
                p = base + i * m + k
                faces.append([p, p + 1, p + m + 1, p + m])
    return make_object("snowbanks", verts, upward(verts, faces), mat=mat)


def build_rocks(mat):
    acc = Accum("rim_rocks")
    # all in the banks' gaps, so the banks stay smooth to ride over
    spots = [(2.2, 0.7, 0.5), (4.35, 0.9, 0.65), (6.1, 0.6, 0.45), (2.3, 1.7, 0.4), (0.1, 1.2, 0.45)]
    for k, (th, d, size) in enumerate(spots):
        r = pond_r(th) + d
        y = ground_flat(th, d) - size * 0.2
        stone(acc, (r * math.cos(th), y, r * math.sin(th)), size, 100 + k, sub=3, flat=0.75,
              palette=[(0.20, 0.20, 0.22), (0.26, 0.25, 0.24)], snow=True)
    return acc.make(mat)


def build_frozen(life, wool, earth):
    out = []
    # fish, each frozen mid-swim: (kind, Godot point, yaw, tail bend, nose pitch)
    a = Accum("frozen_perch_1"); fish(a, "perch", (-6.0, -0.55, 2.0), 0.6, 0.35, 0.05); out.append(a.make(life))
    a = Accum("frozen_perch_2"); fish(a, "perch", (8.0, -0.8, -5.0), 2.4, -0.3, -0.08); out.append(a.make(life))
    a = Accum("frozen_trout"); fish(a, "trout", (-3.0, -0.42, -6.0), -0.4, 0.4, 0.03); out.append(a.make(life))
    a = Accum("frozen_minnows")
    for k, (dx, dz, dy, yaw) in enumerate([(0, 0, 0, 1.2), (0.16, 0.08, 0.03, 1.25), (-0.12, 0.1, -0.02, 1.15),
                                            (0.05, 0.22, 0.01, 1.3), (-0.06, -0.14, 0.04, 1.1)]):
        fish(a, "minnow", (2.0 + dx, -0.33 + dy, 8.0 + dz), yaw, 0.3 * (1 if k % 2 else -1))
    out.append(a.make(life))
    # weed clumps rising from the bed
    for k, (x, z, top) in enumerate([(-11.0, 4.0, -0.35), (10.0, 6.0, -0.3), (-4.0, 9.0, -0.45), (12.5, -3.0, -0.35),
                                     (-9.0, -7.5, -0.4)]):
        out.append(weed_clump("frozen_weed_%d" % (k + 1), x, z, top, 40 + k).make(life))
    # stones and pebbles on the bed
    a = Accum("frozen_stones")
    rnd = random.Random(11)
    for k in range(16):
        th, s = rnd.uniform(0, TAU), rnd.uniform(0.1, 0.85)
        r = pond_r(th) * s
        x, z = r * math.cos(th), r * math.sin(th)
        size = rnd.uniform(0.05, 0.22)
        stone(a, (x, bed_at(x, z) + size * 0.2, z), size, 200 + k, sub=2 if size > 0.1 else 1)
    out.append(a.make(earth))
    # a fallen branch near the surface, and loose leaves
    a = Accum("frozen_branch")
    branch(a, (-1.5, -0.32, 3.5), 2.1, 0.12)
    for k, (x, y, z) in enumerate([(-0.8, -0.14, 4.2), (0.6, -0.22, 2.8), (3.5, -0.12, -1.5), (-5.0, -0.18, 6.0),
                                   (6.5, -0.25, 1.0), (-2.5, -0.12, -2.0), (1.2, -0.3, -4.0)]):
        leaf(a, (x, y, z), random.Random(k).uniform(0, TAU), random.Random(k + 9).uniform(-0.3, 0.3), 300 + k)
    out.append(a.make(life))
    # the lost mitten, just under the surface, off the middle
    a = Accum("frozen_mitten")
    mitten(a, (5.5, -0.15, 3.0), 0.9)
    out.append(a.make(wool))
    return out


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def surface(theta, phi):
    """The snow's point and outward normal (Godot axes)."""
    p = lambda t, f: (R_ICE + ground_h(t, f)) * dir_g(t, f)
    e = 1e-3
    a, b = p(theta + e, phi) - p(theta - e, phi), p(theta, phi + e) - p(theta, phi - e)
    n = a.cross(b).normalized()
    at = p(theta, phi)
    return at, (n if n.dot(at) > 0 else -n)


def tree_spots():
    """A ring 4.6-5.8 m outside the outline (past the banks), and a few on the far side, all on
    smooth snow away from the banks, rocks and hummocks."""
    out = []
    rnd = random.Random(5)
    for k in range(11):
        phi = TAU * (k + rnd.uniform(-0.2, 0.2)) / 11
        out.append(surface(pond_a(phi) + rnd.uniform(4.6, 5.8) / R_ICE, phi))
    far = 0
    while far < 5:
        theta, phi = rnd.uniform(1.7, 2.9), rnd.uniform(0, TAU)
        v = dir_g(theta, phi)
        if all(R_ICE * v.angle(dir_g(t, f)) > r + 2.0 for t, f, _h, r in HUMMOCKS) and \
                all(R_ICE * v.angle(o[0].normalized()) > 6.0 for o in out):
            out.append(surface(theta, phi))
            far += 1
    return out


def main():
    clear()
    snow = material("snow", 0.9, vertex=False)
    earth = material("pond_earth", 1.0)
    life = material("frozen_life", 0.6)
    wool = material("wool", 1.0)
    rock = material("rock", 0.85)
    objs = [build_ice(), build_bed(earth), build_ground(snow), build_banks(snow), build_rocks(rock)]
    objs += build_frozen(life, wool, earth)
    total_frozen = 0
    for ob in objs:
        t = tris(ob)
        if ob.name.startswith("frozen_"):
            total_frozen += t
        print("TRIS %-18s %6d" % (ob.name, t))
    print("TRIS frozen total", total_frozen)
    # open sheets: every face away from the planet's centre
    for ob in objs[:4]:
        down = sum(1 for p in ob.data.polygons if p.normal.dot(p.center) < 0)
        print("FACES IN", ob.name, down)
        if down:
            BAD.append((ob.name, "faces in", down))
    for at, n in tree_spots():
        print("TREE (%.2f, %.2f, %.2f) normal (%.3f, %.3f, %.3f)" % (at.x, at.y, at.z, n.x, n.y, n.z))
    print("ALL PARTS OK" if not BAD else "PARTS BAD %s" % BAD)
    os.makedirs(os.path.dirname(GLB), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    kw = dict(filepath=GLB, export_format="GLB", export_apply=True, export_yup=True)
    try:
        bpy.ops.export_scene.gltf(export_vertex_color="ACTIVE", **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(export_colors=True, **kw)
    print("EXPORTED", GLB)


main()
