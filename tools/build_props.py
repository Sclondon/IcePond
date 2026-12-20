"""Props for the planet's snow and ice: ice crystal clusters (to smash with the spin attack) and
the judges' score cards. Built in Blender, saved editable as blend/props.blend, exported to
models/props/crystals.glb and models/props/score_card.glb, with the cards' numbers painted once
into textures/props/card_numbers.png.

    blender -b --python tools/build_props.py

Crystals: three clusters (crystal_a/b/c, 5-9 shards each, about 0.6-1.1 m tall) and the loose
shards they break into (shard_0..2, a few cm to 20 cm). Six-sided shards with a point, flat
facets, vertex colours deep blue at the foot to pale at the tips (the ice's palette). Each
cluster's origin is at its foot, +Z (Godot +Y) along the ground's normal.

Score card: a big plain square panel (white face, red rim) held overhead in both flippers, the face UV-mapped to one cell
of the numbers texture (a 4x3 grid of cells, the number in each: 1-10, then 0, then blank); the
game moves the UVs to the cell it wants. Origin at the middle of the
panel's lower edge (where the flippers hold it), the face toward -Y (Godot +Z).
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GLB_CRYSTALS = os.path.join(ROOT, "models", "props", "crystals.glb")
GLB_CARD = os.path.join(ROOT, "models", "props", "score_card.glb")
NUMBERS_PNG = os.path.join(ROOT, "textures", "props", "card_numbers.png")
BLEND = os.path.join(ROOT, "blend", "props.blend")

DEEP = (0.10, 0.32, 0.62, 1.0)
MID = (0.36, 0.66, 0.90, 1.0)
PALE = (0.78, 0.92, 1.0, 1.0)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def lerp_col(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(4))


def shard_col(t):
    return lerp_col(DEEP, MID, t / 0.5) if t < 0.5 else lerp_col(MID, PALE, (t - 0.5) / 0.5)


def add_shard(bm, col_layer, at, axis, radius, length, sides=6, twist=0.0, tip=0.28):
    """A six-sided crystal: a prism from `at` along `axis`, ending in a point (tip: share of the
    length that is the point). Flat facets."""
    axis = axis.normalized()
    side = axis.cross(Vector((0.3, 0.7, 0.1))).normalized()
    other = axis.cross(side)
    base_r = radius * 0.82
    top = at + axis * length
    neck = at + axis * length * (1.0 - tip)
    rings = []
    for (c, r, t) in ((at - axis * 0.06, base_r, 0.0), (neck, radius, 1.0 - tip)):
        ring = []
        for k in range(sides):
            a = twist + 2 * math.pi * k / sides
            ring.append((bm.verts.new(c + (side * math.cos(a) + other * math.sin(a)) * r), t))
        rings.append(ring)
    point = (bm.verts.new(top), 1.0)
    faces = []
    for k in range(sides):
        k2 = (k + 1) % sides
        a0, a1 = rings[0][k], rings[0][k2]
        b0, b1 = rings[1][k], rings[1][k2]
        faces.append(([a0, a1, b1, b0]))
        faces.append(([b0, b1, point]))
    faces.append(list(reversed(rings[0])))
    for f in faces:
        face = bm.faces.new([v for v, _ in f])
        for loop, (_, t) in zip(face.loops, f):
            loop[col_layer] = shard_col(t)


def mesh_object(name, build):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    col = bm.loops.layers.color.new("Col")
    build(bm, col)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def cluster(name, seed, count, height):
    rng = random.Random(seed)

    def build(bm, col):
        # the big one in the middle, the others leaning out round it
        add_shard(bm, col, Vector((0, 0, 0)), Vector((rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), 1)),
                  height * 0.16, height, twist=rng.uniform(0, 1))
        for i in range(count - 1):
            a = 2 * math.pi * (i + rng.uniform(-0.3, 0.3)) / (count - 1)
            out = Vector((math.cos(a), math.sin(a), 0))
            lean = rng.uniform(0.35, 0.9)
            ax = (out * lean + Vector((0, 0, 1))).normalized()
            at = out * rng.uniform(0.05, height * 0.18)
            length = height * rng.uniform(0.35, 0.75)
            add_shard(bm, col, at, ax, length * rng.uniform(0.14, 0.2), length, twist=rng.uniform(0, 1))
    return mesh_object(name, build)


def loose_shard(name, seed, length):
    rng = random.Random(seed)

    def build(bm, col):
        # a broken-off piece: a point at each end, centred on its origin
        ax = Vector((0, 0, 1))
        add_shard(bm, col, Vector((0, 0, -length * 0.5)), ax, length * rng.uniform(0.16, 0.24), length,
                  twist=rng.uniform(0, 1), tip=0.35)
    return mesh_object(name, build)


def crystal_material():
    m = bpy.data.materials.new("crystal")
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    vc = m.node_tree.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    m.node_tree.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.1
    bsdf.inputs["Alpha"].default_value = 0.75
    m.blend_method = "BLEND"
    return m


# --- the score card ------------------------------------------------------------------------------

CELLS = (4, 3)                       # columns, rows in the numbers texture
CARD_W, CARD_H = 0.62, 0.62          # the panel (m): about a penguin's head and chest (they are 1.2-1.7 m in the model), read from the ice
BOLD = None


def numbers_texture():
    """Draws the numbers 1-10, 0 and a blank into a 4x3 grid: a dark numeral on white inside a red
    rim, one card face a cell. Rendered once with Blender's text (Workbench, flat colours)."""
    scene = bpy.context.scene
    cw, ch = 256, 256
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "FLAT"
    scene.display.shading.color_type = "MATERIAL"
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = cw * CELLS[0]
    scene.render.resolution_y = ch * CELLS[1]
    scene.render.film_transparent = False
    scene.world = bpy.data.worlds.new("w")
    scene.world.color = (0.75, 0.12, 0.14)
    labels = [str(n) for n in range(1, 11)] + ["0", ""]
    bold_path = "C:/Windows/Fonts/ariblk.ttf"     # Arial Black, only drawn into the texture once
    global BOLD
    BOLD = bpy.data.fonts.load(bold_path) if os.path.exists(bold_path) else None
    white = bpy.data.materials.new("white")
    white.diffuse_color = (0.97, 0.96, 0.93, 1)
    ink = bpy.data.materials.new("ink")
    ink.diffuse_color = (0.08, 0.08, 0.12, 1)
    made = []
    for i, label in enumerate(labels):
        cx, cy = i % CELLS[0], i // CELLS[0]
        ox = (cx + 0.5) * cw / 100.0
        oy = -(cy + 0.5) * ch / 100.0
        bpy.ops.mesh.primitive_plane_add(size=1, location=(ox, oy, 0))
        face = bpy.context.object
        face.scale = (cw / 100.0 * 0.86, ch / 100.0 * 0.84, 1)
        face.data.materials.append(white)
        made.append(face)
        if label:
            bpy.ops.object.text_add(location=(ox, oy, 0.01))
            t = bpy.context.object
            t.data.body = label
            t.data.align_x = "CENTER"
            t.data.align_y = "CENTER"
            t.data.size = ch / 100.0 * (0.8 if len(label) == 1 else 0.62)
            if BOLD is not None:
                t.data.font = BOLD          # big bold numerals
            t.data.extrude = 0
            t.data.materials.append(ink)
            made.append(t)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = cw * CELLS[0] / 100.0
    cam.location = (cw * CELLS[0] / 200.0, -ch * CELLS[1] / 200.0, 5)
    scene.camera = cam
    os.makedirs(os.path.dirname(NUMBERS_PNG), exist_ok=True)
    scene.render.filepath = NUMBERS_PNG
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    bpy.ops.render.render(write_still=True)
    for ob in made + [cam]:
        bpy.data.objects.remove(ob, do_unlink=True)
    print("NUMBERS", NUMBERS_PNG)


