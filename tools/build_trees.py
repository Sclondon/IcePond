"""Snowy evergreens for the clearing round the pond: three sizes, each full and low, plus a ribbon.

    blender -b --factory-startup --python tools/build_trees.py

Saves blend/trees.blend (editable) and models/trees/tree_<a|b|c>.glb, each holding the nodes
`tree` (full), `tree_low` (far trees and phones) and `ribbon` (red swags under two tiers), and
models/trees/trees.json: for each variant its height, the bough tips of every tier and the top,
in Godot's axes (x, y up, z = -Blender y), which scripts/decorated_tree.gd hangs the lights and
ornaments from.

How it is built (the usual way for stylised game conifers: stacked tiers of solid, drooping
"skirts" with snow as its own layer on top, not alpha cards, which overdraw on phones):
- each tier is a closed solid of revolution with a scalloped, drooping edge (a lobe per bough);
  the needles are suggested by the lobes and by stripes in the vertex colours;
- each tier has a snow cap: a closed, soft-edged layer lying on its top, thicker near the trunk,
  reaching further over the lobes and curling over their tips;
- all colour is in vertex colours (one material, no textures, no custom shader).
Every closed part is checked for inside-out faces by ray parity before the parts are joined.
"""
import bpy, bmesh, math, os, json, random
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "models", "trees")
BLEND = os.path.join(ROOT, "blend", "trees.blend")
os.makedirs(OUT, exist_ok=True)

VARIANTS = {
    "a": dict(height=4.5, tiers=5, radius=1.45, lobes=8, seed=3, trunk=0.16),
    "b": dict(height=6.0, tiers=6, radius=1.85, lobes=9, seed=7, trunk=0.19),
    "c": dict(height=7.5, tiers=7, radius=2.15, lobes=10, seed=11, trunk=0.22),
}

NEEDLE = Vector((0.085, 0.27, 0.19))
NEEDLE_TIP = Vector((0.19, 0.43, 0.27))
NEEDLE_DARK = Vector((0.035, 0.13, 0.11))
SNOW = Vector((0.97, 0.98, 1.0))
SNOW_SHADE = Vector((0.70, 0.79, 0.95))
BARK = Vector((0.30, 0.17, 0.10))
BARK_DARK = Vector((0.18, 0.10, 0.06))
RIBBON = Vector((0.78, 0.07, 0.10))
RIBBON_EDGE = Vector((0.95, 0.72, 0.25))


class Part:
    """One closed piece: points, colours, faces (quads or tris)."""
    def __init__(self, name):
        self.name, self.v, self.c, self.f = name, [], [], []

    def add(self, p, col):
        self.v.append(Vector(p))
        self.c.append(Vector(col))
        return len(self.v) - 1


def loft(part, rings, closed_profile=True):
    """rings[j][k] = (point, colour); j round the axis (closed), k along the profile."""
    idx = [[part.add(p, c) for p, c in ring] for ring in rings]
    nj, nk = len(idx), len(idx[0])
    kk = nk if closed_profile else nk - 1
    for j in range(nj):
        for k in range(kk):
            a, b = idx[j][k], idx[(j + 1) % nj][k]
            c, d = idx[(j + 1) % nj][(k + 1) % nk], idx[j][(k + 1) % nk]
            part.f.append((a, b, c, d))


def lobe(theta, k, phase):
    return (0.5 + 0.5 * math.cos(k * (theta - phase))) ** 1.6


