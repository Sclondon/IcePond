class_name Combo
extends Control
## The player's combo, skate-game style (see CLAUDE.md, "Decision: combos"), and its readout at the
## top of the screen, drawn like the buttons (deep blue disc, ice-white rim, few words).
##
## Every trick adds its points to the running combo and refills the timer, which drains between
## tricks (not in the air, a launch flight or a belly slide). Different tricks raise the multiplier
## (each new kind +1); a repeat adds less each time. When the timer runs out the combo banks:
## points x multiplier. A fall loses it. The best single combo is kept in user:// and posted to the
## arcade's leaderboard.

signal banked(total: int)

const WINDOW := 2.6                 # seconds between tricks before the combo banks
const POINTS := {
	"axel": 100, "axel2": 300, "axel3": 700, "spin_attack": 80, "crystal": 60, "gate": 50, "ring": 90,
	"slalom": 400, "launch": 250, "back": 25, "clean": 40, "belly": 60, "sled_hop": 70, "sled_spin": 150, "card": 30,
}
const BEST_FILE := "user://best_combo.cfg"
const MAX_SANE := 2000000           # the server refuses more (no real combo gets near)

const ICE := Color(0.86, 0.95, 1.0)
const DEEP := Color(0.06, 0.10, 0.22, 0.55)
const LIT := Color(0.45, 0.72, 0.95, 0.75)
const GOLD := Color(1.0, 0.84, 0.36)

var skater: Skater
var points := 0                     # this combo's points before the multiplier
var kinds := {}                     # trick -> times in this combo
var timer := 0.0
var best := 0
var _back_t := 0.0                  # time skating backward, scored a second at a time
var _shown := 0.0                   # the number on screen, counting up to the real one
var _pop := 0.0                     # a little swell when a trick lands
var _bank_t := 0.0                  # the banked total floating away
var _bank_total := 0
var _new_best := false
var _font: Font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	var cfg := ConfigFile.new()
	if cfg.load(BEST_FILE) == OK:
		best = int(cfg.get_value("combo", "best", 0))


func multiplier() -> int:
	return maxi(kinds.size(), 1)


func total() -> int:
	return points * multiplier()


func active() -> bool:
	return points > 0


## A trick landed. `clean` (for jumps): a gliding landing, a small bonus.
func add(trick: String, clean := false) -> void:
	if trick == "fall":
		_drop()
		return
	if not POINTS.has(trick):
		return
	var n: int = kinds.get(trick, 0)
	# repeats add less each time: full, half, a third...
	var p: int = int(round(float(POINTS[trick]) / float(n + 1)))
	if clean and trick.begins_with("axel"):
		p += POINTS["clean"]
	kinds[trick] = n + 1
	points += p
	timer = WINDOW
	_pop = 1.0


func _drop() -> void:
	points = 0
	kinds.clear()
	timer = 0.0
	_back_t = 0.0


func _bank() -> void:
	var t := mini(total(), MAX_SANE)
	_bank_total = t
	_bank_t = 1.4
	_new_best = t > best
	if _new_best:
		best = t
		var cfg := ConfigFile.new()
		cfg.set_value("combo", "best", best)
		cfg.save(BEST_FILE)
	_drop()
	banked.emit(t)


func _physics_process(delta: float) -> void:
	if skater == null:
		return
	var s := skater
	# skating backward keeps a combo going and scores each second of it
	if active() and s.backward and s.mode == Skater.Mode.SKATE and s.vel.length() > 1.5:
		_back_t += delta
		if _back_t >= 1.0:
			_back_t -= 1.0
			add("back")
	var paused := not s.grounded() or s.mode in [Skater.Mode.LAUNCH, Skater.Mode.TAKEOFF] or s.sliding()
	if active() and not paused:
		timer -= delta
		if timer <= 0.0:
			_bank()


func _process(delta: float) -> void:
	_shown = move_toward(_shown, float(total()), maxf(absf(total() - _shown) * delta * 10.0, delta * 50.0))
	_pop = move_toward(_pop, 0.0, delta * 4.0)
	_bank_t = move_toward(_bank_t, 0.0, delta)
	queue_redraw()


func _unit() -> float:
	var s := get_viewport_rect().size
	return clampf(minf(s.x, s.y) / 560.0, 0.75, 1.6)


func _draw() -> void:
	var size := get_viewport_rect().size
	var u := _unit()
	var top := 34.0 * u + 60.0 * u
	var centre := Vector2(size.x * 0.5, top)
	# the best combo, small, top right: a star and its number
	_star(Vector2(size.x - 120.0 * u, 40.0 * u), 13.0 * u, GOLD)
	_text(str(best), Vector2(size.x - 100.0 * u, 40.0 * u), 26.0 * u, ICE, HORIZONTAL_ALIGNMENT_LEFT)
	if active():
		var r := 56.0 * u * (1.0 + 0.08 * _pop)
		draw_circle(centre, r, DEEP)
		draw_arc(centre, r, 0, TAU, 64, Color(ICE, 0.35), 2.0 * u, true)
		# the timer: a bright arc round the rim that drains
		var k := clampf(timer / WINDOW, 0.0, 1.0)
		if k > 0.0:
			draw_arc(centre, r, -PI * 0.5, -PI * 0.5 + TAU * k, 64, Color(ICE, 0.95), 5.0 * u, true)
		_text(str(int(_shown)), centre + Vector2(0, 2.0 * u), 34.0 * u, ICE, HORIZONTAL_ALIGNMENT_CENTER)
		# the multiplier in a small lit disc on its rim
		if multiplier() > 1:
			var m := centre + Vector2(r * 0.78, r * 0.62)
			draw_circle(m, 20.0 * u, LIT)
			draw_arc(m, 20.0 * u, 0, TAU, 32, ICE, 2.0 * u, true)
			_text("x%d" % multiplier(), m + Vector2(0, 1.0 * u), 20.0 * u, ICE, HORIZONTAL_ALIGNMENT_CENTER)
	if _bank_t > 0.0:
		# the banked total rises and fades; gold with a star if it is a new best
		var a := clampf(_bank_t / 0.6, 0.0, 1.0)
		var p := centre + Vector2(0, -(1.4 - _bank_t) * 40.0 * u)
		var col := GOLD if _new_best else ICE
		if _new_best:
			_star(p + Vector2(-58.0 * u, -2.0 * u), 15.0 * u, Color(GOLD, a))
		_text(str(_bank_total), p, 40.0 * u, Color(col, a), HORIZONTAL_ALIGNMENT_CENTER)


func _text(t: String, at: Vector2, px: float, col: Color, align: HorizontalAlignment) -> void:
	var fs := int(px)
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := at.x - (w * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 0.0)
	var y := at.y + px * 0.36
	draw_string_outline(_font, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(int(px * 0.16), 2), Color(DEEP, 0.9 * col.a))
	draw_string(_font, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + i * TAU / 10.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, col)
