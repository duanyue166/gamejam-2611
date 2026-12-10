@tool
class_name CurvedRope2D
extends Path2D
## Draws a continuous rope along the editable Path2D curve.

const ROPE_TEXTURE := preload("res://assets/场景物件/绳索_无缝.png")
const PATH_BEZIER_HANDLES := preload("res://tools/path_bezier_handles.gd")

## Width of the rope strip in local pixels, including the texture's soft edges.
@export_range(1.0, 128.0, 0.5, "or_greater", "suffix:px") var rope_width := 20.0:
	set(value):
		rope_width = maxf(value, 1.0)
		if _line != null:
			_line.width = rope_width

## Visual offset from the path in local pixels.
@export var rope_offset := Vector2.ZERO:
	set(value):
		rope_offset = value
		if _line != null:
			_line.position = rope_offset

## Give points created with the Path2D add-point tool editable Bezier handles.
@export_tool_button("Generate Bezier Handles", "Curve2D") var generate_bezier_handles := _generate_bezier_handles

var _line: Line2D
var _watched_curve: Curve2D


func _enter_tree() -> void:
	if _line == null:
		_line = Line2D.new()
		_line.name = &"RopeLine"
		_line.width = rope_width
		_line.position = rope_offset
		_line.texture = ROPE_TEXTURE
		_line.texture_mode = Line2D.LINE_TEXTURE_TILE
		_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		_line.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_line.joint_mode = Line2D.LINE_JOINT_ROUND
		add_child(_line, false, Node.INTERNAL_MODE_FRONT)
	_watch_curve()


func _exit_tree() -> void:
	if _watched_curve != null:
		_watched_curve.changed.disconnect(_update_line)
		_watched_curve = null


func _process(_delta: float) -> void:
	# Curve2D emits changed for edits. Path2D doesn't signal when its resource is replaced.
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
	var points := PackedVector2Array()
	if _watched_curve != null and _watched_curve.point_count >= 2:
		for point in _watched_curve.tessellate(6, 2.0):
			if points.is_empty() or not points[-1].is_equal_approx(point):
				points.append(point)
	_line.points = points


func _generate_bezier_handles() -> void:
	PATH_BEZIER_HANDLES.generate(self)
