"""Builds the little frozen planet: ice all over (the user, 2026-12-19: "Theres too much snow most
of the planet should be ice"), snow islands where the trees stand, a few bare drifts, the bed under
the ice and the things frozen in it. (The one-pond planet before it: tools/retired/build_pond_one_pond.py.)

    blender -b --factory-startup --python tools/build_pond.py

Saves blend/pond.blend (editable) and exports models/pond/pond.glb. Prints triangle counts, the
inside-out check of every closed part (CLOSED BAD lines; ALL PARTS OK at the end), how many faces
of the open sheets face inward (FACES IN), TREE lines (position, normal) in Godot coordinates for
scripts/main.gd's TREES, and GAP lines (the closest two islands come, metres).

Layout (shared with scripts/planet.gd, keep it exact): metres, Godot Y up, the planet's centre is
the origin. The ice is the whole sphere of radius R_ICE = 22. ISLANDS are snow caps on it: centre
(theta from +Y, phi = atan2(z, x)), radius in metres of arc, and a wobble seed; an island's edge in
the direction a around its centre is radius * (1 + 0.10 sin(3a + s) + 0.06 sin(5a + 2s)), a measured
from "east" (+Y x centre) towards "north" (centre x east). Godot (x, y, z) is Blender (x, -z, y),
which the glTF exporter undoes.

Objects: ice_surface (the whole sphere; the game's ice shader maps it itself), pond_bed (a sphere
under it, deep in the open and shallow towards the islands), ground (every island, one mesh, its edge
tucked just under the ice), rim_rocks, and per patch of frozen things frozen_life_<k> (weed, leaves)
and frozen_stones_<k>, plus frozen_branch and frozen_mitten near the start. Fish: scripts/pond_fish.gd.
Colours are vertex colours; ground is drawn by the game's snow shader, which ignores its material.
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
ISLANDS = [
    (0.62, 2.30, 4.6, 1.0), (0.80, -0.55, 5.0, 2.0), (1.38, 0.95, 4.0, 3.0), (1.52, 3.55, 5.4, 4.0),
    (1.92, -1.95, 4.2, 5.0), (2.30, 1.75, 4.5, 6.0), (2.62, -0.25, 3.6, 7.0), (2.95, 3.30, 4.0, 8.0),
    (0.42, -2.45, 1.7, 9.0), (1.05, 2.95, 2.1, 10.0), (1.15, -1.20, 1.5, 11.0), (1.85, -3.95, 1.9, 12.0),
    (2.05, 4.95, 1.6, 13.0), (2.70, 1.05, 1.5, 14.0),
]
TREES_ON = [3, 3, 2, 2, 2, 2, 1, 1]      # trees on the first eight islands (16, as before)
START = Vector((0.1, 1.0, 0.25)).normalized()   # where the player starts (scripts/main.gd)
UP = Vector((0.0, 1.0, 0.0))


def B(x, y, z):
    """Godot coordinates to Blender's."""
    return Vector((x, -z, y))


def G2B(v):
    return Vector((v.x, -v.z, v.y))


def dir_g(theta, phi):
    """The unit direction from the planet's centre (Godot axes)."""
    s = math.sin(theta)
    return Vector((s * math.cos(phi), math.cos(theta), s * math.sin(phi)))


def frame(c):
    """East and north at a direction c (Godot axes), as planet.gd's island_radius has them."""
    east = UP.cross(c)
    east = Vector((1, 0, 0)) if east.length < 0.001 else east.normalized()
    return east, c.cross(east)


def offset(c, dx, dz):
    """The direction dx metres east and dz north of c (along the surface)."""
    east, north = frame(c)
    t = east * dx + north * dz
    s = t.length / R_ICE
    if s < 1e-9:
        return c.copy()
    return (c * math.cos(s) + t.normalized() * math.sin(s)).normalized()


def island_c(isl):
    return dir_g(isl[0], isl[1])


def edge_r(isl, a):
    _t, _p, radius, s = isl
    return radius * (1 + 0.10 * math.sin(3 * a + s) + 0.06 * math.sin(5 * a + 2 * s))


def island_in(isl, d):
    """Metres inside the island's edge at the direction d (negative outside)."""
    c = island_c(isl)
    east, north = frame(c)
    a = math.atan2(d.dot(north), d.dot(east))
    return edge_r(isl, a) - R_ICE * c.angle(d)


