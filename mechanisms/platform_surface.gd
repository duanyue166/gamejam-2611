@tool
extends CollisionPolygon2D

const SURFACE_COLOR := Color(0.28, 0.34, 0.41)
const EDGE_COLOR := Color(0.68, 0.76, 0.81)


func _draw() -> void:
	draw_collision(self)


static func draw_collision(collider: Node2D, surface_color := SURFACE_COLOR, edge_color := EDGE_COLOR) -> void:
	if collider is CollisionPolygon2D and not collider.disabled:
		var outline: PackedVector2Array = collider.polygon
		if Geometry2D.triangulate_polygon(outline).is_empty():
			return
		collider.draw_colored_polygon(outline, surface_color)
		outline.append(outline[0])
		collider.draw_polyline(outline, edge_color, 2.0, true)
	elif collider is CollisionShape2D and not collider.disabled and collider.shape != null:
		collider.shape.draw(collider.get_canvas_item(), surface_color)
