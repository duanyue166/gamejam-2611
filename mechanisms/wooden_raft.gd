@tool
class_name WoodenRaft
extends RigidBody2D
## As a child of a MovingPlatform, follows its horizontal route while floating freely.

const WOOD_COLOR := Color(0.52, 0.32, 0.17)
const EDGE_COLOR := Color(0.77, 0.54, 0.30)
const ROPE_COLOR := Color(0.31, 0.23, 0.16)

## Hull and deck size in pixels. Keep the raft level when placing it.
@export var hull_size := Vector2(220.0, 28.0):
	set(value):
		hull_size = value.max(Vector2.ONE)
		if is_node_ready():
			_resize_hull()

@export_group("Buoyancy")
## Maximum buoyancy in multiples of the raft's own weight.
@export_range(1.0, 8.0, 0.05, "or_greater") var buoyancy := 2.2
## Vertical damping while submerged. Higher values slow the sinking and rising.
@export_range(0.0, 40.0, 0.5, "or_greater") var water_drag := 14.0

@export_group("Rider Load")
## Weight applied by the petrified player, relative to the normal player.
@export_range(1.0, 20.0, 0.1, "or_greater") var stone_weight_multiplier := 9.0
## Fraction of the rider's landing impulse transferred to the raft.
@export_range(0.0, 1.0, 0.05) var landing_impulse_scale := 0.25

var _water_query := PhysicsShapeQueryParameters2D.new()
var _resting_on_floor := false
var _horizontal_guide: MovingPlatform
var _guide_offset_x := 0.0

@onready var _collider: CollisionShape2D = $Hull
@onready var _hull := _collider.shape as RectangleShape2D


func _ready() -> void:
	_resize_hull()
	_water_query.shape = _hull
	_water_query.collision_mask = WaterVolume.COLLISION_LAYER
	_water_query.collide_with_bodies = false
	_water_query.collide_with_areas = true
	if Engine.is_editor_hint():
		return

	_horizontal_guide = get_parent() as MovingPlatform
	if _horizontal_guide == null:
		return
	if not _horizontal_guide.is_node_ready():
		await _horizontal_guide.ready
	var spawn_transform := global_transform
	_guide_offset_x = spawn_transform.origin.x - _horizontal_guide.global_position.x
	# The raft must travel by its own velocity for riders to inherit its motion.
	top_level = true
	global_transform = spawn_transform
	reset_physics_interpolation()


func apply_rider_load(weight: Vector2, fall_speed: float, up: Vector2, is_stone: bool) -> void:
	apply_central_force(weight * (stone_weight_multiplier if is_stone else 1.0))
	if fall_speed > 0.0:
		apply_central_impulse(-up * fall_speed * landing_impulse_scale)


func is_sinking() -> bool:
	return not freeze and not _resting_on_floor and linear_velocity.y > 0.0


func reset_to(world_position: Vector2) -> void:
	global_position = world_position
	linear_velocity = Vector2.ZERO
	reset_physics_interpolation()


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if Engine.is_editor_hint():
		return

	if is_instance_valid(_horizontal_guide):
		var target_x := _horizontal_guide.global_position.x + _guide_offset_x
		var speed_limit := _horizontal_guide.move_speed
		var speed := clampf((target_x - state.transform.origin.x) / state.step, -speed_limit, speed_limit)
		# Godot applies linear damping after this callback. Compensate on the guided axis only.
		var speed_retention := maxf(1.0 - state.total_linear_damp * state.step, 0.0)
		if speed_retention > 0.0:
			speed /= speed_retention
		state.linear_velocity = Vector2(speed, state.linear_velocity.y)

	_resting_on_floor = false
	for index in state.get_contact_count():
		if state.get_contact_local_normal(index).dot(Vector2.UP) > 0.5:
			_resting_on_floor = true
			break

	_water_query.transform = state.transform * _collider.transform
	var waters: Array[WaterVolume] = []
	var water_speed_sum := 0.0
	for hit in state.get_space_state().intersect_shape(_water_query):
		var water := hit.collider as WaterVolume
		if water != null and not water.is_queued_for_deletion() and not waters.has(water):
			waters.append(water)
			water_speed_sum += water.surface_velocity_y
	var submerged := WaterVolume.submerged_fraction(_hull, _water_query.transform, waters)
	if submerged <= 0.0:
		return
	var lift := maxf(state.total_gravity.y, 0.0) * buoyancy * submerged
	# Cap drag so it cannot reverse the velocity in one physics step.
	var damping := minf(water_drag * submerged, 1.0 / state.step)
	var relative_speed := state.linear_velocity.y - water_speed_sum / waters.size()
	state.apply_central_force(Vector2.UP * mass * (lift + relative_speed * damping))


func _resize_hull() -> void:
	_hull.size = hull_size
	queue_redraw()


func _draw() -> void:
	var deck := Rect2(-hull_size * 0.5, hull_size)
	draw_rect(deck, WOOD_COLOR)
	draw_rect(deck, EDGE_COLOR, false, 2.0)
	for fraction in [0.3, 0.65]:
		var plank_y: float = deck.position.y + deck.size.y * fraction
		draw_line(Vector2(deck.position.x, plank_y), Vector2(deck.end.x, plank_y), ROPE_COLOR)
	for fraction in [0.15, 0.85]:
		var rope_x: float = deck.position.x + deck.size.x * fraction
		draw_rect(Rect2(rope_x - deck.size.x * 0.015, deck.position.y, deck.size.x * 0.03, deck.size.y), ROPE_COLOR)