def ice_edge(d):
    """planet.gd's inside_pond: metres to the nearest island's edge, positive on the ice."""
    return min(-island_in(isl, d) for isl in ISLANDS)


def smooth(a, b, v):
    t = min(1.0, max(0.0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)


def n3(d, s, seed):
    """Seamless noise over the sphere: read at the direction itself."""
    return noise.noise(d * s + Vector((seed, -seed * 0.7, seed * 0.31)))


def bed_depth(d):
    """How deep the bed is under the ice's top (metres): 0.7-1.7 in the open, rising to the islands."""
    base = 1.2 + 0.35 * n3(d, 1.7, 2.2) + 0.15 * n3(d, 4.0, 5.1)
    return 0.18 + (base - 0.18) * smooth(0.0, 4.5, ice_edge(d))


def snow_h(isl, e_in, d):
    """Snow height above the ice's sphere on an island, e_in metres in from its edge."""
    r = isl[2]
    h = 0.30 * smooth(0.0, 0.5, e_in)
    h += 0.22 * smooth(0.8, r * 0.85, e_in)
    h += 0.07 * smooth(1.0, 3.0, e_in) * (n3(d, 2.6, 3.1) * 0.6 + n3(d, 6.5, 8.4) * 0.4)
    return h


# ------------------------------------------------------------------ meshes

def lin(c):
    return tuple(max(0.0, v) for v in c)        # written as picked: Godot shows them as chosen


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def make_object(name, verts, faces, colours=None, mat=None, smooth_shade=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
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
    return [f if face_up(verts, f) >= 0 else list(reversed(f)) for f in faces]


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


def place(d, h=0.0, yaw=0.0, pitch=0.0, roll=0.0, scale=1.0):
    """A matrix putting a part (built in Blender axes, length along +X, its up +Z) at the direction
    d (Godot axes, unit), h metres above the ice's sphere, its up turned to the planet's normal."""
    n = G2B(d)
    tilt = Vector((0, 0, 1)).rotation_difference(n).to_matrix().to_4x4()
    return (Matrix.Translation(n * (R_ICE + h)) @ tilt @ Matrix.Rotation(yaw, 4, "Z")
            @ Matrix.Rotation(pitch, 4, "Y") @ Matrix.Rotation(roll, 4, "X") @ Matrix.Scale(scale, 4))


# ------------------------------------------------------------------ weed, stones, branch, mitten

def frond(acc, d, h0, height, lean, twist, seed):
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
    acc.add(deform(sphere(4, 14), shape), place(d, h0, yaw=rnd.uniform(0, TAU)), colour, "frond")


def weed_clump(acc, c, top, seed):
    rnd = random.Random(seed)
    for k in range(rnd.randint(6, 9)):
        d = offset(c, rnd.uniform(-0.35, 0.35), rnd.uniform(-0.35, 0.35))
        by = -bed_depth(d) - 0.03
        h = max(0.3, (top + rnd.uniform(-0.25, 0.05)) - by)
        frond(acc, d, by, h, rnd.uniform(-0.25, 0.25), rnd.uniform(-1.5, 1.5), seed * 31 + k)


def stone(acc, d, h, size, seed, sub=2, flat=0.55, palette=None, snow=False):
    rnd = random.Random(seed)
    tones = palette or [(0.34, 0.33, 0.30), (0.42, 0.38, 0.32), (0.28, 0.30, 0.31), (0.48, 0.44, 0.38)]
    tone = rnd.choice(tones)
    off = Vector((rnd.uniform(0, 50), rnd.uniform(0, 50), rnd.uniform(0, 50)))
    rnd_x = rnd.uniform(0.9, 1.4)

    def shape(co):
        dd = co.normalized()
        k = 1 + 0.22 * noise.noise(dd * 1.6 + off) + 0.08 * noise.noise(dd * 4.0 + off)
        return Vector((dd.x * size * k * rnd_x, dd.y * size * k, dd.z * size * k * flat))

    def colour(co, n):
        c = mix(tone, (tone[0] * 0.6, tone[1] * 0.6, tone[2] * 0.6), 0.5 + 0.5 * noise.noise(co * 9.0 + off))
        if snow and n.z > 0.45 and co.z > size * flat * 0.15:
            return (0.93, 0.95, 1.0)
        return c
    acc.add(deform(ico(sub), shape), place(d, h, yaw=rnd.uniform(0, TAU)), colour, "stone")


def branch(acc, d, h, yaw, pitch):
    bark = lambda co, n: mix((0.22, 0.16, 0.11), (0.34, 0.26, 0.18), 0.5 + 0.5 * noise.noise(co * 40.0))
    M = place(d, h, yaw, pitch)
    parts = [((0, 0, 0), 0.0, 0.022, 0.012, 0.9), ((0.25, 0, 0), 0.7, 0.012, 0.005, 0.35),
             ((0.55, 0, 0), -0.6, 0.009, 0.004, 0.25)]
    for (px, py, pz), ang, r1, r2, ln in parts:
        bm = cone(7, r1, r2, ln)
        rot = Matrix.Translation((px, py, pz)) @ Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "Y") \
            @ Matrix.Translation((0, 0, ln / 2))
        bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)
        acc.add(bm, M, bark, "twig")


