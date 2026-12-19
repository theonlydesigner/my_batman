extends Node2D

const MOVE_SPEED := 300.0
const PROJECTILE_SPEED := 300.0
const PROJECTILE_SCALE := 4
const JUMP_FALLBACK_DURATION := 0.6

@export var batarang_frames: SpriteFrames

var screen_size := Vector2i.ZERO
var facing := 1
var is_jumping := false
var jump_time_left := 0.0
var is_turning := false
var turn_pending := false
var active_action: StringName = &""
var pending_batarang_animation: StringName = &""
var is_dragging := false
var drag_offset := Vector2.ZERO

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var area: Area2D = $Area2D

func _ready() -> void:
	screen_size = DisplayServer.screen_get_size()
	_set_window_position(Vector2(_max_window_position()))
	animated_sprite.animation_finished.connect(_on_animation_finished)
	animated_sprite.frame_changed.connect(_on_sprite_frame_changed)
	area.input_event.connect(_on_area_input)
	_update_animation()

func _physics_process(delta: float) -> void:
	var movement := Input.get_vector("move_left", "move_right", "move_up", "move_down")

	if is_dragging:
		_set_window_position(Vector2(DisplayServer.mouse_get_position()) - drag_offset)
	elif movement != Vector2.ZERO:
		if not is_zero_approx(movement.x):
			_update_facing(int(sign(movement.x)))
		_set_window_position(Vector2(DisplayServer.window_get_position()) + movement * MOVE_SPEED * delta)

	if Input.is_action_just_pressed("jump"):
		_start_jump()

	if is_jumping:
		jump_time_left -= delta
		if jump_time_left <= 0.0:
			is_jumping = false

	_update_batarangs(delta)
	_update_animation(movement)

func _update_facing(new_facing: int) -> void:
	if facing == new_facing:
		return

	facing = new_facing
	animated_sprite.flip_h = facing < 0
	turn_pending = true

func _start_jump() -> void:
	if is_jumping:
		return

	is_jumping = true
	jump_time_left = JUMP_FALLBACK_DURATION
	if _play_animation(&"jump", false, true):
		jump_time_left = _animation_duration(&"jump")

func _play_action(animation_name: StringName) -> void:
	pending_batarang_animation = &""
	if _play_animation(animation_name, false, true):
		active_action = animation_name
	else:
		active_action = &""
		_update_animation()

func _update_animation(movement: Vector2 = Vector2.ZERO) -> void:
	if not active_action.is_empty():
		return

	if is_jumping:
		if not _play_animation(&"jump", false):
			_play_base_animation(movement)
		return

	if Input.is_action_pressed("crouch"):
		if not _play_animation(&"crouch", true):
			_play_base_animation(movement)
		return

	if is_turning:
		return

	if turn_pending:
		turn_pending = false
		if _play_animation(&"turn", false):
			is_turning = true
			return

	_play_base_animation(movement)

func _play_base_animation(movement: Vector2) -> void:
	if movement == Vector2.ZERO:
		_play_animation(&"idle", true)
	else:
		_play_animation(&"walk", true)

func _play_animation(animation_name: StringName, loop: bool, restart: bool = false) -> bool:
	var frames := animated_sprite.sprite_frames
	if not frames.has_animation(animation_name):
		return false

	if animation_name != &"turn" and animated_sprite.animation == &"turn" and is_turning:
		is_turning = false
		turn_pending = true

	frames.set_animation_loop(animation_name, loop)
	if restart or animated_sprite.animation != animation_name or not animated_sprite.is_playing():
		animated_sprite.frame = 0
		animated_sprite.play(animation_name)
	return true

func _animation_duration(animation_name: StringName) -> float:
	var frames := animated_sprite.sprite_frames
	var frame_count := frames.get_frame_count(animation_name)
	var animation_speed := frames.get_animation_speed(animation_name)
	if frame_count == 0 or animation_speed <= 0.0:
		return JUMP_FALLBACK_DURATION

	var duration := 0.0
	for frame_index in range(frame_count):
		duration += frames.get_frame_duration(animation_name, frame_index)
	return duration / animation_speed

