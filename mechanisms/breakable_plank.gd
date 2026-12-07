@tool
class_name BreakablePlank
extends StaticBody2D

const PlatformSurface := preload("res://mechanisms/platform_surface.gd")
const WOOD_COLOR := Color(0.52, 0.32, 0.17)
const EDGE_COLOR := Color(0.77, 0.54, 0.30)

## Fraction of the stone's vertical speed retained after breaking this plank.
@export_range(0.0, 1.0, 0.01) var stone_speed_retention := 0.55


func _init() -> void:
	child_entered_tree.connect(_on_child_entered_tree)
	child_exiting_tree.connect(_on_child_exiting_tree)


func shatter() -> void:
	collision_layer = 0
	collision_mask = 0
	hide()
	queue_free()


func _on_child_entered_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		child.draw.connect(PlatformSurface.draw_collision.bind(child, WOOD_COLOR, EDGE_COLOR))
		child.queue_redraw()


func _on_child_exiting_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		child.draw.disconnect(PlatformSurface.draw_collision.bind(child, WOOD_COLOR, EDGE_COLOR))
		child.queue_redraw()