def smooth01(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def tier_shape(t):
    """For a tier dict, the top surface point at (theta, s), s 0 trunk .. 1 edge (and a little past)."""
    def top(theta, s):
        L = lobe(theta, t["lobes"], t["phase"])
        R = t["r_edge"] * (0.82 + 0.18 * L)
        r = t["r0"] + (R - t["r0"]) * s
        z_edge = t["z_edge"] - t["droop"] * L + (1 - L) * t["scallop"]
        # flat-ish near the trunk, drooping toward the tips
        z = t["z_top"] + (z_edge - t["z_top"]) * (s ** 1.45)
        return Vector((r * math.cos(theta), r * math.sin(theta), z)), L
    return top


def build_tier(t, seg_per_lobe, prof, rng):
    top = tier_shape(t)
    n = t["lobes"] * seg_per_lobe
    rings = []
    for j in range(n):
        th = 2 * math.pi * j / n
        stripe = 0.5 + 0.5 * math.sin(th * t["lobes"] * 3 + t["phase"] * 7)
        ring = []
        ss = [0.0, 0.45, 0.8, 1.0] if prof == "full" else [0.0, 1.0]
        for s in ss:
            p, L = top(th, s)
            col = NEEDLE.lerp(NEEDLE_TIP, s * (0.4 + 0.6 * L) * (0.7 + 0.3 * stripe))
            ring.append((p, col))
        # the lip just past the tip, then back under the bough, then the trunk
        p, L = top(th, 1.0)
        out = Vector((p.x, p.y, 0)).normalized()
        rs = t["r_edge"]
        ring.append((p + out * 0.03 * rs - Vector((0, 0, 0.035 * rs)), NEEDLE_TIP * 0.8))
        under_r = t["r_edge"] * (0.80 if prof == "full" else 0.75)
        u = Vector((math.cos(th), math.sin(th), 0))
        if True:      # (the low twin too: without it small tiers fold at the lip)
            ring.append((u * (under_r * (0.86 + 0.14 * L)) + Vector((0, 0, p.z + 0.07 * rs)), NEEDLE_DARK))
        ring.append((u * t["r0"] + Vector((0, 0, t["z_top"] - t["thick"])), NEEDLE_DARK))
        rings.append(ring)
    part = Part("tier")
    loft(part, rings)
    return part


def build_cap(t, seg_per_lobe, prof, rng):
    """Snow on a tier: from the trunk out to `reach` (past 1 over the lobe tips), lying on the top."""
    top = tier_shape(t)
    n = t["lobes"] * seg_per_lobe
    rings = []
    for j in range(n):
        th = 2 * math.pi * j / n
        L = lobe(th, t["lobes"], t["phase"])
        reach = 0.64 + 0.36 * L + 0.05 * math.sin(th * 5 + t["phase"] * 3)
        thick = t["snow"] * (0.75 + 0.35 * L)
        ss = [0.0, 0.5, 0.85] if prof == "full" else [0.0, 0.8]
        ring = []
        # underside (sunk a little into the tier), from the trunk out
        for s in ss:
            p, _ = top(th, s * reach)
            ring.append((p - Vector((0, 0, 0.03)), SNOW_SHADE))
        # the soft rounded lip, curling over the edge
        p_end, _ = top(th, reach)
        p_in, _ = top(th, reach * 0.9)
        out = Vector((p_end.x, p_end.y, 0)).normalized()
        ring.append((p_end + out * 0.05 - Vector((0, 0, 0.03 + 0.04 * L)), SNOW_SHADE))
        if prof == "full":
            ring.append((p_end + out * 0.03 + Vector((0, 0, thick * 0.45)), SNOW.lerp(SNOW_SHADE, 0.35)))
        # the top of the snow, back toward the trunk, thickest in the middle
        for s in reversed(ss):
            p, _ = top(th, s * reach)
            bulge = thick * (0.65 + 0.35 * math.sin(math.pi * min(1.0, s * 1.1 + 0.1)))
            ring.append((p + Vector((0, 0, bulge)), SNOW))
        rings.append(ring)
    part = Part("cap")
    loft(part, rings)
    return part


def build_trunk(height, radius, sides):
    part = Part("trunk")
    rings = []
    for j in range(sides):
        th = 2 * math.pi * j / sides
        u = Vector((math.cos(th), math.sin(th), 0))
        shade = BARK.lerp(BARK_DARK, 0.5 + 0.5 * math.sin(th * 3))
        rings.append([(u * 0.001 + Vector((0, 0, -0.3)), shade),
                      (u * radius * 1.25 + Vector((0, 0, -0.3)), shade),
                      (u * radius + Vector((0, 0, 0.3)), shade),
                      (u * radius * 0.25 + Vector((0, 0, height)), shade),
                      (u * 0.001 + Vector((0, 0, height)), shade)])
    loft(part, rings, closed_profile=False)
    return part


def build_ribbon(hooks, width=0.11, thick=0.014, steps=7):
    """Red swags between hooks (pairs), a thin closed band hanging edge-down."""
    part = Part("ribbon")
    for a, b in hooks:
        a, b = Vector(a), Vector(b)
        sag = (a - b).length * 0.22
        rings = []
        pts = []
        for i in range(steps + 1):
            s = i / steps
            p = a.lerp(b, s) - Vector((0, 0, sag * 4 * s * (1 - s)))
            pts.append(p)
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, steps)] - pts[max(i - 1, 0)]).normalized()
            out = Vector((p.x, p.y, 0)).normalized()
            up = d.cross(out).normalized()
            if up.z < 0:
                up = -up
            side = out * thick / 2
            hw = up * width / 2
            rings.append([p + hw + side, p - hw + side, p - hw - side, p + hw - side])
        # sweep with closed square cross-section; end caps
        base = len(part.v)
        for ring in rings:
            for k, q in enumerate(ring):
                part.add(q, RIBBON if k in (0, 1) or True else RIBBON_EDGE)
        for i in range(steps):
            for k in range(4):
                a0 = base + i * 4 + k
                b0 = base + i * 4 + (k + 1) % 4
                part.f.append((a0, b0, b0 + 4, a0 + 4))
        part.f.append(tuple(base + k for k in range(4)))
        last = base + steps * 4
        part.f.append(tuple(last + k for k in range(4)))
    return part


