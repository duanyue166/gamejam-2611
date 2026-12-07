@tool
class_name CameraBoundary
extends Node2D

## Local rectangle. Its axis-aligned world rectangle confines the entire view.
@export var bounds := Rect2(-960, -540, 1920, 1080):
	set(value):
		bounds = value
		queue_redraw()


func get_world_bounds() -> Rect2:
	var rect := bounds.abs()
	return global_transform * rect if rect.has_area() else Rect2()


func _draw() -> void:
	if Engine.is_editor_hint():
		draw_rect(bounds.abs(), Color(0.25, 0.65, 1.0, 0.10))
		draw_rect(bounds.abs(), Color(0.25, 0.65, 1.0), false, 2.0)
