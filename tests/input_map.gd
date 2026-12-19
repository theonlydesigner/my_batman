extends SceneTree

var expected_bindings: Dictionary = {
	"move_left": KEY_A,
	"move_right": KEY_D,
	"move_up": KEY_W,
	"move_down": KEY_S,
	"crouch": KEY_SHIFT,
	"jump": KEY_SPACE
}

func _initialize() -> void:
	for action in expected_bindings:
		if not InputMap.has_action(action):
			push_error("Missing input action: " + action)
			quit(1)
			return
		var found_binding := false
		for event in InputMap.action_get_events(action):
			if event is InputEventKey and event.physical_keycode == expected_bindings[action]:
				found_binding = true
		if not found_binding:
			push_error("Missing key binding for: " + action)
			quit(1)
			return
	quit()