def card():
    """A plain square panel held overhead in both flippers (its face mapped to cell 0, "1"), no
    handle; origin at the middle of its lower edge."""
    me = bpy.data.meshes.new("score_card")
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    col = bm.loops.layers.color.new("Col")
    t = 0.016
    z0 = 0.0
    # board: a thin box, its -Y face carries the number; the rest is plain red rim
    def box(x0, x1, y0, y1, za, zb, colour, face_uv):
        vs = {}
        for xi, x in enumerate((x0, x1)):
            for yi, y in enumerate((y0, y1)):
                for zi, z in enumerate((za, zb)):
                    vs[(xi, yi, zi)] = bm.verts.new((x, y, z))
        quads = [((0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)),     # -Y (front)
                 ((1, 1, 0), (0, 1, 0), (0, 1, 1), (1, 1, 1)),     # +Y
                 ((0, 1, 0), (0, 0, 0), (0, 0, 1), (0, 1, 1)),     # -X
                 ((1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)),     # +X
                 ((0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)),     # top
                 ((0, 1, 0), (1, 1, 0), (1, 0, 0), (0, 0, 0))]     # bottom
        for qi, q in enumerate(quads):
            f = bm.faces.new([vs[k] for k in q])
            for loop, k in zip(f.loops, q):
                if qi == 0 and face_uv:
                    u = k[0] / CELLS[0]
                    v = 1.0 - (1 - k[2]) / CELLS[1]
                    loop[uv].uv = (u, v)
                else:
                    loop[uv].uv = (1.0 / CELLS[0] * 0.02, 1.0 - 1.0 / CELLS[1] * 0.02)   # the rim's red corner
                loop[col] = colour
    box(-CARD_W / 2, CARD_W / 2, -t, t, z0, z0 + CARD_H, (1, 1, 1, 1), True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("score_card", me)
    bpy.context.scene.collection.objects.link(ob)
    m = bpy.data.materials.new("card")
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(NUMBERS_PNG)
    vc = m.node_tree.nodes.new("ShaderNodeVertexColor")
    mul = m.node_tree.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs[0].default_value = 1.0
    m.node_tree.links.new(tex.outputs["Color"], mul.inputs[6])
    m.node_tree.links.new(vc.outputs["Color"], mul.inputs[7])
    m.node_tree.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.7
    me.materials.append(m)
    return ob


def export(objs, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB",
                              export_apply=True, export_yup=True)
    print("BUILT", path)


# --- the course: launch stars, slalom gates, rings ------------------------------------------------

GLB_COURSE = os.path.join(ROOT, "models", "props", "course.glb")
GOLD = (1.0, 0.78, 0.22, 1.0)
GOLD_PALE = (1.0, 0.95, 0.62, 1.0)


def vcol_mesh(name, build):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    col = bm.loops.layers.color.new("Col")
    uv = bm.loops.layers.uv.new("UVMap")
    build(bm, col, uv)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def star_pad():
    """The launch star: a flat five-pointed star 1.6 m across, 0.14 m thick, bevelled up to a
    raised middle, gold, paler toward the middle. Origin at its foot, +Z up."""
    def build(bm, col, uv):
        R, r_in, top, rim = 0.8, 0.36, 0.14, 0.06
        outer = []
        inner = []
        for k in range(10):
            a = math.pi / 2 + k * math.pi / 5
            rad = R if k % 2 == 0 else r_in
            outer.append(bm.verts.new((rad * math.cos(a), rad * math.sin(a), 0.0)))
            inner.append(bm.verts.new((rad * 0.55 * math.cos(a), rad * 0.55 * math.sin(a), rim)))
        mid = bm.verts.new((0, 0, top))
        for k in range(10):
            k2 = (k + 1) % 10
            for f, c in (([outer[k], outer[k2], inner[k2], inner[k]], GOLD), ([inner[k], inner[k2], mid], GOLD_PALE)):
                face = bm.faces.new(f)
                for loop in face.loops:
                    loop[col] = c if loop.vert is not mid else (1, 1, 0.9, 1)
        bot = bm.faces.new(list(reversed(outer)))
        for loop in bot.loops:
            loop[col] = GOLD
    ob = vcol_mesh("star_pad", build)
    for p in ob.data.polygons:
        p.use_smooth = False
    return ob


def gate_pole():
    """A slalom pole: 1.4 m, thin, striped red and white, a ball on top. Origin at its foot."""
    def build(bm, col, uv):
        sides, rad, h = 8, 0.035, 1.4
        rings = []
        bands = 7
        for i in range(bands + 1):
            z = h * i / bands
            rings.append([bm.verts.new((rad * math.cos(2 * math.pi * k / sides), rad * math.sin(2 * math.pi * k / sides), z)) for k in range(sides)])
        for i in range(bands):
            c = (0.86, 0.16, 0.18, 1) if i % 2 == 0 else (0.96, 0.96, 0.96, 1)
            for k in range(sides):
                k2 = (k + 1) % sides
                f = bm.faces.new([rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]])
                for loop in f.loops:
                    loop[col] = c
        res = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.07,
                                        matrix=__import__("mathutils").Matrix.Translation((0, 0, h + 0.03)))
        faces = {f for v in res["verts"] for f in v.link_faces}
        for f in faces:
            for loop in f.loops:
                loop[col] = GOLD
    return vcol_mesh("gate_pole", build)


