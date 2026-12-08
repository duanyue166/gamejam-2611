class_name ArrowTrap
extends Node2D

const ARROW_SCENE := preload("res://hazards/arrow_projectile.tscn")
const SAMPLE_ATTEMPTS := 64
const TARGET_ENTRY_STEPS := 20

class AreaShape:
	var shape: Shape2D
	var transform: Transform2D

	func _init(collision_shape: Shape2D, world_transform: Transform2D) -> void:
		shape = collision_shape
		transform = world_transform

## Area whose filled collision shapes define where arrows start.
@export var source_area: Area2D
## Area whose filled collision shapes define where arrows disappear.
@export var target_area: Area2D

## Allow only the first blast that launches an arrow.
@export var one_shot := false
@export_range(1.0, 3000.0, 1.0, "or_greater", "suffix:px/s") var arrow_speed := 600.0
@export_range(1, 32, 1, "or_greater") var arrows_per_blast := 1
## Damage per arrow. Set to zero for a harmless arrow.
@export_range(0, 20, 1, "or_greater") var arrow_damage := 1
## Optional projectile with encounter-specific collision and stone-breaking rules.
@export var arrow_scene: PackedScene = ARROW_SCENE

var _point_probe := RectangleShape2D.new()
var _segment_probe := SegmentShape2D.new()
var _has_fired := false


func _ready() -> void:
	_point_probe.size = Vector2.ZERO


## Connect a trigger signal here, such as pressed, finished or body_entered.
func blast(_trigger: Variant = null) -> void:
	_fire_arrows.call_deferred()


func _fire_arrows() -> void:
	if one_shot and _has_fired:
		return
	if not is_inside_tree() or is_queued_for_deletion() or arrow_speed <= 0.0 or not is_finite(arrow_speed):
		return

	var source := _area_shapes(source_area)
	var target := _area_shapes(target_area)
	if source.is_empty() or target.is_empty():
		return
	var scene := arrow_scene if arrow_scene != null else ARROW_SCENE
	for _index in range(arrows_per_blast):
		var start := _sample_point(source.pick_random())
		var entry := _target_entry(start, _sample_point(target.pick_random()), target)
		if start == entry:
			continue
		var instance := scene.instantiate()
		var arrow := instance as ArrowProjectile
		if arrow == null:
			if instance != null:
				instance.free()
			push_warning("ArrowTrap needs an ArrowProjectile scene.")
			return
		_has_fired = true
		add_child(arrow)
		arrow.launch(start, entry, arrow_speed, arrow_damage)


func _area_shapes(area: Area2D) -> Array[AreaShape]:
	var shapes: Array[AreaShape] = []
	if not is_instance_valid(area) or not area.is_inside_tree() or area.is_queued_for_deletion():
		return shapes
	for owner_id in area.get_shape_owners():
		if area.is_shape_owner_disabled(owner_id):
			continue
		var shape_transform := area.global_transform * area.shape_owner_get_transform(owner_id)
		if not shape_transform.is_finite() or shape_transform.determinant() == 0.0:
			continue
		for shape_index in area.shape_owner_get_shape_count(owner_id):
			var shape := area.shape_owner_get_shape(owner_id, shape_index)
			if (shape is RectangleShape2D or shape is CircleShape2D or shape is CapsuleShape2D
				or shape is ConvexPolygonShape2D) and shape.get_rect().has_area():
				shapes.append(AreaShape.new(shape, shape_transform))
	return shapes


func _sample_point(region: AreaShape) -> Vector2:
	var bounds := region.shape.get_rect()
	for _attempt in SAMPLE_ATTEMPTS:
		var point := Vector2(
			randf_range(bounds.position.x, bounds.end.x),
			randf_range(bounds.position.y, bounds.end.y),
		)
		if _contains_point(region.shape, point):
			return region.transform * point

	# A very thin convex polygon can be hard to sample inside its bounds.
	var polygon := region.shape as ConvexPolygonShape2D
	if polygon != null:
		var center := Vector2.ZERO
		for point in polygon.points:
			center += point
		return region.transform * (center / polygon.points.size())
	return region.transform * bounds.get_center()


func _contains_point(shape: Shape2D, point: Vector2) -> bool:
	return shape.collide(Transform2D.IDENTITY, _point_probe, Transform2D(0.0, point))


func _target_entry(start: Vector2, aim: Vector2, target: Array[AreaShape]) -> Vector2:
	var first_hit := 1.0
	for region in target:
		var to_shape := region.transform.affine_inverse()
		var local_start := to_shape * start
		var local_aim := to_shape * aim
		if _contains_point(region.shape, local_start):
			return start

		_segment_probe.a = local_start
		_segment_probe.b = local_start.lerp(local_aim, first_hit)
		if not region.shape.collide(Transform2D.IDENTITY, _segment_probe, Transform2D.IDENTITY):
			continue

		# Find the shortest prefix of this shot that touches the shape.
		var outside := 0.0
		for _step in TARGET_ENTRY_STEPS:
			var middle := (outside + first_hit) * 0.5
			_segment_probe.b = local_start.lerp(local_aim, middle)
			if region.shape.collide(Transform2D.IDENTITY, _segment_probe, Transform2D.IDENTITY):
				first_hit = middle
			else:
				outside = middle
	return start.lerp(aim, first_hit)
