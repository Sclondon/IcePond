"""The snow on the clearing's spruces: thick rounded caps on every tier and a round mound at the foot.

    godot --headless --path . --audio-driver Dummy -s res://tools/export_tree_fronds.gd   (first, if the trees changed)
    blender -b --factory-startup --python tools/build_trees.py

The trees themselves are GameCommon's PineTree (needle fronds, built in code: see scripts/decorated_tree.gd,
`pine_for`). This reads their fronds from models/trees/pine_fronds.json and models snow that fits them:
- each tier gets one cap: a closed, pillowy layer lying on the tops of its boughs, from the trunk out to about
  three quarters of each bough, in a lobe along every bough with dips between, thickest over the bough and
  drooping over its end in a rounded lip, so the green tips stick out from under it (the user's reference,
  2026-12-19: a soft stylised spruce with thick rounded snow on each tier);
- a round lumpy mound of snow at the foot, sunk 0.3 m into the ground.
Saves blend/trees.blend (editable) and models/trees/snow_<a|b|c>.glb, each with `caps`, `caps_low`, `mound`,
`mound_low`. Colour is the game's snow shader (no material colour needed); vertex colours shade the undersides.
Every closed part is checked for inside-out faces by ray parity before the parts are joined.
(The low-poly trees this replaced: tools/retired/build_trees_lowpoly.py, models/trees/tree_<a|b|c>.glb.)
"""
import bpy, bmesh, math, os, json
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "models", "trees")
BLEND = os.path.join(ROOT, "blend", "trees.blend")
FRONDS = os.path.join(OUT, "pine_fronds.json")

MOUND = {"a": 0.9, "b": 1.15, "c": 1.4}      # radius (m); scripts/decorated_tree.gd MOUND_RADIUS
SNOW = Vector((0.97, 0.98, 1.0))
SNOW_SHADE = Vector((0.72, 0.80, 0.95))
UP = Vector((0, 0, 1))


def B(p):
    """Godot axes (x, y up, z) to Blender's (x, -z, y): a rotation, so winding is kept."""
    return Vector((p[0], -p[2], p[1]))


class Part:
    def __init__(self, name):
        self.name, self.v, self.c, self.f = name, [], [], []

    def add(self, p, col):
        self.v.append(Vector(p))
        self.c.append(Vector(col))
        return len(self.v) - 1


def loft(part, rings):
    """rings[j][k] = (point, colour); closed both round (j) and along the profile (k)."""
    idx = [[part.add(p, c) for p, c in ring] for ring in rings]
    nj, nk = len(idx), len(idx[0])
    for j in range(nj):
        for k in range(nk):
            a, b = idx[j][k], idx[(j + 1) % nj][k]
            c, d = idx[(j + 1) % nj][(k + 1) % nk], idx[j][(k + 1) % nk]
            part.f.append((a, b, c, d))


def outline(s):
    """How far a frond's needles reach out from its twig, s of the way along (PineTree._outline)."""
    return max(math.sin(math.pi * (0.1 + 0.9 * min(max(s, 0.0), 1.0))), 0.0)


class Frond:
    def __init__(self, d):
        self.line = [B(p) for p in d["line"]]
        self.half = d["half"]
        self.length = d["length"]
        tip = self.line[-1]
        self.az = math.atan2(tip.y, tip.x)

    def at(self, s):
        """(horizontal distance from the trunk, height) of the frond's top surface s of the way along."""
        x = min(max(s, 0.0), 1.0) * (len(self.line) - 1)
        k = min(int(x), len(self.line) - 2)
        p = self.line[k].lerp(self.line[k + 1], x - k)
        h = math.hypot(p.x, p.y)
        # the crossed needle cards stand above the twig: lie on them, sunk a little so needles show at the edges
        return h, p.z + 0.32 * self.half * outline(s)


def tier_cap(fronds, per_frond, ss, thick0, trunk_r):
    fronds = sorted(fronds, key=lambda f: f.az)
    n = len(fronds)
    # (the fronds of a tier leave the trunk at slightly different heights: the cap starts at one ring round
    # the trunk, at their mean height, so it does not twist into a pinch on the axis)
    z_in = sum(f.at(0.0)[1] for f in fronds) / n
    rings = []
    for i in range(n):
        f0, f1 = fronds[i], fronds[(i + 1) % n]
        gap = (f1.az - f0.az) % (2 * math.pi) or 2 * math.pi
        for j in range(per_frond):
            w = j / per_frond
            th = f0.az + gap * w
            lobe = (0.5 + 0.5 * math.cos(2 * math.pi * w)) ** 1.3        # 1 over a bough, 0 between
            reach = 0.74 + 0.16 * lobe
            length = f0.length + (f1.length - f0.length) * w
            thick = thick0 * (0.35 + 0.65 * lobe) * (0.75 + 0.25 * min(length / 1.6, 1.5))
            u = Vector((math.cos(th), math.sin(th), 0))

            def base(s):
                if s <= 0.0:
                    return u * trunk_r + UP * z_in
                h0, z0 = f0.at(s * reach)
                h1, z1 = f1.at(s * reach)
                h = max(h0 + (h1 - h0) * w, trunk_r * 1.2)
                z = z0 + (z1 - z0) * w
                # (between boughs the snow sags into the gap)
                return u * h + UP * (z - 0.08 * (1 - lobe) * s * length * 0.3)

            def bulge(s):
                return 0.55 + 0.45 * math.sin(math.pi * min(1.0, 0.15 + s * 0.95))

            ring = []
            for s in ss:                                   # underside, from the trunk out
                ring.append((base(s) - UP * 0.03, SNOW_SHADE))
            end = base(1.0)
            # the lip: rounded, drooping over the end of the bough
            ring.append((end + u * 0.04 - UP * (0.06 + 0.09 * lobe), SNOW_SHADE))
            ring.append((end + u * (0.11 + 0.04 * lobe) - UP * 0.02 * lobe, SNOW.lerp(SNOW_SHADE, 0.5)))
            ring.append((end + u * (0.13 + 0.04 * lobe) + UP * thick * 0.3, SNOW.lerp(SNOW_SHADE, 0.2)))
            ring.append((end + u * 0.09 + UP * thick * 0.62, SNOW))
            for s in reversed(ss):                         # the top, back to the trunk
                ring.append((base(s) + UP * thick * bulge(s), SNOW))
            rings.append(ring)
    part = Part("cap")
    loft(part, rings)
    return part


