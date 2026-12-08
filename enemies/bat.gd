extends Enemy

signal dive_started

enum State { IDLE, AIM, DIVE, RETREAT }

const PLAYER_COLLISION_MASK := 1 << 3

@export_group("Detection")
@export_range(1.0, 2000.0, 1.0, "or_greater", "suffix:px") var detection_radius := 620.0
## Time spent tracking the player before locking the dive direction.
@export_range(0.0, 5.0, 0.05, "or_greater", "suffix:s") var turn_duration := 1.0

@export_group("Attack")
@export_range(1.0, 3000.0, 1.0, "or_greater", "suffix:px/s") var dive_speed := 1100.0
## Minimum dive distance. The dive extends farther if needed to reach the locked point.
@export_range(1.0, 2000.0, 1.0, "or_greater", "suffix:px") var dive_distance := 240.0
@export_range(1, 99, 1, "or_greater") var attack_damage := 1

@export_group("Retreat")
@export_range(1.0, 3000.0, 1.0, "or_greater", "suffix:px/s") var retreat_speed := 720.0
@export_range(1.0, 1000.0, 1.0, "or_greater", "suffix:px") var retreat_distance := 195.0

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _visual: Node2D = $Visual
@onready var _left_wing: Polygon2D = $Visual/LeftWing
@onready var _right_wing: Polygon2D = $Visual/RightWing

var _state := State.IDLE
var _target: Player
var _time_left := 0.0
var _dive_direction := Vector2.ZERO
var _retreat_direction := Vector2.ZERO
var _distance_left := 0.0
var _facing := 1.0
var _wing_phase := 0.0
var _world_query := PhysicsShapeQueryParameters2D.new()
var _player_query := PhysicsShapeQueryParameters2D.new()


func _ready() -> void:
	_world_query.shape = _collision_shape.shape
	_world_query.collision_mask = collision_mask
	_player_query.shape = _collision_shape.shape
	_player_query.collision_mask = PLAYER_COLLISION_MASK


func _process(delta: float) -> void:
	_wing_phase = fposmod(_wing_phase + delta * TAU * 7.0, TAU)
	var flap := sin(_wing_phase) * 0.38
	_left_wing.rotation = flap
	_right_wing.rotation = -flap
	_visual.modulate = Color(1.35, 0.85, 0.75) if _state == State.AIM else Color.WHITE
	var tilt := -0.35 * _facing if _state == State.DIVE else 0.0
	_visual.transform = Transform2D(tilt, Vector2(_facing, 1.0), 0.0, _visual.position)


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	if _state == State.IDLE:
		_find_target()
		return
	if not is_instance_valid(_target) or not _target.is_inside_tree() or _target.health <= 0:
		_state = State.IDLE
		return

	match _state:
		State.AIM:
			var offset := _target.sprite.global_position - global_position
			if offset.length_squared() > detection_radius * detection_radius or _target.is_petrified():
				_state = State.IDLE
				return
			_face_toward(offset.x)
			_time_left -= delta
			if _time_left <= 0.00001:
				_dive_direction = offset.normalized()
				_distance_left = maxf(dive_distance, offset.length()) if offset != Vector2.ZERO else 0.0
				_state = State.DIVE
				dive_started.emit()
		State.DIVE:
			_dive(delta)
		State.RETREAT:
			var step := minf(retreat_speed * delta, _distance_left)
			_distance_left -= step
			if not _move(_retreat_direction * step) or _distance_left <= 0.0:
				_state = State.IDLE


func _find_target() -> void:
	for member in get_tree().get_nodes_in_group(&"player"):
		var player := member as Player
		if player == null or player.health <= 0 or player.is_petrified():
			continue
		var offset := player.sprite.global_position - global_position
		if offset.length_squared() > detection_radius * detection_radius:
			continue
		_target = player
		_face_toward(offset.x)
		_time_left = turn_duration
		_state = State.AIM
		return


func _dive(delta: float) -> void:
	var step := minf(dive_speed * delta, _distance_left)
	var motion := _dive_direction * step
	var safe_fraction := _world_safe_fraction(motion)
	motion *= safe_fraction
	_player_query.transform = _collision_shape.global_transform
	_player_query.motion = motion
	var space_state := get_world_2d().direct_space_state
	var hit_player := false
	for hit in space_state.intersect_shape(_player_query):
		if hit.collider == _target:
			_target.take_damage(attack_damage, global_position)
			hit_player = true
			break
	global_position += motion
	_distance_left -= step
	if hit_player or safe_fraction < 1.0 or _distance_left <= 0.0:
		if safe_fraction < 1.0:
			_retreat_direction = -_dive_direction
		else:
			var away := signf(global_position.x - _target.global_position.x)
			if is_zero_approx(away):
				away = -_facing
			_retreat_direction = Vector2(away, -1.0).normalized()
		_face_toward(_retreat_direction.x)
		_distance_left = retreat_distance
		_state = State.RETREAT


func _move(motion: Vector2) -> bool:
	var safe_fraction := _world_safe_fraction(motion)
	global_position += motion * safe_fraction
	return safe_fraction == 1.0


func _world_safe_fraction(motion: Vector2) -> float:
	if motion.is_zero_approx():
		return 1.0
	_world_query.transform = _collision_shape.global_transform
	_world_query.motion = motion
	return get_world_2d().direct_space_state.cast_motion(_world_query)[0]


func _face_toward(offset_x: float) -> void:
	if not is_zero_approx(offset_x):
		_facing = signf(offset_x)
