extends Area2D

signal landed

const WORLD_COLLISION_MASK := 1 << 0
const ENEMY_COLLISION_MASK := 1 << 5
const LANDING_DELAY := 0.1

## Disable the hazard after one drop until reset. Disable this option to rearm after landing.
@export var one_shot := true
## Time repeating hazards stay hidden before resetting. A new trigger can rearm them sooner.
@export_range(0.0, 60.0, 0.01, "or_greater", "suffix:s") var reset_cooldown := 1.0
@export_range(1.0, 2000.0, 1.0, "or_greater", "suffix:px/s") var fall_speed: float = 480.0
## End the drop at this distance if there is no floor.
@export_range(1.0, 4096.0, 1.0, "or_greater", "suffix:px") var max_fall_distance := 2048.0
@export_range(1, 99, 1, "or_greater") var enemy_damage := 1

var _fall_query := PhysicsShapeQueryParameters2D.new()
var _enemy_query := PhysicsShapeQueryParameters2D.new()
var _hit_enemies: Dictionary[int, bool] = {}
var _rest_position: Vector2
var _rest_collision_layer: int
var _rest_visible: bool
var _landing_timer: SceneTreeTimer
var _reset_timer: SceneTreeTimer
var _fall_distance := 0.0
var _triggered := false


func _ready() -> void:
	_rest_position = position
	_rest_collision_layer = collision_layer
	_rest_visible = visible
	_fall_query.collision_mask = WORLD_COLLISION_MASK
	_enemy_query.collision_mask = ENEMY_COLLISION_MASK
	_enemy_query.collide_with_bodies = false
	_enemy_query.collide_with_areas = true
	set_physics_process(false)


func is_armed() -> bool:
	return not _triggered


func fall(_trigger: Variant = null) -> void:
	if _reset_timer != null:
		reset()
	if not is_armed():
		return
	_triggered = true
	set_physics_process(true)


func reset() -> void:
	set_physics_process(false)
	if _landing_timer != null:
		_landing_timer.timeout.disconnect(_finish_drop)
		_landing_timer = null
	if _reset_timer != null:
		_reset_timer.timeout.disconnect(reset)
		_reset_timer = null
	position = _rest_position
	reset_physics_interpolation()
	collision_layer = _rest_collision_layer
	visible = _rest_visible
	_fall_distance = 0.0
	_hit_enemies.clear()
	_triggered = false


func _physics_process(delta: float) -> void:
	var motion := Vector2.DOWN * minf(fall_speed * delta, max_fall_distance - _fall_distance)
	var space_state := get_world_2d().direct_space_state
	var safe_fraction := 1.0
	_fall_query.motion = motion

	# Sweep the same convex shapes that the hazard area uses for damage.
	for owner_id in get_shape_owners():
		if is_shape_owner_disabled(owner_id):
			continue
		_fall_query.transform = global_transform * shape_owner_get_transform(owner_id)
		for shape_index in shape_owner_get_shape_count(owner_id):
			_fall_query.shape = shape_owner_get_shape(owner_id, shape_index)
			safe_fraction = minf(safe_fraction, space_state.cast_motion(_fall_query)[0])

	motion *= safe_fraction
	_damage_enemies(space_state, motion)
	global_position += motion
	_fall_distance += motion.y
	if safe_fraction < 1.0 or _fall_distance >= max_fall_distance:
		set_physics_process(false)
		collision_layer = 0
		_landing_timer = get_tree().create_timer(LANDING_DELAY, false, true)
		_landing_timer.timeout.connect(_finish_drop)
		landed.emit()


func _damage_enemies(space_state: PhysicsDirectSpaceState2D, motion: Vector2) -> void:
	_enemy_query.motion = motion
	for owner_id in get_shape_owners():
		if is_shape_owner_disabled(owner_id):
			continue
		_enemy_query.transform = global_transform * shape_owner_get_transform(owner_id)
		for shape_index in shape_owner_get_shape_count(owner_id):
			_enemy_query.shape = shape_owner_get_shape(owner_id, shape_index)
			for hit in space_state.intersect_shape(_enemy_query):
				var enemy := hit.collider as Enemy
				if enemy == null or enemy.is_queued_for_deletion():
					continue
				var enemy_id := enemy.get_instance_id()
				if _hit_enemies.has(enemy_id):
					continue
				_hit_enemies[enemy_id] = true
				enemy.take_damage(enemy_damage, self)


func _finish_drop() -> void:
	_landing_timer = null
	hide()
	if one_shot:
		return
	if reset_cooldown <= 0.0:
		reset()
		return
	_reset_timer = get_tree().create_timer(reset_cooldown, false, true)
	_reset_timer.timeout.connect(reset)
