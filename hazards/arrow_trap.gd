@tool
class_name ArrowTrap
extends Node2D

const ARROW_SCENE := preload("res://hazards/arrow_projectile.tscn")

## Local rectangle where each arrow starts. Shown in orange in the editor.
@export var source_region := Rect2(-8, -48, 16, 96):
	set(value):
		source_region = value
		queue_redraw()
## Local rectangle where arrows disappear. Shown in blue in the editor.
@export var target_region := Rect2(312, -48, 16, 96):
	set(value):
		target_region = value
		queue_redraw()

@export_range(1.0, 3000.0, 1.0, "or_greater", "suffix:px/s") var arrow_speed := 600.0
@export_range(1, 32, 1, "or_greater") var arrows_per_blast := 1
## Damage per arrow. Set to zero for a harmless arrow.
@export_range(0, 20, 1, "or_greater") var arrow_damage := 1


## Connect a trigger signal here, such as pressed, activated or body_entered.
func blast(_trigger: Variant = null) -> void:
	if not Engine.is_editor_hint():
		_fire_arrows.call_deferred()


func _fire_arrows() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or arrow_speed <= 0.0 or not is_finite(arrow_speed):
		return

	var source := source_region.abs()
	var target := target_region.abs()
	for _index in range(arrows_per_blast):
		var start := _sample_point(source)
		var entry := _target_entry(start, _sample_point(target), target)
		if start == entry:
			continue
		var arrow := ARROW_SCENE.instantiate() as ArrowProjectile
		add_child(arrow)
		arrow.launch(to_global(start), to_global(entry), arrow_speed, arrow_damage)


func _sample_point(region: Rect2) -> Vector2:
	return Vector2(
		randf_range(region.position.x, region.end.x),
		randf_range(region.position.y, region.end.y),
	)


func _target_entry(start: Vector2, aim: Vector2, target: Rect2) -> Vector2:
	# Aiming inside the rectangle guarantees that crossing both near edges enters it.
	var nearest := start.clamp(target.position, target.end)
	var offset := aim - start
	var fraction := 0.0
	if nearest.x != start.x:
		fraction = (nearest.x - start.x) / offset.x
	if nearest.y != start.y:
		fraction = maxf(fraction, (nearest.y - start.y) / offset.y)
	return start.lerp(aim, fraction)


func _draw() -> void:
	if Engine.is_editor_hint():
		_draw_region(source_region.abs(), Color(1.0, 0.48, 0.18))
		_draw_region(target_region.abs(), Color(0.30, 0.67, 1.0))


func _draw_region(region: Rect2, color: Color) -> void:
	draw_rect(region, Color(color, 0.18))
	draw_rect(region, color, false, 1.0)
