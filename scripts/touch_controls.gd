class_name TouchControls
extends Control
## Every control on screen: a thumb stick (left half, wherever the thumb lands) and four round
## buttons on the right, each drawn as a symbol: jump (a leap with a loop for the turn), spin
## (a spiral), turn round (two arrows chasing round) and stop (a blade throwing up spray). They
## press the same input actions as the keys and the gamepad. The mouse works them too.

## The stick, -1..1 (y down is back), for whoever reads it.
static var stick := Vector2.ZERO

const BUTTONS := [
	{"action": "jump", "icon": "jump", "big": true},
	{"action": "spin", "icon": "spin", "big": false},
	{"action": "turn", "icon": "turn", "big": false},
	{"action": "stop", "icon": "stop", "big": false},
]
const ICE := Color(0.86, 0.95, 1.0)
const DEEP := Color(0.06, 0.10, 0.22, 0.55)
const LIT := Color(0.45, 0.72, 0.95, 0.75)

var _stick_touch := -1
var _stick_home := Vector2.ZERO
var _stick_at := Vector2.ZERO
var _held := {}            # touch index -> action


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _unit() -> float:
	var s := get_viewport_rect().size
	return clampf(minf(s.x, s.y) / 720.0, 0.55, 1.6)


func _stick_radius() -> float:
	return 96.0 * _unit()


func _button_spots() -> Array:
	var s := get_viewport_rect().size
	var u := _unit()
	var m := 36.0 * u
	var big := 84.0 * u
	var small := 58.0 * u
	var jump := Vector2(s.x - m - big, s.y - m - big - 30.0 * u)
	return [
		[jump, big],
		[jump + Vector2(-big - small - 22.0 * u, 34.0 * u), small],
		[jump + Vector2(-big * 0.35, -big - small - 26.0 * u), small],
		[jump + Vector2(-big - small - 4.0 * u, -big - 14.0 * u), small],
	]


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			var hit := _button_at(t.position)
			if hit >= 0:
				_held[t.index] = BUTTONS[hit]["action"]
				Input.action_press(BUTTONS[hit]["action"])
			elif t.position.x < get_viewport_rect().size.x * 0.55 and _stick_touch < 0:
				_stick_touch = t.index
				_stick_home = t.position
				_stick_at = t.position
		else:
			if _held.has(t.index):
				Input.action_release(_held[t.index])
				_held.erase(t.index)
			if t.index == _stick_touch:
				_stick_touch = -1
				stick = Vector2.ZERO
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_touch:
			_stick_at = d.position
			var off := _stick_at - _stick_home
			var r := _stick_radius()
			if off.length() > r * 1.4:      # the base follows a thumb that runs past it
				_stick_home = _stick_at - off.normalized() * r * 1.4
				off = _stick_at - _stick_home
			stick = (off / r).limit_length(1.0)


func _button_at(p: Vector2) -> int:
	var spots := _button_spots()
	for i in spots.size():
		if p.distance_to(spots[i][0]) < spots[i][1] * 1.08:
			return i
	return -1


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var u := _unit()
	var r := _stick_radius()
	var home := _stick_home if _stick_touch >= 0 else Vector2(36.0 * u + r, get_viewport_rect().size.y - 66.0 * u - r)
	draw_circle(home, r, DEEP)
	draw_arc(home, r, 0, TAU, 64, Color(ICE, 0.8), 3.0 * u, true)
	for i in 4:
		var a := i * PI * 0.5
		var tip := home + Vector2(cos(a), sin(a)) * r * 0.78
		var side := Vector2(cos(a + PI * 0.5), sin(a + PI * 0.5)) * 9.0 * u
		var back := home + Vector2(cos(a), sin(a)) * r * 0.62
		draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), Color(ICE, 0.45))
	var knob := home + stick * r
	draw_circle(knob, r * 0.42, Color(LIT, 0.9) if _stick_touch >= 0 else Color(ICE, 0.35))
	draw_arc(knob, r * 0.42, 0, TAU, 48, Color(ICE, 0.95), 2.5 * u, true)
	var spots := _button_spots()
	for i in spots.size():
		var c: Vector2 = spots[i][0]
		var rad: float = spots[i][1]
		var down := Input.is_action_pressed(BUTTONS[i]["action"])
		draw_circle(c, rad, LIT if down else DEEP)
		draw_arc(c, rad, 0, TAU, 64, Color(ICE, 0.9), 3.0 * u, true)
		draw_arc(c, rad * 0.84, PI * 1.12, PI * 1.62, 16, Color(1, 1, 1, 0.35), 3.0 * u, true)
		_icon(BUTTONS[i]["icon"], c, rad * 0.55, 4.0 * u * (1.2 if BUTTONS[i]["big"] else 1.0))


