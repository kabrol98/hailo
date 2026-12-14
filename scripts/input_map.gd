extends RefCounted
## The input actions: keyboard / mouse and controller bindings, added to the
## InputMap at startup (main.gd calls setup()). Look is read raw and shaped in
## player.gd; menus use the ui_* actions.


static func setup() -> void:
	# keyboard / mouse, then the controller (Xbox layout; Godot maps other
	# controllers onto the same buttons)
	_bind("move_forward", [KEY_W, KEY_UP], [], [], [[JOY_AXIS_LEFT_Y, -1.0]], 0.2)
	_bind("move_back", [KEY_S, KEY_DOWN], [], [], [[JOY_AXIS_LEFT_Y, 1.0]], 0.2)
	_bind("move_left", [KEY_A, KEY_LEFT], [], [], [[JOY_AXIS_LEFT_X, -1.0]], 0.2)
	_bind("move_right", [KEY_D, KEY_RIGHT], [], [], [[JOY_AXIS_LEFT_X, 1.0]], 0.2)
	# look is read raw and shaped in player.gd (dead zone, curve, aim assist)
	_bind("look_left", [], [], [], [[JOY_AXIS_RIGHT_X, -1.0]], 0.0)
	_bind("look_right", [], [], [], [[JOY_AXIS_RIGHT_X, 1.0]], 0.0)
	_bind("look_up", [], [], [], [[JOY_AXIS_RIGHT_Y, -1.0]], 0.0)
	_bind("look_down", [], [], [], [[JOY_AXIS_RIGHT_Y, 1.0]], 0.0)
	_bind("jump", [KEY_SPACE], [], [JOY_BUTTON_A])
	_bind("sprint", [KEY_SHIFT])
	_bind("sprint_toggle", [], [], [JOY_BUTTON_LEFT_STICK])
	_bind("crouch", [KEY_C, KEY_CTRL], [], [JOY_BUTTON_B])
	_bind("reload", [KEY_R])
	_bind("interact", [KEY_E])
	# controller X: tap to reload, hold to pick up (player.gd)
	_bind("pad_x", [], [], [JOY_BUTTON_X])
	_bind("switch_weapon", [KEY_Q], [], [JOY_BUTTON_Y, JOY_BUTTON_LEFT_SHOULDER])
	_bind("weapon_1", [KEY_1])
	_bind("weapon_2", [KEY_2])
	_bind("grenade", [KEY_G], [], [JOY_BUTTON_RIGHT_SHOULDER])
	_bind("melee", [KEY_F, KEY_V], [], [JOY_BUTTON_RIGHT_STICK])
	_bind("flashlight", [KEY_T], [], [JOY_BUTTON_DPAD_UP])
	_bind("fire", [], [MOUSE_BUTTON_LEFT], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]], 0.3)
	_bind("aim", [], [MOUSE_BUTTON_RIGHT], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]], 0.3)
	_bind("pause", [KEY_ESCAPE], [], [JOY_BUTTON_START])
	# campaign: map screen, cycle the tracked objective
	_bind("map", [KEY_M], [], [JOY_BUTTON_BACK])
	_bind("track_next", [KEY_N], [], [JOY_BUTTON_DPAD_DOWN])
	# campaign: gadget, med-injector
	_bind("gadget", [KEY_Z], [], [JOY_BUTTON_DPAD_RIGHT])
	_bind("injector", [KEY_H], [], [JOY_BUTTON_DPAD_LEFT])
	# menus
	_bind("ui_accept", [], [], [JOY_BUTTON_A])
	_bind("ui_cancel", [], [], [JOY_BUTTON_B])
	_bind("ui_up", [], [], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_LEFT_Y, -1.0]])
	_bind("ui_down", [], [], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_LEFT_Y, 1.0]])
	_bind("ui_left", [], [], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_bind("ui_right", [], [], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_bind("tab_prev", [], [], [JOY_BUTTON_LEFT_SHOULDER])
	_bind("tab_next", [], [], [JOY_BUTTON_RIGHT_SHOULDER])


## Adds keys, mouse buttons, joypad buttons and joypad axes ([axis, direction])
## to an action. `deadzone` < 0 keeps an existing action's dead zone.
static func _bind(action: String, keys: Array, buttons: Array = [], joy_buttons: Array = [],
		joy_axes: Array = [], deadzone := -1.0) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.5 if deadzone < 0.0 else deadzone)
	elif deadzone >= 0.0:
		InputMap.action_set_deadzone(action, deadzone)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
	for b in buttons:
		var mb := InputEventMouseButton.new()
		mb.button_index = b
		InputMap.action_add_event(action, mb)
	for jb in joy_buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = jb
		e.device = -1
		InputMap.action_add_event(action, e)
	for ja in joy_axes:
		var m := InputEventJoypadMotion.new()
		m.axis = ja[0]
		m.axis_value = ja[1]
		m.device = -1
		InputMap.action_add_event(action, m)