def gate_flag():
    """The pennant on a pole: a little triangle 0.42 m long from the pole, 0.28 high, a strip of
    quads so the game can ripple it (UV.x 0 at the pole .. 1 at the tip). Two-sided in the game.
    Origin where it meets the pole (the game puts it near the pole's top)."""
    def build(bm, col, uv):
        n = 6
        L, H = 0.42, 0.28
        top = []
        bot = []
        for i in range(n + 1):
            x = L * i / n
            half = H * 0.5 * (1.0 - i / n)
            top.append(bm.verts.new((x, 0, half)))
            bot.append(bm.verts.new((x, 0, -half if i < n else -half + 0.0001)))
        for i in range(n):
            f = bm.faces.new([bot[i], bot[i + 1], top[i + 1], top[i]])
            for loop in f.loops:
                x = loop.vert.co.x / L
                loop[uv].uv = (x, 0.5 + loop.vert.co.z / H)
                loop[col] = (1, 1, 1, 1)
    return vcol_mesh("gate_flag", build)


def hoop():
    """A floating ring to jump through: 0.85 m to the middle of its tube, the tube 0.07 thick,
    gold with pale bands. Its hole faces along Y (Godot -Z), origin at its middle."""
    def build(bm, col, uv):
        R, r = 0.85, 0.07
        seg, sides = 40, 8
        rings = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            c = Vector((math.cos(a), 0, math.sin(a)))
            ring = []
            for k in range(sides):
                b = 2 * math.pi * k / sides
                p = c * (R + r * math.cos(b)) + Vector((0, r * math.sin(b), 0))
                ring.append(bm.verts.new(p))
            rings.append(ring)
        for i in range(seg):
            i2 = (i + 1) % seg
            c = GOLD if (i // 4) % 2 == 0 else GOLD_PALE
            for k in range(sides):
                k2 = (k + 1) % sides
                f = bm.faces.new([rings[i][k], rings[i][k2], rings[i2][k2], rings[i2][k]])
                for loop in f.loops:
                    loop[col] = c
    ob = vcol_mesh("hoop", build)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def course():
    m = bpy.data.materials.new("course")
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    vc = m.node_tree.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    m.node_tree.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    objs = [star_pad(), gate_pole(), gate_flag(), hoop()]
    for o in objs:
        o.data.materials.append(m)
    return objs


# --- the big sled ---------------------------------------------------------------------------------

GLB_SLED = os.path.join(ROOT, "models", "props", "sled.glb")
SLED_LEN = 2.3                       # back to the front of the curl's foot (m)
SLED_W = 0.66
WOOD = ((0.74, 0.50, 0.28, 1), (0.62, 0.39, 0.21, 1))
RED = (0.80, 0.16, 0.14, 1)
ROPE = (0.93, 0.86, 0.70, 1)


def sled_profile():
    """The deck's middle line, side view (y forward, z up): flat 0.12 m over the ground from the
    back, then the toboggan's curl at the front rising 0.55 m and hooking back."""
    pts = []
    flat_end = SLED_LEN * 0.5 - 0.25
    for i in range(9):
        pts.append((-SLED_LEN * 0.5 + (flat_end + SLED_LEN * 0.5) * i / 8, 0.12))
    R = 0.26
    cy, cz = flat_end, 0.12 + R
    for i in range(1, 13):
        a = -math.pi / 2 + i * (math.pi * 1.15) / 12     # round past the top, hooking back
        pts.append((cy + R * math.cos(a), cz + R * math.sin(a)))
    return pts


def sled():
    """A long wooden toboggan for three penguins sat one behind another (the game's seats at y
    0.55, -0.1, -0.75): a deck of seven slats (two woods), 4 cm thick, with the curl at the front,
    red cross bars under it, and a rope rail along each side on red posts. Faces +Y (Godot -Z),
    origin on the ground under the deck's middle."""
    def build(bm, col, uv):
        prof = sled_profile()
        n_w = 7
        t = 0.04
        rows = []          # per profile point: top verts across, bottom verts across
        for i, (y, z) in enumerate(prof):
            a = prof[max(i - 1, 0)]
            b = prof[min(i + 1, len(prof) - 1)]
            ty, tz = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(ty, tz)
            ny, nz = -tz / ln, ty / ln               # the deck's up, side view
            top = []
            bot = []
            for k in range(n_w + 1):
                x = -SLED_W * 0.5 + SLED_W * k / n_w
                top.append(bm.verts.new((x, y + ny * t * 0.5, z + nz * t * 0.5)))
                bot.append(bm.verts.new((x, y - ny * t * 0.5, z - nz * t * 0.5)))
            rows.append((top, bot))

        def paint(f, c):
            for loop in f.loops:
                loop[col] = c
        for i in range(len(rows) - 1):
            (t0, b0), (t1, b1) = rows[i], rows[i + 1]
            for k in range(n_w):
                c = WOOD[k % 2]
                paint(bm.faces.new([t0[k], t0[k + 1], t1[k + 1], t1[k]]), c)
                paint(bm.faces.new([b0[k], b1[k], b1[k + 1], b0[k + 1]]), c)
            paint(bm.faces.new([t0[0], t1[0], b1[0], b0[0]]), WOOD[1])
            paint(bm.faces.new([t0[n_w], b0[n_w], b1[n_w], t1[n_w]]), WOOD[1])
        for (top, bot), rev in ((rows[0], False), (rows[-1], True)):
            for k in range(n_w):
                q = [top[k], bot[k], bot[k + 1], top[k + 1]]
                paint(bm.faces.new(q[::-1] if rev else q), WOOD[1])

        def box(c0, c1, c):
            (x0, y0, z0), (x1, y1, z1) = c0, c1
            v = [bm.verts.new(p) for p in ((x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                                           (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1))]
            for q in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
                paint(bm.faces.new([v[j] for j in q]), c)
        # cross bars under the deck
        for y in (-0.95, -0.35, 0.25, 0.75):
            box((-SLED_W * 0.5 - 0.02, y - 0.04, 0.03), (SLED_W * 0.5 + 0.02, y + 0.04, 0.10 - 0.002), RED)
        # posts and the rope rail on each side
        for s in (-1, 1):
            x = s * (SLED_W * 0.5 - 0.03)
            ys = (-1.05, -0.45, 0.15, 0.7)
            for y in ys:
                box((x - 0.018, y - 0.018, 0.14), (x + 0.018, y + 0.018, 0.27), RED)
            sides = 6
            r = 0.016
            ring = []
            for y in (ys[0], ys[-1] + 0.1):
                ring.append([bm.verts.new((x + r * math.cos(2 * math.pi * k / sides), y, 0.27 + r * math.sin(2 * math.pi * k / sides))) for k in range(sides)])
            for k in range(sides):
                k2 = (k + 1) % sides
                paint(bm.faces.new([ring[0][k], ring[0][k2], ring[1][k2], ring[1][k]]), ROPE)
            paint(bm.faces.new(ring[0][::-1]), ROPE)
            paint(bm.faces.new(ring[1]), ROPE)
    ob = vcol_mesh("sled", build)
    for p in ob.data.polygons:
        p.use_smooth = False
    m = bpy.data.materials.new("sled")
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    vc = m.node_tree.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    m.node_tree.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.8
    ob.data.materials.append(m)
    return ob


def main():
    clear()
    sl = sled()
    export([sl], GLB_SLED)
    sl.location.x = -4.0
    numbers_texture()
    mat = crystal_material()
    crystals = [cluster("crystal_a", 3, 7, 1.0), cluster("crystal_b", 11, 5, 0.7), cluster("crystal_c", 29, 9, 1.15)]
    shards = [loose_shard("shard_%d" % i, 40 + i, l) for i, l in enumerate((0.22, 0.15, 0.09))]
    for o in crystals + shards:
        o.data.materials.append(mat)
    export(crystals + shards, GLB_CRYSTALS)
    c = card()
    export([c], GLB_CARD)
    parts = course()
    export(parts, GLB_COURSE)
    for i, o in enumerate(parts):
        o.location.y = 2.0 + i * 1.8
    # side by side in the .blend (the game uses each by itself, at its own origin)
    for i, o in enumerate(crystals + shards):
        o.location.x = i * 1.6
    c.location.x = -1.5
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)


main()
