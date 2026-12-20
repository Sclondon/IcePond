class_name IceTrails
extends SubViewport
## The marks every penguin's feet leave in the ice (see CLAUDE.md, "Decision: trails in the ice").
##
## A small 2D render target in the pond's own map (Planet.ice_uv) that is never cleared: each
## frame it draws only the new bits of line under the feet, added on top of what is there, and
## every FADE_EVERY seconds a faint subtract pass takes a step off everything, so a line stays
## crisp for a while and then fades out over about half a minute. The ice shader reads it as
## its `scratches` texture. Cost: one small canvas pass a frame, nothing on the CPU per pixel.

const SIZE := 1024
## Seconds between fade steps; each takes 1/255 off, so a full-strength line lasts ~FADE_EVERY*255 s.
const FADE_EVERY := 0.25
## Line width in pixels of the map (one is ~4 cm on the ice).
const WIDTH := 1.7

var _pen: Node2D
var _fade: ColorRect
var _segments: Array = []          # [from, to, strength]
var _drew := false
var _last := {}                    # foot id -> last point in the map, or absent
var _fade_clock := 0.0


func _init() -> void:
	size = Vector2i(SIZE, SIZE)
	transparent_bg = true
	disable_3d = true
	render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_pen = Node2D.new()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_pen.material = add
	_pen.draw.connect(_draw_pen)
	add_child(_pen)
	_fade = ColorRect.new()
	_fade.size = Vector2(SIZE, SIZE)
	_fade.color = Color(1.0 / 255.0, 1.0 / 255.0, 1.0 / 255.0, 1.0)
	var sub := CanvasItemMaterial.new()
	sub.blend_mode = CanvasItemMaterial.BLEND_MODE_SUB
	_fade.material = sub
	_fade.visible = false
	add_child(_fade)


## A foot at a world point on the ice (strength 0 lifts it: the line breaks there).
func mark(foot: int, at: Vector3, strength: float) -> void:
	var p := Planet.ice_uv(at) * SIZE
	var last = _last.get(foot)
	if strength <= 0.0:
		_last.erase(foot)
		return
	if last == null:
		_last[foot] = p
		return
	var from: Vector2 = last
	var d := from.distance_to(p)
	if d < 0.6:
		return                       # wait till it has moved a little: no build-up standing still
	_last[foot] = p
	if d > 30.0:
		return
	_segments.append([from, p, strength])


func _process(delta: float) -> void:
	_fade_clock += delta
	_fade.visible = _fade_clock >= FADE_EVERY
	if _fade.visible:
		_fade_clock = 0.0
	if not _segments.is_empty() or _drew:
		_pen.queue_redraw()


func _draw_pen() -> void:
	_drew = not _segments.is_empty()
	for s in _segments:
		var k: float = 0.8 * s[2]
		_pen.draw_line(s[0], s[1], Color(k, k, k, k), WIDTH, true)
	_segments.clear()
