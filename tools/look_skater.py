"""A sheet of the skater's key poses from four sides (front, right side, back, above), to look
at before shipping clips.

    blender -b blend/penguin_skater.blend --python tools/look_skater.py -- out.png [clip:frame ...]
"""
import bpy, sys, os, math
import numpy as np
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else os.path.join(os.path.dirname(bpy.data.filepath), "..", "skater_look.png")
POSES = [a.split(":") for a in args[1:]] or [
    ("idle", 0), ("snow_idle", 16), ("waddle", 5), ("waddle_run", 3), ("glide", 0), ("carve_l", 4),
    ("stop", 12), ("axel_air", 9), ("axel3_air", 12), ("axel3_land", 6), ("spin", 2), ("hop_air", 2)]
# one hat at a time: the plain beanie is hidden so the bobble one shows with the earmuffs and scarf
for name in ("beanie",):
    if name in bpy.data.objects:
        bpy.data.objects[name].hide_render = True
SIZE = 260
scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "MATERIAL"
scene.display.shading.show_shadows = False
scene.display.shading.show_cavity = True
scene.render.resolution_x = SIZE
scene.render.resolution_y = SIZE
scene.render.film_transparent = False
scene.world = scene.world or bpy.data.worlds.new("w")
for m in bpy.data.materials:        # workbench shows the material's viewport colour
    if m.name == "penguin":
        m.diffuse_color = (0.12, 0.13, 0.16, 1)
    elif m.name == "clothes":
        m.diffuse_color = (0.75, 0.2, 0.2, 1)
# a ground plate at the ice (the bare soles)
bpy.ops.mesh.primitive_plane_add(size=3, location=(0, 0, -0.70))
plate = bpy.context.object
pm = bpy.data.materials.new("ice_plate")
pm.diffuse_color = (0.55, 0.75, 0.85, 1)
plate.data.materials.append(pm)

cam_data = bpy.data.cameras.new("cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = 2.1
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
rig = bpy.data.objects["penguin_rig"]
VIEWS = [("front", Vector((0, 4, -0.05))), ("side", Vector((4, 0, -0.05))), ("back", Vector((0, -4, -0.05))),
         ("top", Vector((0.01, 0.0, 4)))]
tiles = []
tmp = os.path.join(os.path.dirname(os.path.abspath(OUT)), "_tile.png")
for clip, frame in POSES:
    rig.animation_data.action = bpy.data.actions[clip]
    scene.frame_set(int(frame))
    row = []
    for _, at in VIEWS:
        target = Vector((0, 0, -0.1))
        cam.location = target + at
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y" if at.z < 3 else "Y").to_euler()
        scene.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(tmp, check_existing=False)
        px = np.array(img.pixels[:]).reshape(SIZE, SIZE, 4)
        bpy.data.images.remove(img)
        row.append(px)
    tiles.append(np.concatenate(row, axis=1))
sheet = np.concatenate(tiles[::-1], axis=0)     # (images are bottom-up)
h, w = sheet.shape[:2]
out = bpy.data.images.new("sheet", w, h)
out.pixels = sheet.ravel()
out.filepath_raw = OUT
out.file_format = "PNG"
out.save()
print("SHEET", OUT, [c for c, _ in POSES])