def leaf(acc, d, h, yaw, tilt, seed):
    rnd = random.Random(seed)
    tone = rnd.choice([(0.62, 0.34, 0.12), (0.52, 0.30, 0.14), (0.70, 0.50, 0.18), (0.45, 0.22, 0.10)])
    size = rnd.uniform(0.05, 0.08)

    def shape(co):
        t = (co.x + 1) / 2
        wide = math.sin(math.pi * t ** 0.8)
        return Vector((co.x * size, co.y * size * 0.62 * wide, co.z * 0.003 + 0.01 * math.sin(t * math.pi) * size * 6))
    colour = lambda co, n: mix(tone, (0.28, 0.16, 0.07), 1.0 if abs(co.y) < size * 0.04 else 0.0)
    acc.add(deform(sphere(10, 6), shape), place(d, h, yaw, tilt, rnd.uniform(-0.3, 0.3)), colour, "leaf")


def mitten(acc, d, h, yaw):
    red, dark, cream = (0.78, 0.10, 0.10), (0.55, 0.05, 0.06), (0.95, 0.92, 0.84)
    M = place(d, h, yaw, 0.08, 0.2)

    def knit(co, n):
        row = int((co.x + 1.0) * 60)
        c = red if row % 2 == 0 else dark
        if 0.035 < co.x < 0.06:
            c = cream
        return mix(c, red, 0.35)

    hand = deform(sphere(16, 10), lambda co: Vector((co.x * 0.085, co.y * 0.055, co.z * 0.025)))
    acc.add(hand, M, knit, "hand")
    thumb = deform(sphere(10, 7), lambda co: Vector((co.x * 0.04, co.y * 0.018, co.z * 0.018)))
    bmesh.ops.transform(thumb, matrix=Matrix.Translation((-0.005, 0.058, 0.0)) @ Matrix.Rotation(0.75, 4, "Z"),
                        verts=thumb.verts)
    acc.add(thumb, M, knit, "thumb")
    cuff = cone(16, 0.044, 0.046, 0.05)
    bmesh.ops.transform(cuff, matrix=Matrix.Translation((-0.105, 0, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Y"),
                        verts=cuff.verts)
    deform(cuff, lambda co: Vector((co.x, co.y, co.z * 0.55)))

    def ribbed(co, n):
        rib = round(math.atan2(co.z, co.y) / (math.tau / 16))
        return cream if rib % 2 == 0 else red
    acc.add(cuff, M, ribbed, "cuff")


# ------------------------------------------------------------------ the build

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def ico_sheet(sub):
    bm = ico(sub, 1.0)
    verts = [Vector((v.co.x, v.co.y, v.co.z)).normalized() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return verts, faces


def b2g(v):
    return Vector((v.x, v.z, -v.y))


def build_ice():
    verts, faces = ico_sheet(6)
    verts = [v * R_ICE for v in verts]
    return make_object("ice_surface", verts, upward(verts, faces))


def build_bed(mat):
    unit, faces = ico_sheet(5)
    verts, cols = [], []
    for u in unit:
        d = b2g(u)
        depth = bed_depth(d)
        verts.append(u * (R_ICE - depth))
        e = ice_edge(d)
        silt = 0.5 + 0.5 * n3(d, 7.7, 1.7)
        dark = smooth(0.15, 0.55, n3(d, 2.6, 9.2))
        c = mix((0.36, 0.33, 0.24), (0.30, 0.34, 0.27), silt)
        c = mix(c, (0.17, 0.17, 0.13), dark * 0.8)
        c = mix(c, (0.46, 0.42, 0.33), smooth(3.0, 0.5, e) * 0.6)     # paler sand by the islands
        cols.append(c)
    return make_object("pond_bed", verts, upward(verts, faces), cols, mat=mat)


# rings across an island, as fractions of the way from its centre to its edge; then a skirt
RING_S = [0.0, 0.18, 0.36, 0.52, 0.66, 0.78, 0.87, 0.93, 0.97, 1.0]
SKIRT = 0.18        # metres past the edge, tucked 0.06 under the ice


def island_point(isl, a, s_m, h):
    c = island_c(isl)
    east, north = frame(c)
    t = east * math.cos(a) + north * math.sin(a)
    d = (c * math.cos(s_m / R_ICE) + t * math.sin(s_m / R_ICE)).normalized()
    return d * (R_ICE + h), d


def build_ground(mat):
    verts, faces = [], []
    for isl in ISLANDS:
        around = max(28, int(TAU * isl[2] / 0.45))
        base = len(verts)
        verts.append(G2B(island_point(isl, 0.0, 0.0, snow_h(isl, edge_r(isl, 0.0), island_c(isl)))[0]))
        rings = RING_S[1:] + [None]
        for k, f in enumerate(rings):
            for i in range(around):
                a = TAU * i / around
                r = edge_r(isl, a)
                if f is None:
                    p, _d = island_point(isl, a, r + SKIRT, -0.06)
                else:
                    s_m = r * f
                    _p, d = island_point(isl, a, s_m, 0.0)
                    p, _d = island_point(isl, a, s_m, snow_h(isl, r - s_m, d))
                verts.append(G2B(p))
        for i in range(around):
            faces.append([base, base + 1 + i, base + 1 + (i + 1) % around])
        for k in range(len(rings) - 1):
            a0, b0 = base + 1 + k * around, base + 1 + (k + 1) * around
            for i in range(around):
                j = (i + 1) % around
                faces.append([a0 + i, a0 + j, b0 + j, b0 + i])
    return make_object("ground", verts, upward(verts, faces), mat=mat)


def surface(isl, a, s_m):
    """A point on an island's snow and its outward normal (Godot axes)."""
    def p(aa, ss):
        _q, d = island_point(isl, aa, ss, 0.0)
        return island_point(isl, aa, ss, snow_h(isl, edge_r(isl, aa) - ss, d))[0]
    e = 1e-3
    at = p(a, s_m)
    u = p(a, s_m + e) - p(a, max(0.0, s_m - e))
    east, north = frame(island_c(isl))
    t = (-east * math.sin(a) + north * math.cos(a))
    v = p(a + e, s_m) - p(a - e, s_m) if s_m > 0.05 else t * 2e-3
    n = u.cross(v).normalized()
    return at, (n if n.dot(at) > 0 else -n)


def tree_spots():
    """Trees on the first eight islands, at least 2.7 m apart and 1.6 m in from the edge."""
    out = []
    rnd = random.Random(5)
    for k, count in enumerate(TREES_ON):
        isl = ISLANDS[k]
        placed = []
        tries = 0
        while len(placed) < count and tries < 400:
            tries += 1
            a = rnd.uniform(0, TAU)
            s_m = 0.0 if count == 1 else rnd.uniform(0.0, max(0.1, edge_r(isl, a) - 1.6))
            at, n = surface(isl, a, s_m)
            if edge_r(isl, a) - s_m < 1.6:
                continue
            if all((at - q).length > 2.7 for q, _n in placed):
                placed.append((at, n))
        out += placed
    return out


def build_rocks(mat, trees):
    acc = Accum("rim_rocks")
    rnd = random.Random(19)
    k = 0
    for isl in ISLANDS[:8]:
        for _ in range(2):
            a = rnd.uniform(0, TAU)
            s_m = edge_r(isl, a) - 0.55
            at, _n = surface(isl, a, s_m)
            if any((at - q).length < 1.8 for q, _nn in trees):
                continue
            size = rnd.uniform(0.38, 0.6)
            d = at.normalized()
            stone(acc, d, at.length - R_ICE - size * 0.2, size, 100 + k, sub=3, flat=0.75,
                  palette=[(0.20, 0.20, 0.22), (0.26, 0.25, 0.24)], snow=True)
            k += 1
    return acc.make(mat)


def patch_spots():
    """Places on the open ice for patches of frozen things: 3.5 m out from any island, 8 m apart."""
    rnd = random.Random(23)
    out = []
    tries = 0
    while len(out) < 22 and tries < 5000:
        tries += 1
        z = rnd.uniform(-1, 1)
        f = rnd.uniform(0, TAU)
        s = math.sqrt(1 - z * z)
        d = Vector((s * math.cos(f), z, s * math.sin(f)))
        if ice_edge(d) < 3.5 or R_ICE * d.angle(START) < 2.5:
            continue
        if all(R_ICE * d.angle(o) > 8.0 for o in out):
            out.append(d)
    return out


def build_frozen(life, wool, earth):
    out = []
    for k, c in enumerate(patch_spots()):
        rnd = random.Random(400 + k)
        lives = Accum("frozen_life_%d" % (k + 1))
        if rnd.random() < 0.8:
            weed_clump(lives, c, rnd.uniform(-0.45, -0.3), 40 + k)
        for j in range(rnd.randint(1, 4)):
            d = offset(c, rnd.uniform(-2.0, 2.0), rnd.uniform(-2.0, 2.0))
            leaf(lives, d, -rnd.uniform(0.12, 0.3), rnd.uniform(0, TAU), rnd.uniform(-0.3, 0.3), 300 + k * 10 + j)
        if lives.v:
            out.append(lives.make(life))
        stones = Accum("frozen_stones_%d" % (k + 1))
        for j in range(rnd.randint(3, 6)):
            d = offset(c, rnd.uniform(-2.2, 2.2), rnd.uniform(-2.2, 2.2))
            size = rnd.uniform(0.05, 0.22)
            stone(stones, d, -bed_depth(d) + size * 0.2, size, 200 + k * 10 + j, sub=2 if size > 0.1 else 1)
        out.append(stones.make(earth))
    # a fallen branch near the surface with loose leaves, and the lost mitten, both near the start
    a = Accum("frozen_branch")
    c = offset(START, -1.5, 3.0)
    branch(a, c, -0.32, 2.1, 0.12)
    for k, (dx, h, dz) in enumerate([(0.7, -0.14, 0.7), (2.1, -0.22, -0.7), (-1.0, -0.12, -1.6), (-2.5, -0.18, 1.0)]):
        leaf(a, offset(c, dx, dz), h, random.Random(k).uniform(0, TAU), random.Random(k + 9).uniform(-0.3, 0.3), 300 + k)
    out.append(a.make(life))
    a = Accum("frozen_mitten")
    mitten(a, offset(START, 4.0, -2.5), -0.15, 0.9)
    out.append(a.make(wool))
    return out


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def main():
    clear()
    snow = material("snow", 0.9, vertex=False)
    earth = material("pond_earth", 1.0)
    life = material("frozen_life", 0.6)
    wool = material("wool", 1.0)
    rock = material("rock", 0.85)
    trees = tree_spots()
    objs = [build_ice(), build_bed(earth), build_ground(snow), build_rocks(rock, trees)]
    objs += build_frozen(life, wool, earth)
    total_frozen = 0
    for ob in objs:
        t = tris(ob)
        if ob.name.startswith("frozen_"):
            total_frozen += t
        else:
            print("TRIS %-18s %6d" % (ob.name, t))
    print("TRIS frozen total", total_frozen, "in", sum(1 for o in objs if o.name.startswith("frozen_")), "objects")
    for ob in objs[:3]:
        down = sum(1 for p in ob.data.polygons if p.normal.dot(p.center) < 0)
        print("FACES IN", ob.name, down)
        if down:
            BAD.append((ob.name, "faces in", down))
    gap = min(R_ICE * island_c(a).angle(island_c(b)) - a[2] * 1.16 - b[2] * 1.16
              for i, a in enumerate(ISLANDS) for b in ISLANDS[i + 1:])
    print("GAP closest islands %.1f m apart (edge to edge, worst case)" % gap)
    print("START on ice %.1f m from the nearest island" % ice_edge(START))
    print("ICE share %.0f%%" % (100.0 * sum(1 for i in range(4000) if ice_edge(fib(i, 4000)) > 0) / 4000))
    for at, n in trees:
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


def fib(i, n):
    """Evenly spread directions (a Fibonacci sphere), for measuring shares of the surface."""
    z = 1 - 2 * (i + 0.5) / n
    s = math.sqrt(1 - z * z)
    f = i * math.pi * (3 - math.sqrt(5))
    return Vector((s * math.cos(f), z, s * math.sin(f)))


main()
