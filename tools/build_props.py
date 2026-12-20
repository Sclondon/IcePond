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


def main():
    clear()
    numbers_texture()
    mat = crystal_material()
    crystals = [cluster("crystal_a", 3, 7, 1.0), cluster("crystal_b", 11, 5, 0.7), cluster("crystal_c", 29, 9, 1.15)]
    shards = [loose_shard("shard_%d" % i, 40 + i, l) for i, l in enumerate((0.22, 0.15, 0.09))]
    for o in crystals + shards:
        o.data.materials.append(mat)
    export(crystals + shards, GLB_CRYSTALS)
    c = card()
    export([c], GLB_CARD)
    # side by side in the .blend (the game uses each by itself, at its own origin)
    for i, o in enumerate(crystals + shards):
        o.location.x = i * 1.6
    c.location.x = -1.5
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)


main()
