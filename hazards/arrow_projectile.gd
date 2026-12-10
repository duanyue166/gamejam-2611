class_name ArrowProjectile
extends "res://hazards/projectile.gd"

@export_group("Collision")
## Physics layers the arrow tip can hit. Solid bodies stop the arrow.
@export_flags_2d_physics var collision_mask: int
@export var breaks_stone := false
@export var damages_knight := false
@export var explosive := false

var _hit_player := false
var _hit_query := PhysicsRayQueryParameters2D.new()


func _on_launch() -> void:
	_hit_player = false
	_hit_query.exclude = []
	_hit_query.hit_from_inside = true
	SFXController.play_event_at(&"arrow_launch", self)


func _check_impact(from: Vector2, to: Vector2) -> bool:
	# Sweep the tip so fast shots still hit thin walls and players.
	_hit_query.collision_mask = collision_mask
	_hit_query.from = from
	_hit_query.to = to
	var space := get_world_2d().direct_space_state
	var hit := space.intersect_ray(_hit_query)
	while not hit.is_empty():
		var body := hit.collider as Node2D
		var player := body as Player
		if breaks_stone and player == null:
			player = Player.from_body(body)
			if player == null:
				player = Player.from_body(body.get_parent() as Node2D)
		if damages_knight and body.has_method(&"take_environment_damage"):
			body.take_environment_damage(_damage, self)
			return true
		if player == null:
			_impact_flash(hit.position)
			return true
		if _damage > 0 and not _hit_player and not player.is_queued_for_deletion():
			_hit_player = true
			if breaks_stone and player.shatter_petrification():
				_impact_flash(hit.position)
				return true
			player.take_damage(_damage, from)
			if _is_homing:
				_impact_flash(hit.position)
				return true

		# A straight arrow can pass through the player and hit a wall in the same step.
		var excluded := _hit_query.exclude
		excluded.append(hit.rid)
		_hit_query.exclude = excluded
		hit = space.intersect_ray(_hit_query)
	return false


func _impact_flash(at: Vector2) -> void:
	if not explosive:
		return
	var flash := Polygon2D.new()
	flash.top_level = true
	flash.polygon = PackedVector2Array([Vector2(-22, 0), Vector2(0, -28), Vector2(22, 0), Vector2(0, 28)])
	flash.color = Color(1.0, 0.73, 0.32)
	get_parent().add_child(flash)
	flash.global_position = at
	var tween := flash.create_tween()
	tween.tween_property(flash, "scale", Vector2(2, 2), 0.16)
	tween.parallel().tween_property(flash, "modulate:a", 0.0, 0.16)
	tween.tween_callback(flash.queue_free)
