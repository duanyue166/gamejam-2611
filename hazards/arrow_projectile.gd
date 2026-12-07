class_name ArrowProjectile
extends "res://hazards/projectile.gd"

@export_group("Collision")
## Physics layers the arrow tip can hit. Solid bodies stop the arrow.
@export_flags_2d_physics var collision_mask: int

var _hit_player := false
var _hit_query := PhysicsRayQueryParameters2D.new()


func _on_launch() -> void:
	_hit_player = false
	_hit_query.exclude = []
	_hit_query.hit_from_inside = true


func _check_impact(from: Vector2, to: Vector2) -> bool:
	# Sweep the tip so fast shots still hit thin walls and players.
	_hit_query.collision_mask = collision_mask
	_hit_query.from = from
	_hit_query.to = to
	var space := get_world_2d().direct_space_state
	var hit := space.intersect_ray(_hit_query)
	while not hit.is_empty():
		var player := hit.get("collider") as Player
		if player == null:
			return true
		if _damage > 0 and not _hit_player and not player.is_queued_for_deletion():
			_hit_player = true
			player.take_damage(_damage, from)
			if _is_homing:
				return true

		# A straight arrow can pass through the player and hit a wall in the same step.
		var excluded := _hit_query.exclude
		excluded.append(hit.rid)
		_hit_query.exclude = excluded
		hit = space.intersect_ray(_hit_query)
	return false
