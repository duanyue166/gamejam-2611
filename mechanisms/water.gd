@tool
class_name WaterVolume
extends Area2D

const COLLISION_LAYER := 1 << 6
const CURVE_HALF_STEPS := 32
const WATER_COLOR := Color(0.12, 0.44, 0.68, 0.55)
const EDGE_COLOR := Color(0.53, 0.84, 0.96, 0.9)

@export_range(0.0, 1.0, 0.01) var move_speed_multiplier := 0.5
@export_range(0.0, 1.0, 0.01) var jump_speed_multiplier := 0.55
@export_range(1.0, 500.0, 1.0, "or_greater", "suffix:px/s") var sink_speed := 100.0

## The vertical speed of the surface while a mechanism moves this volume.
var surface_velocity_y := 0.0


func _ready() -> void:
	child_entered_tree.connect(_on_child_entered)
	child_exiting_tree.connect(_on_child_exiting)
	for child in get_children():
		_on_child_entered(child)


func _get_configuration_warnings() -> PackedStringArray:
	# Area2D already warns when it has no collision children.
	if get_shape_owners().is_empty():
		return []
	for owner_id in get_shape_owners():
		if shape_owner_get_shape_count(owner_id) > 0 and _is_filled_shape(shape_owner_get_owner(owner_id)):
			return []
	return ["Water needs an enabled CollisionShape2D with a filled shape, or a CollisionPolygon2D in Solids mode."]


func has_filled_shape(shape_index: int) -> bool:
	return _is_filled_shape(shape_owner_get_owner(shape_find_owner(shape_index)))


func fully_contains(body_shape: CollisionShape2D) -> bool:
	var body_outline := _shape_outline(body_shape.shape)
	if body_outline.size() < 3:
		return false
	return is_zero_approx(_uncovered_area(body_outline, body_shape.global_transform, [self]))


static func submerged_fraction(hull: RectangleShape2D, hull_transform: Transform2D, waters: Array[WaterVolume]) -> float:
	if waters.is_empty():
		return 0.0
	var body_area := hull.size.x * hull.size.y
	var dry_area := _uncovered_area(_shape_outline(hull), hull_transform, waters)
	return clampf(1.0 - dry_area / body_area, 0.0, 1.0)


static func _uncovered_area(body_outline: PackedVector2Array, body_transform: Transform2D, waters: Array[WaterVolume]) -> float:
	var to_body := body_transform.affine_inverse()
	var uncovered: Array[PackedVector2Array] = [body_outline]
	for water in waters:
		for owner_id in water.get_shape_owners():
			var child := water.shape_owner_get_owner(owner_id) as Node2D
			if water.shape_owner_get_shape_count(owner_id) == 0 or not _is_filled_shape(child):
				continue
			var water_outline := to_body * child.global_transform * _child_outline(child)
			var next_uncovered: Array[PackedVector2Array] = []
			for outline in uncovered:
				# Clip holes as well so overlapping colliders count each area once.
				var is_cutout := Geometry2D.is_polygon_clockwise(outline)
				for piece in Geometry2D.clip_polygons(outline, water_outline):
					if is_cutout:
						piece.reverse()
					next_uncovered.append(piece)
			if next_uncovered.is_empty():
				return 0.0
			uncovered = next_uncovered

	var uncovered_area := 0.0
	for outline in uncovered:
		for index in range(1, outline.size() - 1):
			uncovered_area += (outline[index] - outline[0]).cross(outline[index + 1] - outline[0])
	return uncovered_area * 0.5


func _on_child_entered(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		var collider := child as Node2D
		# Draw in the collider's local space and refresh when its shape changes.
		collider.draw.connect(_draw_shape.bind(collider))
		collider.queue_redraw()
		update_configuration_warnings()


func _on_child_exiting(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		var collider := child as Node2D
		collider.draw.disconnect(_draw_shape.bind(collider))
		collider.queue_redraw()
		update_configuration_warnings.call_deferred()


func _draw_shape(child: Node2D) -> void:
	#update_configuration_warnings()
	#if not _is_filled_shape(child):
		#return
	#var outline := _child_outline(child)
	#if Geometry2D.triangulate_polygon(outline).is_empty():
		#return
	#child.draw_colored_polygon(outline, WATER_COLOR)
	#outline.append(outline[0])
	#child.draw_polyline(outline, EDGE_COLOR, 2.0, true)
	pass


static func _is_filled_shape(child: Object) -> bool:
	if child is CollisionPolygon2D:
		return not child.disabled and child.build_mode == CollisionPolygon2D.BUILD_SOLIDS and child.polygon.size() >= 3
	if child is CollisionShape2D:
		var shape: Shape2D = child.shape
		return not child.disabled and (shape is RectangleShape2D or shape is CircleShape2D
			or shape is CapsuleShape2D or (shape is ConvexPolygonShape2D and shape.points.size() >= 3))
	return false


static func _child_outline(child: Node2D) -> PackedVector2Array:
	var polygon := child as CollisionPolygon2D
	if polygon != null:
		return polygon.polygon
	return _shape_outline((child as CollisionShape2D).shape)


static func _shape_outline(shape: Shape2D) -> PackedVector2Array:
	if shape is RectangleShape2D:
		var half_size: Vector2 = shape.size * 0.5
		return PackedVector2Array([-half_size, Vector2(half_size.x, -half_size.y),
			half_size, Vector2(-half_size.x, half_size.y)])
	if shape is CircleShape2D:
		return _rounded_outline(shape.radius)
	if shape is CapsuleShape2D:
		return _rounded_outline(shape.radius, shape.height * 0.5 - shape.radius)
	if shape is ConvexPolygonShape2D:
		var points: PackedVector2Array = shape.points
		if Geometry2D.is_polygon_clockwise(points):
			points.reverse()
		return points
	return []


static func _rounded_outline(radius: float, half_segment := 0.0) -> PackedVector2Array:
	var points := PackedVector2Array()
	var point_count := CURVE_HALF_STEPS if half_segment == 0.0 else CURVE_HALF_STEPS + 1
	for half in 2:
		var center := Vector2(0.0, half_segment * (1.0 - 2.0 * half))
		for index in point_count:
			var angle := PI * (half + float(index) / CURVE_HALF_STEPS)
			points.append(center + Vector2.from_angle(angle) * radius)
	return points
