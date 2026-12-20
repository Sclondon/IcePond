"""The three small planetoids round the home planet (see scripts/worlds.gd, kept in step: centres,
radii, islands, ramps). Built in Blender, saved editable as blend/planetoids.blend, exported to
models/planets/planetoids.glb.

    blender -b --python tools/build_planetoids.py

Each planetoid, at the origin (the game puts it at its centre), has:
  <name>_ice      the ice shell (the game draws it with the ice shader), its outer surface
  <name>_bed      the rock under the ice, vertex coloured
  <name>_snow     (garden only) snow islands: a shell domed up over each island, tucked just under
                  the ice everywhere else
  <name>_*_low    low-detail twins of each, for when the planetoid is far off
rink: tiny (8 m), all smooth ice, for speed. ridges (13 m): two rolling ridges round it and five
kicker ramps that rise 0.85 m over 3 m and drop off sharply (to launch off). garden (12 m): six
snow islands for crystals and judges.
"""
import bpy
import bmesh
import math
import os
from mathutils import Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GLB = os.path.join(ROOT, "models", "planets", "planetoids.glb")
BLEND = os.path.join(ROOT, "blend", "planetoids.blend")

BODIES = {
    "rink": {"r": 8.0, "sub": 5},
    "ridges": {"r": 13.0, "sub": 6},
    "garden": {"r": 12.0, "sub": 5,
               "islands": [[0.5, 0.3, 2.6, 1.0], [1.2, 2.4, 3.0, 2.0], [1.9, -1.0, 2.4, 3.0],
                           [2.6, 1.5, 2.8, 4.0], [1.4, -2.6, 2.2, 5.0], [0.9, 4.4, 1.8, 6.0]]},
}
# ridges' kicker ramps: [theta, phi, heading (radians from east toward north)] (worlds.gd RAMPS)
RAMPS = [[0.35, 0.0, 0.0], [1.1, 1.9, 1.2], [1.6, -1.3, 2.6], [2.2, 3.0, 0.4], [2.7, -2.4, 4.0]]
RIDGE_AXES = [Vector((1.0, 0.0, 0.3)).normalized(), Vector((0.2, 1.0, -0.5)).normalized()]


def dir_of(theta, phi):
    # Godot's (x, y-up, z) -> Blender (x, -z, y): the glTF export turns it back
    g = Vector((math.sin(theta) * math.cos(phi), math.cos(theta), math.sin(theta) * math.sin(phi)))
    return Vector((g.x, -g.z, g.y))


def g2b(v):
    return Vector((v.x, -v.z, v.y))


def island_radius(c, radius, s, d):
    # Planet.island_radius, in Blender's axes (Godot's up is Blender's +Z)
    up = Vector((0, 0, 1))
    east = up.cross(c)
    if east.length < 0.001:
        east = Vector((1, 0, 0))
    east.normalize()
    north = c.cross(east)
    # (the axis swap is a rotation, so crosses and angles come out as in the game)
    a = math.atan2(d.dot(north), d.dot(east))
    return radius * (1.0 + 0.10 * math.sin(3.0 * a + s) + 0.06 * math.sin(5.0 * a + 2.0 * s))


def island_edge(n, r, islands):
    best = 1e9
    for t, p, rad, s in islands:
        c = dir_of(t, p)
        ang = c.angle(n) if c.dot(n) < 0.99999 else 0.0
        best = min(best, r * ang - island_radius(c, rad, s, n))
    return best


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def ridges_height(n, r):
    h = 0.0
    for ax in RIDGE_AXES:
        s = math.asin(max(-1.0, min(1.0, n.dot(ax)))) * r
        # longitude round the ridge's axis: the ridge rolls up and down along its length
        e = ax.cross(Vector((0.3, 0.2, 1.0))).normalized()
        f = ax.cross(e)
        lon = math.atan2(n.dot(f), n.dot(e))
        h += 0.45 * math.exp(-(s / 0.9) ** 2) * (0.55 + 0.45 * math.cos(4.0 * lon))
    for t, p, head in RAMPS:
        k = dir_of(t, p)
        if n.dot(k) < 0.8:
            continue
        up = Vector((0, 0, 1))
        east = up.cross(k)
        if east.length < 0.001:
            east = Vector((1, 0, 0))
        east.normalize()
        north = k.cross(east)
        tdir = east * math.cos(head) + north * math.sin(head)
        side = k.cross(tdir)
        u = math.asin(max(-1.0, min(1.0, n.dot(tdir)))) * r
        v = math.asin(max(-1.0, min(1.0, n.dot(side)))) * r
        across = smoothstep(1.4, 1.0, abs(v))
        if -3.0 < u <= 0.0:
            h = max(h, 0.85 * ((u + 3.0) / 3.0) ** 1.4 * across)
        elif 0.0 < u < 0.45:
            h = max(h, 0.85 * (1.0 - u / 0.45) * across)
    return h


def sphere(name, r, sub, height=None, colour=None):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    col = bm.loops.layers.color.new("Col") if colour else None
    for v in bm.verts:
        n = v.co.normalized()
        v.co = n * (r + (height(n) if height else 0.0))
    if colour:
        for f in bm.faces:
            for loop in f.loops:
                loop[col] = colour(loop.vert.co.normalized())
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def bed_colour(n):
    k = noise.noise(n * 3.0) * 0.5 + 0.5
    deep = (0.06, 0.14, 0.30, 1.0)
    teal = (0.10, 0.30, 0.36, 1.0)
    return tuple(deep[i] + (teal[i] - deep[i]) * k for i in range(4))


def snow_colour(_n):
    return (0.96, 0.97, 1.0, 1.0)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    made = []
    for name, b in BODIES.items():
        r = b["r"]
        if name == "ridges":
            h = lambda n, r=r: ridges_height(n, r)
        else:
            h = None
        for tag, sub in (("", b["sub"]), ("_low", 3)):
            made.append(sphere(name + "_ice" + tag, r, sub, h))
            made.append(sphere(name + "_bed" + tag, r - 0.9, max(sub - 1, 3), None, bed_colour))
            if "islands" in b:
                isl = b["islands"]
                def sh(n, r=r, isl=isl):
                    e = island_edge(n, r, isl)
                    return -0.08 if e > 0.0 else 0.06 + 0.32 * smoothstep(0.0, 1.6, -e)
                made.append(sphere(name + "_snow" + tag, r, sub + (1 if tag == "" else 0), sh, snow_colour))
    mat = bpy.data.materials.new("planetoid")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    vc = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    mat.node_tree.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    for o in made:
        o.data.materials.append(mat)
    os.makedirs(os.path.dirname(GLB), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in made:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=GLB, use_selection=True, export_format="GLB", export_yup=True)
    print("BUILT", GLB, "triangles", {o.name: len(o.data.polygons) for o in made})
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)


build()