def to_bmesh(part):
    bm = bmesh.new()
    col = bm.verts.layers.float_color.new("Col")      # (layers first: making one moves the verts)
    vs = [bm.verts.new(p) for p in part.v]
    bm.verts.ensure_lookup_table()
    for v, c in zip(vs, part.c):
        v[col] = (c.x, c.y, c.z, 1.0)
    for f in part.f:
        try:
            bm.faces.new([vs[i] for i in f])
        except ValueError:
            pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    # drop faces collapsed to nothing at the poles
    bad = [f for f in bm.faces if f.calc_area() < 1e-10]
    bmesh.ops.delete(bm, geom=bad, context="FACES")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def inside_out(bm):
    """Faces whose outward side points into their own part: a ray from each triangle's middle
    along its normal must leave the part an even number of times (0, 2, ...)."""
    tm = bm.copy()
    bmesh.ops.triangulate(tm, faces=tm.faces)
    tree = BVHTree.FromBMesh(tm)
    bad = 0
    for f in tm.faces:
        if f.calc_area() < 1e-8:
            continue
        # three rays a little apart, by majority, so one grazing an edge between two faces
        # (counted twice or not at all) does not decide it
        side = f.edges[0].calc_length() and (f.verts[1].co - f.verts[0].co).normalized()
        other = f.normal.cross(side)
        odd = 0
        for d in (f.normal, (f.normal + side * 0.13).normalized(), (f.normal - other * 0.11).normalized()):
            hits, p = 0, f.calc_center_median() + d * 1e-4
            for _ in range(16):
                loc, nrm, idx, dist = tree.ray_cast(p, d)
                if loc is None:
                    break
                hits += 1
                p = loc + d * 1e-4
            odd += hits % 2
        if odd >= 2:
            bad += 1
    n = len(tm.faces)
    tm.free()
    return bad, n


def make_object(name, parts, mat):
    me = bpy.data.meshes.new(name)
    big = bmesh.new()
    col_big = big.verts.layers.float_color.new("Col")
    report = []
    for part in parts:
        bm = to_bmesh(part)
        bad, n = inside_out(bm)
        if bad:
            # flip a part wound the wrong way round as a whole, then check again
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
            bad2, _ = inside_out(bm)
            if bad2 < bad:
                bad = bad2
        report.append((part.name, bad, n))
        col = bm.verts.layers.float_color["Col"]
        tmp = bpy.data.meshes.new("tmp")
        bm.to_mesh(tmp)
        bm.free()
        big.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
    big.to_mesh(me)
    big.free()
    me.color_attributes.active_color = me.color_attributes["Col"]
    me.color_attributes.render_color_index = me.color_attributes.find("Col")
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    worst = [r for r in report if r[1]]
    print(f"MESH {name}: {tris} triangles, {len(parts)} parts, inside-out faces: "
          f"{sum(r[1] for r in report)}" + (f" in {worst}" if worst else ""))
    return ob, tris


