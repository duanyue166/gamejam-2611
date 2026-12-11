@tool
class_name RollingRock
extends RigidBody2D

const MIN_HIT_SPEED := 100.0
const BASE_BODY_RADIUS := 136.0
const BASE_HITBOX_RADIUS := 144.0
const BASE_DEAD_ZONE_RADIUS := 152.0
const ROLL_SOUND_FADE_TIME := 0.16

## Multiplier for the rock's visible size and all three collision radii.
@export_range(0.001, 4.0, 0.001, "or_greater", "suffix:×") var size_scale := 1.0:
	set(value):
		if not is_finite(value) or value <= 0.0:
			return
		size_scale = value
		if is_node_ready():
			_apply_size()
## Signed horizontal speed at release. Set to zero to let the slope start the roll.
@export_range(-2000.0, 2000.0, 1.0, "suffix:px/s") var initial_speed := 280.0
## Unique across stages. Leave empty for rocks that reset when their stage is rebuilt.
@export var world_state_id: String

@onready var _visual: Sprite2D = $RockVisual
@onready var _hitbox_shape: CollisionShape2D = $Hitbox/CollisionShape2D
@onready var _dead_zone_shape: CollisionShape2D = $DeadZone/CollisionShape2D
@onready var _shape: CircleShape2D = $CollisionShape2D.shape
@onready var _hitbox_circle: CircleShape2D = _hitbox_shape.shape
@onready var _dead_zone_circle: CircleShape2D = _dead_zone_shape.shape
@onready var _roll_sound: AudioStreamPlayer2D = $RollSound

var _released := false
var _spawn_transform: Transform2D
var _roll_sound_gain := 0.0


func _ready() -> void:
	_apply_size()
	_spawn_transform = transform
	set_physics_process(false)
	if not Engine.is_editor_hint() and not world_state_id.is_empty():
		_restore_world_state()


func _apply_size() -> void:
	_visual.scale = Vector2.ONE * (BASE_BODY_RADIUS * 2.0 / _visual.texture.get_height()) * size_scale
	_shape.radius = BASE_BODY_RADIUS * size_scale
	_hitbox_circle.radius = BASE_HITBOX_RADIUS * size_scale
	_dead_zone_circle.radius = BASE_DEAD_ZONE_RADIUS * size_scale


## Connect a trigger signal such as body_entered to release this rock.
func roll(_trigger: Variant = null) -> void:
	if _released:
		return
	_released = true
	_start_rolling.call_deferred()


func _start_rolling() -> void:
	if not is_inside_tree() or not _released or is_physics_processing():
		return
	freeze = false
	sleeping = false
	linear_velocity = Vector2(initial_speed, 0.0)
	angular_velocity = initial_speed / _shape.radius
	set_physics_process(true)
	if not Engine.is_editor_hint() and not world_state_id.is_empty():
		_record_world_state()


func reset() -> void:
	_released = false
	set_physics_process(false)
	_roll_sound.stop()
	_roll_sound_gain = 0.0
	freeze = true
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	transform = _spawn_transform
	reset_physics_interpolation()
	_set_hazard_shapes_disabled(true)
	if not Engine.is_editor_hint():
		WorldState.set_object_state(world_state_id, {})


func _restore_world_state() -> void:
	var state := WorldState.get_object_state(world_state_id)
	if state.is_empty():
		return
	_released = true
	position = Vector2(state["x"], state["y"])
	rotation = state["rotation"]
	force_update_transform()
	reset_physics_interpolation()
	freeze = false
	linear_velocity = Vector2(state["velocity_x"], state["velocity_y"])
	angular_velocity = state["angular_velocity"]
	sleeping = state["sleeping"]
	set_physics_process(true)


func _record_world_state() -> void:
	WorldState.set_object_state(world_state_id, {
		"x": position.x,
		"y": position.y,
		"rotation": rotation,
		"velocity_x": linear_velocity.x,
		"velocity_y": linear_velocity.y,
		"angular_velocity": angular_velocity,
		"sleeping": sleeping,
	})


func _physics_process(delta: float) -> void:
	var stopped := freeze or sleeping or linear_velocity.length_squared() < MIN_HIT_SPEED * MIN_HIT_SPEED
	_set_hazard_shapes_disabled(stopped)
	if not Engine.is_editor_hint():
		_update_roll_sound(stopped, delta)
		if not world_state_id.is_empty():
			_record_world_state()


func _update_roll_sound(stopped: bool, delta: float) -> void:
	var target_gain := 0.0 if stopped else 1.0
	_roll_sound_gain = move_toward(_roll_sound_gain, target_gain, delta / ROLL_SOUND_FADE_TIME)
	if is_zero_approx(_roll_sound_gain):
		_roll_sound.stop()
		return
	_roll_sound.volume_db = linear_to_db(_roll_sound_gain)
	if not _roll_sound.playing:
		_roll_sound.play()


func _set_hazard_shapes_disabled(disabled: bool) -> void:
	if _hitbox_shape.disabled != disabled:
		_hitbox_shape.disabled = disabled
	if _dead_zone_shape.disabled != disabled:
		_dead_zone_shape.disabled = disabled