def mound(radius, around, rings_n):
    part = Part("mound")
    rings = []
    for j in range(around):
        th = 2 * math.pi * j / around
        wob = 1.0 + 0.07 * math.sin(5 * th + 0.6) + 0.04 * math.sin(9 * th + 2.0)
        u = Vector((math.cos(th), math.sin(th), 0))
        R = radius * wob
        ring = [(UP * -0.3, SNOW_SHADE), (u * R * 1.06 + UP * -0.3, SNOW_SHADE)]
        for k in range(rings_n + 1):
            t = k / rings_n                                # 0 at the rim .. 1 at the trunk
            r = R * (1.0 - t) + 0.02
            z = -0.05 + 0.40 * math.sin(0.5 * math.pi * t) ** 0.8 * (0.9 + 0.1 * radius)
            ring.append((u * r + UP * z, SNOW.lerp(SNOW_SHADE, 0.25 * (1 - t))))
        rings.append(ring)
    loft(part, rings)
    return part


def to_bmesh(part):
    bm = bmesh.new()
    col = bm.verts.layers.float_color.new("Col")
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
    bad = [f for f in bm.faces if f.calc_area() < 1e-10]
    bmesh.ops.delete(bm, geom=bad, context="FACES")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def inside_out(bm):
    """Faces whose outward side points into their own part (a ray along the normal leaves an odd number of times)."""
    tm = bm.copy()
    bmesh.ops.triangulate(tm, faces=tm.faces)
    tree = BVHTree.FromBMesh(tm)
    bad = 0
    for f in tm.faces:
        if f.calc_area() < 1e-8:
            continue
        side = (f.verts[1].co - f.verts[0].co).normalized()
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
    big.verts.layers.float_color.new("Col")
    report = []
    for part in parts:
        bm = to_bmesh(part)
        bad, n = inside_out(bm)
        if bad:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
            bad2, _ = inside_out(bm)
            if bad2 < bad:
                bad = bad2
            else:
                bmesh.ops.reverse_faces(bm, faces=bm.faces)
        report.append((part.name, bad, n))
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
    mat = bpy.data.materials.new("snow")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.9
    return mat


def main():
    data = json.load(open(FRONDS))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = material()
    for i, key in enumerate(("a", "b", "c")):
        coll = bpy.data.collections.new("snow_" + key)
        bpy.context.scene.collection.children.link(coll)
        bpy.context.view_layer.active_layer_collection = bpy.context.view_layer.layer_collection.children[coll.name]
        objs, counts = [], {}
        for detail in ("full", "low"):
            tree = data[key][detail]
            parts = []
            for row in tree["tiers"]:
                fronds = [Frond(f) for f in row["fronds"]]
                mean = sum(f.length for f in fronds) / len(fronds)
                thick = 0.15 + 0.15 * mean
                trunk_r = tree["trunk_radius"] * (1.0 - 0.9 * row["up_tree"]) * 1.4 + 0.03
                if detail == "full":
                    parts.append(tier_cap(fronds, 4, [0.0, 0.3, 0.55, 0.75, 0.9, 1.0], thick, trunk_r))
                else:
                    parts.append(tier_cap(fronds, 2, [0.0, 0.6, 1.0], thick, trunk_r))
            suffix = "" if detail == "full" else "_low"
            ob, tris = make_object("caps" + suffix, parts, mat)
            objs.append(ob)
            counts["caps" + suffix] = tris
            ob, tris = make_object("mound" + suffix, [mound(MOUND[key], 28 if detail == "full" else 12,
                                                             6 if detail == "full" else 3)], mat)
            objs.append(ob)
            counts["mound" + suffix] = tris
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f"snow_{key}.glb"), use_selection=True,
                                  export_format="GLB", export_yup=True, export_apply=True)
        for o in objs:
            o.location.x = i * 6.0
        print(f"VARIANT {key}: {counts}")
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("DONE")


main()