def material():
    mat = bpy.data.materials.new("tree_paint")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.92
    return mat


def tiers_of(cfg):
    rng = random.Random(cfg["seed"])
    H, n, R = cfg["height"], cfg["tiers"], cfg["radius"]
    z0 = 0.55
    out = []
    span = (H * 0.86 - z0)
    for i in range(n):
        u = i / (n - 1)
        r_edge = R * (1.0 - 0.80 * u ** 0.9)
        z_edge = z0 + span * (u ** 0.92)
        height = span / n * 1.95 * (1.0 - 0.25 * u)
        z_top = z_edge + height if i < n - 1 else H
        trunk_r = cfg["trunk"] * (1 - 0.75 * min(1.0, z_top / H))
        lobes = max(5, round(cfg["lobes"] * (r_edge / R) ** 0.55))
        out.append(dict(r_edge=r_edge, z_edge=z_edge, z_top=z_top, r0=max(0.03, trunk_r) if i < n - 1 else 0.02,
                        lobes=lobes, phase=rng.uniform(0, 6.28), droop=0.13 * r_edge, scallop=0.10 * r_edge,
                        thick=height * 0.35, snow=0.10 + 0.05 * r_edge))
    return out


def godot(p):
    return [round(p[0], 4), round(p[2], 4), round(-p[1], 4)]


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = material()
    info = {}
    for key, cfg in VARIANTS.items():
        rng = random.Random(cfg["seed"])
        tiers = tiers_of(cfg)
        coll = bpy.data.collections.new("tree_" + key)
        bpy.context.scene.collection.children.link(coll)
        lc = bpy.context.view_layer.layer_collection.children[coll.name]
        bpy.context.view_layer.active_layer_collection = lc
        objs = []
        counts = {}
        for detail in ("full", "low"):
            parts = [build_trunk(cfg["height"] * 0.8, cfg["trunk"], 8 if detail == "full" else 5)]
            for t in tiers:
                spl = 3 if detail == "full" else 2
                lobes_saved = t["lobes"]
                if detail == "low":
                    t = dict(t, lobes=max(4, t["lobes"] - 2))
                parts.append(build_tier(t, spl, detail, rng))
                parts.append(build_cap(t, spl, detail, rng))
            ob, tris = make_object(f"tree_{key}" if detail == "full" else f"tree_{key}_low", parts, mat)
            objs.append(ob)
            counts[detail] = tris
        # bough tips and the ribbon's hooks (two tiers, every other gap)
        tier_info = []
        ribbon_hooks = []
        for i, t in enumerate(tiers):
            top = tier_shape(t)
            tips = []
            for k in range(t["lobes"]):
                th = t["phase"] + 2 * math.pi * k / t["lobes"]
                p, _ = top(th, 1.0)
                out = Vector((p.x, p.y, 0)).normalized()
                tips.append(p + out * 0.06)
            tier_info.append({"tips": [godot(p) for p in tips], "edge_r": round(t["r_edge"], 3),
                              "edge_y": round(t["z_edge"], 3)})
            if i in (1, len(tiers) - 3):
                for k in range(0, len(tips), 2):
                    ribbon_hooks.append((tips[k] + Vector((0, 0, 0.04)), tips[(k + 1) % len(tips)] + Vector((0, 0, 0.04))))
        rob, rtris = make_object(f"ribbon_{key}", [build_ribbon([h]) for h in ribbon_hooks], mat)
        counts["ribbon"] = rtris
        objs.append(rob)
        info[key] = {"height": cfg["height"], "top": godot((0, 0, cfg["height"])), "tiers": tier_info,
                     "triangles": counts}
        # export this variant alone
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f"tree_{key}.glb"), use_selection=True,
                                  export_format="GLB", export_yup=True, export_apply=True)
        print(f"VARIANT {key}: {counts}")
    # spread the variants apart in the .blend so they can be looked at side by side
    for i, key in enumerate(VARIANTS):
        for o in bpy.data.collections["tree_" + key].objects:
            o.location.x = i * 6.0
            if o.name.endswith("_low"):
                o.location.y = 6.0
    with open(os.path.join(OUT, "trees.json"), "w") as fh:
        json.dump(info, fh, indent=1)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("DONE")


main()
