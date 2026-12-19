extends SceneTree

const BATMAN_SCENE = preload("res://scenes/batman.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	var batman = BATMAN_SCENE.instantiate()
	root.add_child(batman)
	batman.set_physics_process(false)
	await process_frame
	var sprite: AnimatedSprite2D = batman.get_node("AnimatedSprite2D")
	var screen_size := DisplayServer.screen_get_size()
	var window_size := DisplayServer.window_get_size()
	var max_position := Vector2i(
		max(screen_size.x - window_size.x, 0),
		max(screen_size.y - window_size.y, 0)
	)
	_check(DisplayServer.window_get_position() == max_position, "Batman starts at the screen's bottom-right")

	var center := Vector2i(screen_size / 2)
	DisplayServer.window_set_position(center)
	batman.call("_physics_process", 0.1)
	_check(DisplayServer.window_get_position() == center, "Batman does not move without input")

	_move(batman, [&"move_left"], 0.1)
	_check(DisplayServer.window_get_position().x == center.x - 30, "A moves Batman left at 300 pixels per second")

	DisplayServer.window_set_position(center)
	_move(batman, [&"move_left", &"move_up"], 0.1)
	var diagonal_distance := Vector2(DisplayServer.window_get_position() - center).length()
	_check(absf(diagonal_distance - 30.0) < 1.0, "Diagonal movement is normalized")

	DisplayServer.window_set_position(Vector2i.ZERO)
	_move(batman, [&"move_left", &"move_up"], 0.1)
	_check(DisplayServer.window_get_position() == Vector2i.ZERO, "Movement clamps at the top-left edge")

	DisplayServer.window_set_position(max_position)
	_move(batman, [&"move_right", &"move_down"], 0.1)
	_check(DisplayServer.window_get_position() == max_position, "Movement clamps at the bottom-right edge")

	var frames: SpriteFrames = sprite.sprite_frames
	Input.action_press("crouch")
	Input.action_press("move_left")
	DisplayServer.window_set_position(center)
	batman.call("_physics_process", 0.1)
	Input.action_release("crouch")
	Input.action_release("move_left")
	var expected_crouch_animation: StringName = &"crouch" if frames.has_animation(&"crouch") else &"walk"
	_check(sprite.animation == expected_crouch_animation, "Crouch plays when available and otherwise falls back safely")
	_check(DisplayServer.window_get_position().x == center.x - 30, "Missing crouch clip does not block movement")

	Input.action_press("jump")
	batman.call("_physics_process", 0.1)
	Input.action_release("jump")
	await process_frame
	var expected_jump_animation: StringName = &"jump" if frames.has_animation(&"jump") else &"idle"
	_check(sprite.animation == expected_jump_animation, "Space plays jump when available and does not trigger an attack")
	_add_animation(frames, &"jump_punch", false)
	_add_animation(frames, &"jump_throw", false)
	_mouse(batman, MOUSE_BUTTON_LEFT, true)
	_check(sprite.animation == &"jump_punch", "Left-click while airborne plays jump_punch")
	_mouse(batman, MOUSE_BUTTON_RIGHT, true)
	_check(sprite.animation == &"jump_throw", "Right-click during a jump plays jump_throw")
	batman.call("_on_animation_finished")
	batman.call("_physics_process", 0.6)
	_add_animation(frames, &"jump", false)
	Input.action_press("jump")
	batman.call("_physics_process", 0.1)
	Input.action_release("jump")
	await process_frame
	_check(sprite.animation == &"jump", "Space plays jump animation when available")
	batman.call("_on_animation_finished")
	batman.call("_physics_process", 0.6)

	_move(batman, [&"move_right"], 0.1)
	_add_animation(frames, &"turn", false)
	DisplayServer.window_set_position(center)
	_move(batman, [&"move_left"], 0.1)
	_check(sprite.animation == &"turn" and sprite.flip_h, "Reversing left plays turn and faces left")
	await create_timer(0.3).timeout
	_move(batman, [&"move_right"], 0.1)
	_check(sprite.animation == &"turn" and not sprite.flip_h, "Reversing right plays turn and faces right")
	await create_timer(0.3).timeout

	_add_animation(frames, &"crouch", true)
	_move(batman, [&"move_left"], 0.1)
	_check(sprite.animation == &"turn", "Direction reversal starts a turn before interruption")
	Input.action_press("crouch")
	batman.call("_physics_process", 0.1)
	Input.action_release("crouch")
	_check(sprite.animation == &"crouch", "Crouch interrupts a turn")
	batman.call("_physics_process", 0.1)
	_check(sprite.animation == &"turn" and batman.get("is_turning"), "Interrupted turn resumes after crouching")
	await create_timer(0.3).timeout

	DisplayServer.window_set_position(center)
	Input.action_press("crouch")
	Input.action_press("move_left")
	batman.call("_physics_process", 0.1)
	Input.action_release("crouch")
	Input.action_release("move_left")
	_check(sprite.animation == expected_crouch_animation, "Shift plays crouch when available")
	_check(DisplayServer.window_get_position().x == center.x - 30, "Batman can move while crouching")

	_add_animation(frames, &"punch", false)
	_add_animation(frames, &"throw", false)
	_mouse(batman, MOUSE_BUTTON_LEFT, true)
	_check(not batman.get("is_dragging"), "Plain left-click does not start dragging")
	_check(sprite.animation == &"punch", "Ground left-click plays punch")
	var attack_position := DisplayServer.window_get_position()
	_move(batman, [&"move_right"], 0.1)
	_check(DisplayServer.window_get_position().x == attack_position.x + 30, "Movement continues during attack animation")
	_check(sprite.animation == &"punch", "Attack animation takes priority while moving")
	_mouse(batman, MOUSE_BUTTON_RIGHT, true)
	_check(sprite.animation == &"throw", "Ground right-click plays throw")

	var batarang_frames: SpriteFrames = batman.get("batarang_frames")
	_check(
		batarang_frames != null and batarang_frames.has_animation(&"batarang"),
		"Scene provides its separate batarang animation"
	)
	var area: Area2D = batman.get_node("Area2D")
	_check(
		area.input_event.is_connected(Callable(batman, "_on_area_input")),
		"Area2D routes mouse events to the controller"
	)
	var projectiles_before := get_nodes_in_group("batarangs").size()
	batman.set("batarang_frames", null)
	_mouse(batman, MOUSE_BUTTON_RIGHT, true)
	sprite.frame = 2
	await process_frame
	_check(get_nodes_in_group("batarangs").size() == projectiles_before, "Missing separate batarang frames create no projectile")

	batman.set("batarang_frames", batarang_frames)
	_emit_mouse(area, MOUSE_BUTTON_RIGHT)
	await physics_frame
	_check(get_nodes_in_group("batarangs").size() == projectiles_before, "Batarang waits for the throw release frame")
	await create_timer(0.55).timeout
	var projectile_windows := get_nodes_in_group("batarangs")
	_check(
		projectile_windows.size() == projectiles_before + 1,
		"Viewport right-click and throw release create a batarang window"
	)
	if projectile_windows.size() > 0:
		var projectile: Window = projectile_windows.back()
		var projectile_sprite: AnimatedSprite2D = projectile.get_node("AnimatedSprite2D")
		_check(projectile.get_parent() == root, "Batarang window is independent of Batman's window")
		_check(projectile.visible and projectile_sprite.visible, "Separate batarang window and sprite are visible")
		_check(projectile_sprite.animation == &"batarang", "Separate projectile plays its own batarang animation")
		_check(projectile_sprite.flip_h == (batman.get("facing") < 0), "Batarang faces Batman's throw direction")
		_check(projectile.size == Vector2i(56, 60), "Batarang window scales sprite up for testing")
		var projectile_start := projectile.position.x
		batman.call("_physics_process", 1.0)
		_check(projectile.position.x == projectile_start + 300, "Batarang travels across the screen at 300 pixels per second")
		_check(
			projectile.position.x > DisplayServer.window_get_position().x + DisplayServer.window_get_size().x,
			"Batarang flies beyond Batman's window"
		)
		projectile.position.x = screen_size.x + 1
		batman.call("_physics_process", 0.1)
		_check(projectile.is_queued_for_deletion(), "Batarang disappears after leaving the screen")

	await process_frame
	batman.call("_on_animation_finished")
	Input.action_press("jump")
	batman.call("_physics_process", 0.1)
	Input.action_release("jump")
	await process_frame
	_mouse(batman, MOUSE_BUTTON_RIGHT, true)
	_check(sprite.animation == &"jump_throw", "Right-click while jumping plays jump_throw")
	sprite.frame = 2
	await process_frame
	projectile_windows = get_nodes_in_group("batarangs")
	_check(projectile_windows.size() == projectiles_before + 1, "Jump-throw release creates a separate batarang window")
	for projectile in projectile_windows:
		projectile.queue_free()
	batman.call("_on_animation_finished")
	batman.call("_physics_process", 0.6)

	var drag_origin := center
	DisplayServer.window_set_position(drag_origin)
	DisplayServer.warp_mouse(Vector2i(20, 20))
	var drag_press := InputEventMouseButton.new()
	drag_press.button_index = MOUSE_BUTTON_LEFT
	drag_press.pressed = true
	drag_press.alt_pressed = true
	drag_press.position = Vector2(20, 20)
	batman.call("_on_area_input", null, drag_press, 0)
	_check(batman.get("is_dragging"), "Alt+left-click starts window dragging")
	DisplayServer.warp_mouse(Vector2i(45, 30))
	batman.call("_physics_process", 0.1)
	_check(DisplayServer.window_get_position() == drag_origin + Vector2i(25, 10), "Alt+left-drag moves the window")
	var drag_release := InputEventMouseButton.new()
	drag_release.button_index = MOUSE_BUTTON_LEFT
	drag_release.position = Vector2(199, 199)
	if batman.has_method("_input"):
		batman.call("_input", drag_release)
	_check(not batman.get("is_dragging"), "Releasing left mouse stops window dragging")

	for failure in failures:
		push_error(failure)
	batman.queue_free()
	quit(1 if not failures.is_empty() else 0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _move(batman: Node, actions: Array[StringName], delta: float) -> void:
	for action in actions:
		Input.action_press(action)
	batman.call("_physics_process", delta)
	for action in actions:
		Input.action_release(action)

func _mouse(batman: Node, button: MouseButton, pressed: bool, alt_pressed: bool = false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.alt_pressed = alt_pressed
	batman.call("_on_area_input", null, event, 0)

func _emit_mouse(area: Area2D, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.window_id = area.get_viewport().get_window_id()
	event.position = Vector2(105, 88)
	event.global_position = Vector2(105, 88)
	Input.parse_input_event(event)
	event = InputEventMouseButton.new()
	event.button_index = button
	event.window_id = area.get_viewport().get_window_id()
	event.position = Vector2(105, 88)
	event.global_position = Vector2(105, 88)
	Input.parse_input_event(event)

func _add_animation(frames: SpriteFrames, animation: StringName, loop: bool) -> void:
	if frames.has_animation(animation):
		return
	frames.add_animation(animation)
	frames.add_frame(animation, PlaceholderTexture2D.new())
	frames.set_animation_loop(animation, loop)
