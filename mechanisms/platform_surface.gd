@tool
extends CollisionPolygon2D

const SURFACE_COLOR := Color(0.28, 0.34, 0.41)
const EDGE_COLOR := Color(0.68, 0.76, 0.81)


func _draw() -> void:
	draw_collision(self)


static func get_collision_rect(collider: Node, include_disabled := false) -> Rect2:
	if collider is CollisionShape2D and (include_disabled or not collider.disabled) and collider.shape != null:
		return collider.shape.get_rect()
	if collider is CollisionPolygon2D and (include_disabled or not collider.disabled) and collider.polygon.size() >= 3:
		var bounds := Rect2(collider.polygon[0], Vector2.ZERO)
		for point: Vector2 in collider.polygon:
			bounds = bounds.expand(point)
		return bounds
	return Rect2()


static func draw_collision(collider: Node2D, surface_color := SURFACE_COLOR, edge_color := EDGE_COLOR, draw_on: Node2D = null) -> void:
	var canvas := collider if draw_on == null else draw_on
	if draw_on != null:
		canvas.draw_set_transform_matrix(collider.transform)
	if collider is CollisionPolygon2D and not collider.disabled:
		var outline: PackedVector2Array = collider.polygon
		if Geometry2D.triangulate_polygon(outline).is_empty():
			return
		canvas.draw_colored_polygon(outline, surface_color)
		outline.append(outline[0])
		canvas.draw_polyline(outline, edge_color, 2.0, true)
	elif collider is CollisionShape2D and not collider.disabled and collider.shape != null:
		collider.shape.draw(canvas.get_canvas_item(), surface_color)
