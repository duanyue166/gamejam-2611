@tool
class_name ArcShape2D
extends ConcavePolygonShape2D
## A circular collision outline for a CollisionShape2D under a StaticBody2D.

## Distance in pixels from the CollisionShape2D origin to the arc.
@export_range(1.0, 4096.0, 0.1, "or_greater", "suffix:px") var radius := 64.0:
	set(value):
		radius = maxf(value, 1.0)
		_rebuild_segments()

## The arc starts here. Zero points right and angles increase clockwise.
@export_range(-360.0, 360.0, 0.1, "or_less", "or_greater", "suffix:°") var start_angle_degrees := -180.0:
	set(value):
		start_angle_degrees = value
		_rebuild_segments()

## The arc runs clockwise to this angle and can cross zero. Equal angles give an empty shape.
## Angles separated by 360 degrees or more give a full circle.
@export_range(-360.0, 360.0, 0.1, "or_less", "or_greater", "suffix:°") var end_angle_degrees := 0.0:
	set(value):
		end_angle_degrees = value
		_rebuild_segments()

## More segments make the collision outline smoother.
@export_range(3, 256, 1) var segment_count := 24:
	set(value):
		segment_count = clampi(value, 3, 256)
		_rebuild_segments()


func _init() -> void:
	_rebuild_segments()


func _validate_property(property: Dictionary) -> void:
	if property.name == &"segments":
		property.usage = PROPERTY_USAGE_NONE


func _rebuild_segments() -> void:
	var angle_difference := end_angle_degrees - start_angle_degrees
	var full_circle := absf(angle_difference) >= 360.0
	var sweep_degrees := 360.0 if full_circle else fposmod(angle_difference, 360.0)
	var arc_segments := PackedVector2Array()
	if sweep_degrees > 0.0:
		var start_angle := deg_to_rad(fposmod(start_angle_degrees, 360.0))
		var angle_step := deg_to_rad(sweep_degrees) / segment_count
		var first_point := _point_on_arc(start_angle)
		var previous_point := first_point
		for index in range(1, segment_count + 1):
			var point := _point_on_arc(start_angle + angle_step * index)
			if full_circle and index == segment_count:
				point = first_point
			if point != previous_point:
				arc_segments.append(previous_point)
				arc_segments.append(point)
			previous_point = point
	segments = arc_segments


func _point_on_arc(angle: float) -> Vector2:
	return Vector2(cos(angle) * radius, sin(angle) * radius)
