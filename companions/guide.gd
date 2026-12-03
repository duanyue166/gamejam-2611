extends CharacterBody2D

const CLOSE_DISTANCE := 24.0
const FOLLOW_RESPONSE := 8.0
const ACCELERATION := 4000.0
const JUMP_LOOKAHEAD := 44.0
const FLOOR_PROBE := 56.0
const SPAWN_CLEARANCE := 24.0
const CATCH_UP_DISTANCE := 340.0
const CATCH_UP_DELAY := 1.2

@export var enabled := true
@export var target: Player
@export_range(32.0, 256.0, 1.0) var follow_distance := 112.0
@export_range(1.0, 1500.0, 1.0) var move_speed := 580.0
@export_range(1.0, 1500.0, 1.0) var jump_speed := 1000.0

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D

var _jump_direction := 0.0
var _separated_time := 0.0
var _retry_spawn := false


func _ready() -> void:
	if not enabled:
		hide()
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	if is_instance_valid(target):
		target.rewound.connect(_on_target_rewound)


func _physics_process(delta: float) -> void:
	if not visible or not is_instance_valid(target):
		return

	var offset := target.global_position - global_position
	if _retry_spawn and target.is_on_floor():
		if offset.length_squared() <= CLOSE_DISTANCE * CLOSE_DISTANCE:
			reset_position()
			offset = target.global_position - global_position
		_retry_spawn = false
	if offset.length_squared() > CATCH_UP_DISTANCE * CATCH_UP_DISTANCE and target.is_on_floor():
		_separated_time += delta
		if _separated_time >= CATCH_UP_DELAY:
			reset_position()
			return
	else:
		_separated_time = 0.0

	var was_grounded := is_on_floor() and up_direction == target.up_direction
	_match_target_gravity()
	var desired_speed := _get_follow_speed(offset)
	if was_grounded:
		_jump_direction = 0.0
		velocity.y = 0.0
		var direction := signf(desired_speed)
		if direction != 0.0 and _should_jump(direction, offset.dot(up_direction)):
			_jump_direction = direction
			velocity.y = jump_speed * up_direction.y
	else:
		velocity.y += get_gravity().y * target.gravity_sign * target.movement_data.gravity_scale * delta

	# Keep moving toward a landing even after reaching the usual follow distance.
	if offset.x * _jump_direction > CLOSE_DISTANCE:
		desired_speed = _jump_direction * maxf(absf(desired_speed), move_speed * 0.65)
	velocity.x = move_toward(velocity.x, desired_speed, ACCELERATION * delta)
	move_and_slide()
	_update_animation(signf(offset.x))


func reset_position() -> void:
	_match_target_gravity()
	velocity = Vector2.ZERO
	_jump_direction = 0.0
	_separated_time = 0.0
	var facing := -1.0 if target.sprite.flip_h else 1.0
	global_position = _get_spawn_position(facing)
	# The stage collision may still be loading when the player is first placed.
	_retry_spawn = global_position == target.global_position
	_sprite.flip_h = target.global_position.x < global_position.x
	_sprite.play(&"idle")
	reset_physics_interpolation()


func _match_target_gravity() -> void:
	up_direction = target.up_direction
	_sprite.flip_v = up_direction.y > 0.0
	_sprite.position.y = -47.0 + 9.0 * up_direction.y


func _get_follow_speed(offset: Vector2) -> float:
	var direction := signf(offset.x)
	var stop_distance := follow_distance
	if target.is_on_floor():
		var stopping_point := global_transform
		stopping_point.origin = target.global_position - Vector2(direction * follow_distance, 0.0)
		if offset.dot(up_direction) > FLOOR_PROBE or not test_move(stopping_point, -up_direction * FLOOR_PROBE):
			stop_distance = CLOSE_DISTANCE
	var remaining := maxf(absf(offset.x) - stop_distance, 0.0)
	return direction * minf(remaining * FOLLOW_RESPONSE, move_speed)


func _should_jump(direction: float, target_height: float) -> bool:
	var forward := Vector2(direction * JUMP_LOOKAHEAD, 0.0)
	if test_move(global_transform, forward):
		return true
	var ahead := global_transform.translated(forward)
	return target_height >= -FLOOR_PROBE and not test_move(ahead, -up_direction * FLOOR_PROBE)


func _get_spawn_position(facing: float) -> Vector2:
	var origin := global_transform
	# A spawn marker can be slightly below the resting height.
	origin.origin = target.global_position + up_direction * SPAWN_CLEARANCE
	var collision := KinematicCollision2D.new()
	for direction: float in [-facing, facing]:
		var offset := Vector2(direction * follow_distance, 0.0)
		if test_move(origin, offset, collision):
			offset = collision.get_travel()
		if absf(offset.x) < CLOSE_DISTANCE:
			continue
		var candidate := origin.translated(offset)
		if test_move(candidate, -up_direction * FLOOR_PROBE, collision):
			return candidate.origin + collision.get_travel()
	return target.global_position


func _update_animation(direction_to_target: float) -> void:
	var speed := absf(velocity.x)
	if speed > 6.0:
		_sprite.flip_h = velocity.x < 0.0
	elif is_on_floor() and direction_to_target != 0.0:
		_sprite.flip_h = direction_to_target < 0.0

	if not is_on_floor():
		_sprite.play(&"jump" if velocity.dot(up_direction) > 0.0 else &"fall")
	elif speed < 6.0:
		_sprite.play(&"idle")
	else:
		_sprite.play(&"walk" if speed < move_speed * 0.65 else &"run")


func _on_target_rewound(_from_position: Vector2) -> void:
	reset_position()
