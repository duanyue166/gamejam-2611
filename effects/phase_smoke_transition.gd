extends Node2D

const SMOKE_SHADER := preload("res://effects/phase_smoke_transition.gdshader")
const DURATION := 1.0
const COVER_TIME := 0.44

var _bounds: Rect2
var _smoke_material: ShaderMaterial
var _timeline: Tween


func play(area: Area2D, on_covered: Callable) -> bool:
	for child in area.get_children():
		if child is CollisionShape2D and child.shape is RectangleShape2D:
			var bounds: Rect2 = child.shape.get_rect()
			if bounds.has_area():
				_start(child, bounds, area.global_position, on_covered)
				return true
	push_warning("%s: smoke area needs a CollisionShape2D with a RectangleShape2D." % area.get_path())
	return false


func _start(collider: CollisionShape2D, bounds: Rect2, origin: Vector2, on_covered: Callable) -> void:
	global_transform = collider.global_transform
	z_index = 100
	_bounds = bounds
	_smoke_material = ShaderMaterial.new()
	_smoke_material.shader = SMOKE_SHADER
	_smoke_material.set_shader_parameter(&"area_size", bounds.size)
	_smoke_material.set_shader_parameter(&"source_position", to_local(origin))
	material = _smoke_material
	queue_redraw()

	_timeline = create_tween()
	_timeline.tween_method(_set_elapsed, 0.0, COVER_TIME, COVER_TIME)
	_timeline.tween_callback(on_covered)
	_timeline.tween_method(_set_elapsed, COVER_TIME, DURATION, DURATION - COVER_TIME)
	_timeline.tween_callback(queue_free)


func cancel() -> void:
	_timeline.kill()
	hide()
	queue_free()


func _draw() -> void:
	if _bounds.has_area():
		draw_rect(_bounds, Color.WHITE)


func _set_elapsed(elapsed: float) -> void:
	_smoke_material.set_shader_parameter(&"elapsed", elapsed)
