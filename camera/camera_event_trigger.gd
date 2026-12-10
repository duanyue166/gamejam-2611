@tool
class_name CameraEventTrigger
extends Node2D

## The trigger is active while the player's origin is inside this local rectangle.
@export var region := Rect2(-128, -128, 256, 256):
	set(value):
		region = value
		_sync_debug_editor_shape()
		queue_redraw()
## Applied explicitly by an EventTrigger, independently of the player's position.
@export var manual_only := false
## Higher priority wins for each overridden setting. At equal priority, the last entry wins.
@export var priority := 0
@export_flags("Movement", "Framing", "Zoom", "Boundary", "Transition", "Follow Target") var overrides := (
	CameraProfile.Override.MOVEMENT | CameraProfile.Override.FRAMING | CameraProfile.Override.ZOOM
	| CameraProfile.Override.TRANSITION
)
@export var profile: CameraProfile
## With the Boundary override selected, an empty reference clears the limit.
@export var boundary: CameraBoundary
## With the Movement override selected, Fixed mode moves here. An empty reference holds the current view.
@export var fixed_point: Node2D
## With the Follow Target override selected, an empty reference restores the camera's default target.
@export var follow_target: Node2D


func contains_point(world_position: Vector2) -> bool:
	return not manual_only and region.abs().has_point(to_local(world_position))


func _sync_debug_editor_shape() -> void:
	var collision := get_node_or_null(^"CameraEventShape") as CollisionShape2D
	if collision == null:
		return
	var rect := region.abs()
	var shape := RectangleShape2D.new()
	shape.size = rect.size.max(Vector2.ONE)
	collision.shape = shape
	collision.position = rect.get_center()


func _draw() -> void:
	if Engine.is_editor_hint():
		draw_rect(region.abs(), Color(0.86, 0.32, 0.77, 0.14))
		draw_rect(region.abs(), Color(0.86, 0.32, 0.77), false, 2.0)
