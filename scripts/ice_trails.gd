class_name IceTrails
extends SubViewport
## The marks every penguin's feet leave in the ice (see CLAUDE.md, "Decision: trails in the ice").
##
## A 2D render target over the whole planet (Planet.ice_uv, an octahedral map, ~3.8 cm a pixel)
## that is never cleared. Each frame it draws only the new pieces of line under the feet. Two
## channels: R is where the ice has been cut (written whole, never fades: the shader sharpens it
## into a crisp edge), G how fresh and deep the cut is (a stop digs in more); every FADE_EVERY
## seconds a faint subtract takes a step off G only, so a line stays crisp while it fades out over
## about half a minute. Lines are drawn over what is there (mix, not add), so where the pieces of a
## line join or overlap nothing doubles up: one unbroken line, not a string of beads (the user:
## "The skating marks look like a bunch of little circles rather than a line").
## Cost: one canvas pass a frame with a few short lines, nothing on the CPU per pixel.

const SIZE := 2048
## Seconds between fade steps; each takes 1/255 off, so a full-strength line lasts ~FADE_EVERY*255 s.
const FADE_EVERY := 0.25
## How wide a cut is on the ice (metres): a light glide, and how much wider at full strength.
const WIDTH_M := 0.025
const WIDTH_DIG_M := 0.035
## Never thinner than this (pixels of the map), so a line can't break up into dots.
const MIN_PX := 1.3

var _pen: Node2D
var _fade: ColorRect
var _segments: Array = []          # [from, to, strength, width px]
var _drew := false
var _last := {}                    # foot id -> last point in the map, or absent
var _fade_clock := 0.0
## Which planetoid it maps (its centre and ice radius) and how many pixels across its map is.
var centre := Vector3.ZERO
var radius := Planet.R_ICE
var size_px := SIZE


func _ready() -> void:
	size = Vector2i(size_px, size_px)
	transparent_bg = true
	disable_3d = true
	render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_pen = Node2D.new()
	var over := CanvasItemMaterial.new()
	over.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
	_pen.material = over
	_pen.draw.connect(_draw_pen)
	add_child(_pen)
	_fade = ColorRect.new()
	_fade.size = Vector2(size_px, size_px)
	_fade.color = Color(0.0, 1.0 / 255.0, 0.0, 1.0)
	var sub := CanvasItemMaterial.new()
	sub.blend_mode = CanvasItemMaterial.BLEND_MODE_SUB
	_fade.material = sub
	_fade.visible = false
	add_child(_fade)


## A foot at a world point on the ice (strength 0 lifts it: the line breaks there).
func mark(foot: int, at: Vector3, strength: float, width_m := -1.0) -> void:
	if strength <= 0.0:
		_last.erase(foot)
		return
	var p := Planet.ice_uv(at - centre) * size_px
	var last = _last.get(foot)
	if last == null:
		_last[foot] = p
		return
	var from: Vector2 = last
	var d := from.distance_to(p)
	if d < 1.0:
		return                       # wait till it has moved a pixel: fewer, longer pieces
	_last[foot] = p
	if d > 30.0 * size_px / SIZE:
		return                       # across a fold of the map, or a jump: start afresh
	var metres := width_m if width_m > 0.0 else WIDTH_M + WIDTH_DIG_M * strength
	var w := maxf(MIN_PX, metres * Planet.px_per_m(at - centre, size_px) * Planet.R_ICE / radius)
	_segments.append([from, p, strength, w])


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
		var k: float = clampf(0.35 + 0.65 * s[2], 0.0, 1.0)
		_pen.draw_line(s[0], s[1], Color(1.0, k, 0.0, 1.0), s[3], true)
	_segments.clear()
