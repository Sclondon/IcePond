class_name Controls
## The input actions, made at start (keys and gamepad), and the stick from whichever is in use.
## Keys and buttons are only shortcuts: every action has a button on screen (TouchControls).
##
##   move     WASD / arrows / left stick / the on-screen stick
##   jump     Space / pad A        spin   E / pad X
##   turn     Q / pad Y            stop   Shift / pad B

const ACTIONS := ["jump", "spin", "turn", "stop"]


static func setup() -> void:
	_add("move_left", [KEY_A, KEY_LEFT], [], [[JOY_AXIS_LEFT_X, -1.0]])
	_add("move_right", [KEY_D, KEY_RIGHT], [], [[JOY_AXIS_LEFT_X, 1.0]])
	_add("move_up", [KEY_W, KEY_UP], [], [[JOY_AXIS_LEFT_Y, -1.0]])
	_add("move_down", [KEY_S, KEY_DOWN], [], [[JOY_AXIS_LEFT_Y, 1.0]])
	_add("jump", [KEY_SPACE], [JOY_BUTTON_A], [])
	_add("spin", [KEY_E], [JOY_BUTTON_X], [])
	_add("turn", [KEY_Q], [JOY_BUTTON_Y], [])
	_add("stop", [KEY_SHIFT], [JOY_BUTTON_B], [])


static func _add(action: String, keys: Array, buttons: Array, axes: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.25)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		InputMap.action_add_event(action, e)
	for a in axes:
		var e := InputEventJoypadMotion.new()
		e.axis = a[0]
		e.axis_value = a[1]
		InputMap.action_add_event(action, e)


## -1..1, y down is back.
static func stick() -> Vector2:
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if TouchControls.stick.length() > v.length():
		v = TouchControls.stick
	return v
