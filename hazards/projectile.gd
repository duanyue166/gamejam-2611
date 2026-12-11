class_name Projectile
extends Node2D

var _damage: int
var _is_homing := false
var _destination: Vector2
var _speed: float
var _remaining_lifetime: float
var _sight_range: float
var _sight_collision_mask: int


func _ready() -> void:
	hide()
	set_physics_process(false)


func launch(start: Vector2, destination: Vector2, speed: float, damage: int) -> void:
	_is_homing = false
	_remaining_lifetime = INF
	_begin_launch(start, destination, speed, damage)


func launch_homing(
	start: Vector2,
	aim_point: Vector2,
	speed: float,
	damage: int,
	lifetime: float,
	sight_range: float,
	sight_collision_mask: int
) -> void:
	_is_homing = true
	_remaining_lifetime = lifetime
	_sight_range = sight_range
	_sight_collision_mask = sight_collision_mask
	_begin_launch(start, aim_point, speed, damage)


## Shared by the launcher at spawn and homing projectiles during flight.
static func find_visible_player(
	observer: Node2D, start: Vector2, sight_range: float, sight_collision_mask: int
) -> Player:
	if not is_finite(sight_range) or sight_range <= 0.0:
		return null
	var player := observer.get_tree().get_first_node_in_group(&"player") as Player
	if player == null or player.is_queued_for_deletion() or player.health <= 0:
		return null

	var target := player.get_projectile_target_position()
	if start.distance_squared_to(target) > sight_range * sight_range:
		return null
	var sight_ray := PhysicsRayQueryParameters2D.create(start, target, sight_collision_mask)
	sight_ray.hit_from_inside = true
	var space := observer.get_world_2d().direct_space_state
	var hit := space.intersect_ray(sight_ray)
	while not hit.is_empty():
		var body := hit.get("collider") as Node2D
		# The target's stone form also has a child physics body for its platform.
		if body == null or (Player.from_body(body) != player and Player.from_body(body.get_parent() as Node2D) != player):
			return null
		var excluded := sight_ray.exclude
		excluded.append(hit.rid)
		sight_ray.exclude = excluded
		hit = space.intersect_ray(sight_ray)
	return player


func _begin_launch(start: Vector2, destination: Vector2, speed: float, damage: int) -> void:
	_destination = destination
	_speed = speed
	_damage = damage
	top_level = true
	global_position = start
	global_rotation = start.angle_to_point(destination)
	reset_physics_interpolation()
	_on_launch()
	show()
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	var start := global_position
	var target: Player
	if _is_homing:
		target = find_visible_player(self, start, _sight_range, _sight_collision_mask)
		if target != null:
			_destination = target.get_projectile_target_position()

	var step_time := minf(delta, _remaining_lifetime)
	var has_destination := not _is_homing or target != null
	var next_position := start + get_flight_velocity() * step_time
	if has_destination:
		next_position = start.move_toward(_destination, _speed * step_time)
	if target != null and next_position != start:
		global_rotation = start.angle_to_point(next_position)
	if _check_impact(start, next_position):
		queue_free()
		return
	global_position = next_position
	_remaining_lifetime -= step_time
	if (has_destination and next_position == _destination) or _remaining_lifetime <= 0.0:
		queue_free()


func get_flight_velocity() -> Vector2:
	return Vector2.RIGHT.rotated(global_rotation) * _speed


func _on_launch() -> void:
	pass


## Override to apply hit effects along the step. Return true to end the flight.
func _check_impact(_from: Vector2, _to: Vector2) -> bool:
	return false