func _on_animation_finished() -> void:
	var finished_animation := animated_sprite.animation
	if finished_animation == pending_batarang_animation:
		pending_batarang_animation = &""
	if finished_animation == &"turn":
		is_turning = false
	elif finished_animation == &"jump":
		is_jumping = false
	elif finished_animation == active_action:
		active_action = &""
	_update_animation()

func _on_sprite_frame_changed() -> void:
	if pending_batarang_animation.is_empty() or animated_sprite.animation != pending_batarang_animation:
		return

	var release_frame := animated_sprite.sprite_frames.get_frame_count(pending_batarang_animation) / 2
	if animated_sprite.frame < release_frame:
		return

	pending_batarang_animation = &""
	_throw_batarang()

func _throw_batarang() -> void:
	if batarang_frames == null or not batarang_frames.has_animation(&"batarang"):
		push_warning("Assign a separate SpriteFrames resource with a batarang animation.")
		return

	var texture := batarang_frames.get_frame_texture(&"batarang", 0)
	if texture == null:
		push_warning("The batarang animation needs at least one frame.")
		return

	batarang_frames.set_animation_loop(&"batarang", true)
	var projectile_window := Window.new()
	projectile_window.name = "Batarang"
	projectile_window.borderless = true
	projectile_window.transparent = true
	projectile_window.transparent_bg = true
	projectile_window.always_on_top = true
	projectile_window.unfocusable = true
	projectile_window.mouse_passthrough = true
	projectile_window.size = Vector2i(texture.get_size()) * PROJECTILE_SCALE
	projectile_window.position = DisplayServer.window_get_position() + Vector2i(
		roundi(animated_sprite.position.x + 30.0 * facing),
		roundi(animated_sprite.position.y - 20.0)
	)
	projectile_window.set_meta("direction", facing)
	projectile_window.add_to_group("batarangs")

	var projectile_sprite := AnimatedSprite2D.new()
	projectile_sprite.name = "AnimatedSprite2D"
	projectile_sprite.sprite_frames = batarang_frames
	projectile_sprite.position = Vector2(projectile_window.size) / 2.0
	projectile_sprite.scale = Vector2.ONE * PROJECTILE_SCALE
	projectile_sprite.flip_h = facing < 0
	projectile_window.add_child(projectile_sprite)
	get_tree().root.add_child(projectile_window)
	projectile_window.show()
	projectile_sprite.play(&"batarang")

func _update_batarangs(delta: float) -> void:
	for projectile_node in get_tree().get_nodes_in_group("batarangs"):
		var projectile := projectile_node as Window
		projectile.position.x += roundi(float(projectile.get_meta("direction")) * PROJECTILE_SPEED * delta)
		if projectile.position.x < -projectile.size.x or projectile.position.x > screen_size.x:
			projectile.queue_free()

func _max_window_position() -> Vector2i:
	var window_size := DisplayServer.window_get_size()
	return Vector2i(
		max(screen_size.x - window_size.x, 0),
		max(screen_size.y - window_size.y, 0)
	)

func _set_window_position(position: Vector2) -> void:
	var max_position := _max_window_position()
	var clamped_position := Vector2i(
		roundi(clampf(position.x, 0.0, max_position.x)),
		roundi(clampf(position.y, 0.0, max_position.y))
	)
	DisplayServer.window_set_position(clamped_position)

func _input(event: InputEvent) -> void:
	if not is_dragging or not event is InputEventMouseButton:
		return

	var mouse_event := event as InputEventMouseButton
	if mouse_event.button_index == MOUSE_BUTTON_LEFT and not mouse_event.pressed:
		is_dragging = false

func _on_area_input(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if not event is InputEventMouseButton:
		return

	var mouse_event := event as InputEventMouseButton
	if mouse_event.button_index == MOUSE_BUTTON_LEFT:
		if mouse_event.pressed and mouse_event.alt_pressed:
			is_dragging = true
			drag_offset = Vector2(DisplayServer.mouse_get_position() - DisplayServer.window_get_position())
		elif mouse_event.pressed:
			_play_action(&"jump_punch" if is_jumping else &"punch")
		elif is_dragging:
			is_dragging = false
	elif mouse_event.button_index == MOUSE_BUTTON_RIGHT and mouse_event.pressed:
		var throw_animation: StringName = &"jump_throw" if is_jumping else &"throw"
		_play_action(throw_animation)
		if active_action == throw_animation:
			pending_batarang_animation = throw_animation
