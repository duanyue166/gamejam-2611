@tool
class_name CurvedThorns2D
extends Path2D
## Draws a continuous thorn vine and a matching hazard along the editable curve.

const THORNS_TEXTURE := preload("res://assets/场景物件/荆棘.png")
const PATH_BEZIER_HANDLES := preload("res://tools/path_bezier_handles.gd")

## Width of the textured strip in local pixels.
@export_range(1.0, 128.0, 0.5, "or_greater", "suffix:px") var thorn_width := 45.0:
	set(value):
		thorn_width = maxf(value, 1.0)
		if _line != null:
			_line.width = thorn_width
		_queue_collision_rebuild()

## Fraction of the visual width covered by the hazard collision.
@export_range(0.1, 1.0, 0.05) var collision_width_ratio := 0.75:
	set(value):
		collision_width_ratio = clampf(value, 0.1, 1.0)
		_queue_collision_rebuild()

## Return the player to the active checkpoint when these thorns deal damage.
@export var return_to_checkpoint_on_hit := false:
	set(value):
		return_to_checkpoint_on_hit = value
		if _hazard != null:
			_hazard.return_to_checkpoint_on_hit = value

## Give points created with the Path2D add-point tool editable Bezier handles.
@export_tool_button("Generate Bezier Handles", "Curve2D") var generate_bezier_handles := _generate_bezier_handles

var _line: Line2D
var _hazard: ThornsHazard
var _watched_curve: Curve2D
var _collision_rebuild_pending := false


func _enter_tree() -> void:
	if curve == null:
		curve = Curve2D.new()
		curve.resource_local_to_scene = true
		curve.add_point(Vector2.ZERO, Vector2.ZERO, Vector2(140, 110))
		curve.add_point(Vector2(480, 0), Vector2(-140, 110))

	if _line == null:
		_line = Line2D.new()
		_line.name = &"ThornsLine"
		_line.width = thorn_width
		_line.texture = THORNS_TEXTURE
		_line.texture_mode = Line2D.LINE_TEXTURE_TILE
		_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		_line.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_line.joint_mode = Line2D.LINE_JOINT_ROUND
		add_child(_line, false, Node.INTERNAL_MODE_FRONT)

	# Keep the editor viewport clear for Path2D's Bezier handles. The generated
	# collision shapes are only needed when running the scene.
	if _hazard == null and not Engine.is_editor_hint():
		_hazard = ThornsHazard.new()
		_hazard.name = &"ThornsHazard"
		_hazard.collision_layer = 4
		_hazard.collision_mask = 0
		_hazard.monitoring = false
		_hazard.return_to_checkpoint_on_hit = return_to_checkpoint_on_hit
		add_child(_hazard, false, Node.INTERNAL_MODE_FRONT)
	_watch_curve()


func _exit_tree() -> void:
	if _watched_curve != null:
		_watched_curve.changed.disconnect(_update_line)
		_watched_curve = null


func _process(_delta: float) -> void:
	# Path2D does not signal when its Curve2D resource is replaced.
	if curve != _watched_curve:
		_watch_curve()


func _watch_curve() -> void:
	if _watched_curve != null:
		_watched_curve.changed.disconnect(_update_line)
	_watched_curve = curve
	if _watched_curve != null:
		_watched_curve.changed.connect(_update_line)
	_update_line()


func _update_line() -> void:
	var points := _curve_points(6, 2.0)
	_line.width = thorn_width
	_line.closed = points.size() > 2 and points[0].is_equal_approx(points[-1])
	if _line.closed:
		points.resize(points.size() - 1)
	_line.points = points
	_queue_collision_rebuild()


func _queue_collision_rebuild() -> void:
	if _hazard != null and is_inside_tree() and not _collision_rebuild_pending:
		_collision_rebuild_pending = true
		_update_collision.call_deferred()


func _update_collision() -> void:
	_collision_rebuild_pending = false
	if is_inside_tree():
		_rebuild_collision(_curve_points(5, 8.0))


func _curve_points(max_stages: int, tolerance_degrees: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	if curve != null and curve.point_count >= 2:
		for point in curve.tessellate(max_stages, tolerance_degrees):
			if points.is_empty() or not points[-1].is_equal_approx(point):
				points.append(point)
	return points


func _rebuild_collision(points: PackedVector2Array) -> void:
	for child in _hazard.get_children(true):
		child.free()
	if points.size() < 2:
		return

	# Individual strips and rounded joins support overlapping curves without
	# creating a self-intersecting collision polygon or filling the coil's gaps.
	var collision_width := thorn_width * collision_width_ratio
	for i in range(points.size() - 1):
		var start := points[i]
		var end := points[i + 1]
		var strip := RectangleShape2D.new()
		strip.size = Vector2(start.distance_to(end), collision_width)
		_add_collision_shape(strip, (start + end) * 0.5, (end - start).angle())

	var joint := CircleShape2D.new()
	joint.radius = collision_width * 0.5
	for i in range(1, points.size() - 1):
		_add_collision_shape(joint, points[i])
	if points.size() > 2 and points[0].is_equal_approx(points[-1]):
		_add_collision_shape(joint, points[0])


func _add_collision_shape(shape: Shape2D, center: Vector2, angle := 0.0) -> void:
	var collider := CollisionShape2D.new()
	collider.shape = shape
	collider.position = center
	collider.rotation = angle
	_hazard.add_child(collider, false, Node.INTERNAL_MODE_FRONT)


func _generate_bezier_handles() -> void:
	PATH_BEZIER_HANDLES.generate(self)
