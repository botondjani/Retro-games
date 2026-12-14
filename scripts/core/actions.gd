extends Node
## A közös bemeneti akciók. A billentyűzet asztali teszteléshez van, telefonon a TouchControls nyomja őket.

const KEYS := {
	"move_left": [KEY_LEFT, KEY_A],
	"move_right": [KEY_RIGHT, KEY_D],
	"move_up": [KEY_UP, KEY_W],
	"move_down": [KEY_DOWN, KEY_S],
	"action_a": [KEY_SPACE, KEY_K],
	"action_b": [KEY_SHIFT, KEY_J],
}


func _init() -> void:
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: Key in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
