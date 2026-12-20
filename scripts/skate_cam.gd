class_name SkateCam
extends Camera3D
## Follows the skater round the planet: behind the way it's going, its up the planet's up
## under the skater (eased, so going over the curve rolls the view smoothly, as in a Mario
## Galaxy planet), looking a little ahead and down so the curve of the world shows.

## How far behind the skater it sits and how high above it (metres). With aim_up these set how
## steeply it looks down: about 30 degrees now (was 25 at 6.0 / 3.3 / 0.5, pulled back and
## tipped down on the user's ask, 2026-12-19).
@export var distance := 6.8
@export var lift := 4.3
## Where it looks: this far above the skater and this far ahead of it (metres).
@export var aim_up := 0.3
@export var aim_ahead := 0.0
## How quickly it swings round behind, and how quickly its up follows (per second).
@export var follow := 1.8
@export var up_follow := 3.0

var skater: Skater
var _up := Vector3.UP
var _behind := Vector3.BACK


func snap() -> void:
	_up = skater.up
	_behind = -skater.travel()
	_place()


func _physics_process(delta: float) -> void:
	if skater == null:
		return
	_up = _up.slerp(skater.up, 1.0 - exp(-up_follow * delta)).normalized()
	var heading := skater.travel()
	if skater.speed() > 1.5:
		heading = skater.vel.normalized()
	var want := -heading
	if skater.mode in [Skater.Mode.SPIN, Skater.Mode.SPIN_IN, Skater.Mode.SPIN_OUT, Skater.Mode.SPIN_ATTACK]:
		want = _behind      # hold still while it spins
	want = (want - _up * want.dot(_up)).normalized()
	var b := (_behind - _up * _behind.dot(_up))
	if b.length() < 0.01:
		b = want
	_behind = b.normalized().slerp(want, 1.0 - exp(-follow * delta)).normalized()
	_place()


func _place() -> void:
	var portrait := get_viewport().get_visible_rect().size.aspect() < 1.0
	var far := distance * (1.1 if portrait else 1.0)
	var target := skater.global_position + _up * aim_up - _behind * aim_ahead
	global_position = skater.global_position + _behind * far + _up * lift
	look_at(target, _up)
	# the spin attack's little jolt as the flippers whip round
	if skater.mode == Skater.Mode.SPIN_ATTACK:
		var t: float = skater._mode_time - 0.12
		if t > 0.0 and t < 0.22:
			var k := (1.0 - t / 0.22) * 0.07
			global_position += _up * sin(t * 70.0) * k + global_basis.x * cos(t * 55.0) * k * 0.6
	keep_aspect = Camera3D.KEEP_WIDTH if portrait else Camera3D.KEEP_HEIGHT
	fov = 68.0 if portrait else 55.0
