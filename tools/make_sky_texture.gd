extends SceneTree
## Paints the still parts of the sky ONCE (CLAUDE.md, "Decision: the sky"), on the GPU with
## tools/sky_paint.gdshader, into two whole-sky panoramas (azimuth across, elevation down):
## - textures/sky/sky_color.png, 2048x1024: the violet night, clouds of colour, the great comets;
## - textures/sky/sky_stars.png, 4096x2048 grey: the constellations (lines faint, stars bright),
##   finer so their thin lines and small stars stay sharp;
## - textures/sky/sky_color_half.png, 1024x512: the colour for phones (Worlds.low_mem).
## Rerun after changing the figures, the comets or the sun (SpaceSky's FIGURES, PLACES, COMETS, SUN_DIR).
##   "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 320x240 -s res://tools/make_sky_texture.gd

const PAINT := preload("res://tools/sky_paint.gdshader")
const JOBS := [
	["res://textures/sky/sky_color.png", 2048, 0],
	["res://textures/sky/sky_stars.png", 4096, 1],
	["res://textures/sky/sky_color_half.png", 1024, 0],
]

var vps := []
var f := 0


func _initialize() -> void:
	for job in JOBS:
		var vp := SubViewport.new()
		vp.size = Vector2i(job[1], job[1] / 2)
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var rect := ColorRect.new()
		rect.size = Vector2(vp.size)
		var m := ShaderMaterial.new()
		m.shader = PAINT
		m.set_shader_parameter(&"mode", job[2])
		m.set_shader_parameter(&"sun_dir", SpaceSky.SUN_DIR.normalized())
		m.set_shader_parameter(&"comet", SpaceSky.comet_heads())
		SpaceSky.send_constellations(m)
		rect.material = m
		vp.add_child(rect)
		vps.append(vp)


func _process(_d: float) -> bool:
	f += 1
	if f == 8:
		for i in JOBS.size():
			var img: Image = (vps[i] as SubViewport).get_texture().get_image()
			img.convert(Image.FORMAT_L8 if JOBS[i][2] == 1 else Image.FORMAT_RGB8)
			img.save_png(ProjectSettings.globalize_path(JOBS[i][0]))
			print("SKY_PAINT ", JOBS[i][0], " ", img.get_size())
		quit()
	return false
