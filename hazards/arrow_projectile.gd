class_name ArrowProjectile
extends Node2D

const PLAYER_COLLISION_MASK := 1 << 3

var _destination: Vector2
var _speed: float
var _damage: int
var _hit_player := false
var _hit_query := PhysicsRayQueryParameters2D.new()


func launch(start: Vector2, destination: Vector2, speed: float, damage: int) -> void:
	global_position = start
	global_rotation = start.angle_to_point(destination)
	reset_physics_interpolation()
	_destination = destination
	_speed = speed
	_damage = damage
	_hit_query.collision_mask = PLAYER_COLLISION_MASK
	_hit_query.hit_from_inside = true


func _physics_process(delta: float) -> void:
	var next_position := global_position.move_toward(_destination, _speed * delta)
	if _damage > 0 and not _hit_player:
		_check_hit(next_position)
	global_position = next_position
	if next_position == _destination:
		queue_free()


func _check_hit(next_position: Vector2) -> void:
	# Sweep the tip each step so an arrow can hit even when it crosses the player in one tick.
	_hit_query.from = global_position
	_hit_query.to = next_position
	var hit := get_world_2d().direct_space_state.intersect_ray(_hit_query)
	var player := hit.get("collider") as Player
	if player != null and not player.is_queued_for_deletion():
		_hit_player = true
		player.take_damage(_damage, global_position)