func _arrow_head(at: Vector2, dir: Vector2, size: float) -> void:
	var d := dir.normalized()
	var n := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([at + d * size, at - d * size * 0.4 + n * size * 0.75,
		at - d * size * 0.4 - n * size * 0.75]), ICE)


func _icon(kind: String, c: Vector2, s: float, w: float) -> void:
	match kind:
		"jump":
			var pts := PackedVector2Array()
			for i in 25:
				var t := i / 24.0
				var x := lerpf(-0.9, 0.75, t)
				var y := 0.75 - 1.9 * (1.0 - pow(2.0 * t - 1.0, 2.0)) * 0.75
				pts.append(c + Vector2(x, y) * s)
			draw_polyline(pts, ICE, w, true)
			draw_arc(c + Vector2(-0.05, -0.62) * s, 0.28 * s, 0, TAU, 24, ICE, w * 0.8, true)
			_arrow_head(pts[24], pts[24] - pts[21], w * 2.2)
		"spin":
			var sp := PackedVector2Array()
			for i in 40:
				var t := i / 39.0 * TAU * 2.2
				var rr := 0.12 + 0.9 * t / (TAU * 2.2)
				sp.append(c + Vector2(cos(t), sin(t)) * rr * s)
			draw_polyline(sp, ICE, w, true)
			_arrow_head(sp[39], sp[39] - sp[37], w * 2.0)
		"turn":
			draw_arc(c, 0.8 * s, PI * 1.1, PI * 1.9, 20, ICE, w, true)
			draw_arc(c, 0.8 * s, PI * 0.1, PI * 0.9, 20, ICE, w, true)
			var a1 := c + Vector2(cos(PI * 1.9), sin(PI * 1.9)) * 0.8 * s
			var a2 := c + Vector2(cos(PI * 0.9), sin(PI * 0.9)) * 0.8 * s
			_arrow_head(a1, Vector2(-sin(PI * 1.9), cos(PI * 1.9)), w * 2.0)
			_arrow_head(a2, Vector2(-sin(PI * 0.9), cos(PI * 0.9)), w * 2.0)
		"stop":
			draw_line(c + Vector2(-0.85, 0.45) * s, c + Vector2(0.55, 0.45) * s, ICE, w, true)
			draw_arc(c + Vector2(0.55, 0.25) * s, 0.2 * s, -PI * 0.5, PI * 0.5, 10, ICE, w, true)
			draw_line(c + Vector2(-0.6, 0.45) * s, c + Vector2(-0.6, 0.15) * s, ICE, w * 0.8, true)
			draw_line(c + Vector2(0.3, 0.45) * s, c + Vector2(0.3, 0.15) * s, ICE, w * 0.8, true)
			draw_line(c + Vector2(-0.85, 0.15) * s, c + Vector2(0.55, 0.15) * s, ICE, w * 0.8, true)
			for k in 3:
				var base := c + Vector2(-0.9 - k * 0.05, 0.3) * s
				var dir := Vector2(-0.6 - k * 0.15, -0.6 + k * 0.35).normalized()
				draw_line(base + dir * 0.25 * s, base + dir * 0.65 * s, ICE, w * 0.8, true)
