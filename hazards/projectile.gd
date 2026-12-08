class_name Projectile
extends Node2D

var _damage: int
var _is_homing := false
var _destination: Vector2
var _target: Player
var _speed: float
var _remaining_lifetime: float


func _ready() -> void:
	hide()
	set_physics_process(false)


func launch(start: Vector2, destination: Vector2, speed: float, damage: int) -> void:
	_is_homing = false
	_target = null
	_remaining_lifetime = INF
	_begin_launch(start, destination, speed, damage)


func launch_homing(start: Vector2, target: Player, speed: float, damage: int, lifetime: float) -> void:
	_is_homing = true
	_target = target
	_remaining_lifetime = lifetime
	_begin_launch(start, target.get_projectile_target_position(), speed, damage)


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
	if _is_homing:
		if not is_instance_valid(_target) or not _target.is_inside_tree() or _target.is_queued_for_deletion() or _target.health <= 0:
			queue_free()
			return
		_destination = _target.get_projectile_target_position()

	var step_time := minf(delta, _remaining_lifetime)
	var start := global_position
	var next_position := start.move_toward(_destination, _speed * step_time)
	if _is_homing and next_position != start:
		global_rotation = start.angle_to_point(next_position)
	if _check_impact(start, next_position):
		queue_free()
		return
	global_position = next_position
	_remaining_lifetime -= step_time
	if next_position == _destination or _remaining_lifetime <= 0.0:
		queue_free()


func get_flight_velocity() -> Vector2:
	return Vector2.RIGHT.rotated(global_rotation) * _speed


func _on_launch() -> void:
	pass


## Override to apply hit effects along the step. Return true to end the flight.
func _check_impact(_from: Vector2, _to: Vector2) -> bool:
	return false
