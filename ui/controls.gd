extends Node
## Autoload "Controls": defines every game action for keyboard/mouse and Xbox-style pads, and tracks
## which device was used last so hints show the right buttons.

signal device_changed(pad: bool)

## action -> [keys], [mouse buttons], [pad buttons], [pad axis pairs (axis, direction)]
const ACTIONS := {
	"move_left": [[KEY_A, KEY_LEFT], [], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]]],
	"move_right": [[KEY_D, KEY_RIGHT], [], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]]],
	"move_forward": [[KEY_W, KEY_UP], [], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_LEFT_Y, -1.0]]],
	"move_back": [[KEY_S, KEY_DOWN], [], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_LEFT_Y, 1.0]]],
	"look_left": [[], [], [], [[JOY_AXIS_RIGHT_X, -1.0]]],
	"look_right": [[], [], [], [[JOY_AXIS_RIGHT_X, 1.0]]],
	"look_up": [[], [], [], [[JOY_AXIS_RIGHT_Y, -1.0]]],
	"look_down": [[], [], [], [[JOY_AXIS_RIGHT_Y, 1.0]]],
	"sprint": [[KEY_SHIFT], [], [JOY_BUTTON_LEFT_SHOULDER], []],
	"sprint_toggle": [[], [], [JOY_BUTTON_LEFT_STICK], []],
	"creep": [[KEY_CTRL], [MOUSE_BUTTON_RIGHT], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]]],
	"creep_toggle": [[KEY_C], [], [JOY_BUTTON_B], []],
	"throw": [[KEY_F], [MOUSE_BUTTON_LEFT], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]]],
	"ring": [[KEY_E], [], [JOY_BUTTON_A], []],
	"taunt": [[KEY_Q], [], [JOY_BUTTON_Y], []],
	"pause": [[KEY_ESCAPE, KEY_P], [], [JOY_BUTTON_START], []],
}
const HINTS := {
	"move": ["WASD", "Left stick"], "look": ["Mouse", "Right stick"], "sprint": ["Shift", "LB / L3"],
	"creep": ["Ctrl / Right mouse", "LT"], "throw": ["Left mouse", "RT"], "ring": ["E", "A"], "taunt": ["Q", "Y"], "pause": ["Esc", "Start"],
	"accept": ["Enter", "A"], "back": ["Esc", "B"], "creep_toggle": ["C", "B"],
}

var pad := false


## Register all actions.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action: String in ACTIONS:
		InputMap.add_action(action, 0.3)
		var b: Array = ACTIONS[action]
		for key: Key in b[0]:
			var e := InputEventKey.new()
			e.physical_keycode = key
			_bind(action, e)
		for button: MouseButton in b[1]:
			var e := InputEventMouseButton.new()
			e.button_index = button
			_bind(action, e)
		for button: JoyButton in b[2]:
			var e := InputEventJoypadButton.new()
			e.button_index = button
			_bind(action, e)
		for axis: Array in b[3]:
			var e := InputEventJoypadMotion.new()
			e.axis = axis[0]
			e.axis_value = axis[1]
			_bind(action, e)


## Add one event to an action, for any device.
func _bind(action: String, event: InputEvent) -> void:
	event.device = -1
	InputMap.action_add_event(action, event)


## Notice which device is being used.
func _input(event: InputEvent) -> void:
	var now_pad := pad
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		now_pad = true
	elif event is InputEventKey or event is InputEventMouseButton or (event is InputEventMouseMotion and event.relative.length() > 3.0):
		now_pad = false
	if now_pad != pad:
		pad = now_pad
		device_changed.emit(pad)


## Button name for an action on the device in use, e.g. "[E]" or "[A]".
func hint(action: String) -> String:
	return "[%s]" % HINTS[action][1 if pad else 0]
