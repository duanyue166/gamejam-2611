class_name MovingPlatform
extends AnimatableBody2D

signal arrived

@export var anchor_a: Marker2D
@export var anchor_b: Marker2D
## Maximum travel speed. Easing can make the trip take longer.
@export_range(1.0, 1000.0, 1.0, "or_greater", "suffix:px/s") var move_speed: float = 160.0
## Maps normalized time to distance traveled (0 to 1). Clear it for linear movement.
@export var move_curve: Curve = preload("res://mechanisms/default_platform_move_curve.tres")

var _target_anchor: Node2D
var _move_start: Vector2
var _move_progress := 0.0
var _progress_distance := 0.0
var _arrival_pending := false


func _ready() -> void:
	reset_to_start()


func reset_to_start() -> void:
	_target_anchor = null
	set_physics_process(false)
	if is_instance_valid(anchor_a):
		global_position = anchor_a.global_position
		reset_physics_interpolation()


func move_on() -> void:
	_move_to(anchor_b)


func move_back() -> void:
	_move_to(anchor_a)


func move_to_anchor(anchor: Node2D) -> void:
	_move_to(anchor)


func get_target_anchor() -> Node2D:
	return _target_anchor


func stop_moving() -> void:
	_target_anchor = null
	_arrival_pending = false
	set_physics_process(false)


func _move_to(anchor: Node2D) -> void:
	if not is_instance_valid(anchor) or anchor == _target_anchor:
		return
	_target_anchor = anchor
	_move_start = global_position
	_move_progress = 0.0
	_progress_distance = _move_start.distance_to(anchor.global_position) * _get_curve_peak_slope()
	_arrival_pending = false
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_target_anchor):
		_target_anchor = null
		set_physics_process(false)
		return

	var target_position := _target_anchor.global_position
	var next_target := target_position
	var max_step := move_speed * delta
	var curve_finished := true
	if move_curve != null and move_curve.point_count >= 2 and _progress_distance > 0.0:
		_move_progress = minf(_move_progress + max_step / _progress_distance, 1.0)
		curve_finished = _move_progress >= 1.0
		if not curve_finished:
			var weight := clampf(move_curve.sample_baked(_move_progress), 0.0, 1.0)
			next_target = _move_start.lerp(target_position, weight)

	var next_position := global_position.move_toward(next_target, max_step)
	global_position = next_position
	# A synced body applies the requested position on the next physics tick.
	var requested_arrival := curve_finished and next_position == target_position
	var reached_target := global_position == target_position or (
		_arrival_pending and global_position.is_equal_approx(target_position)
	)
	_arrival_pending = requested_arrival
	if not requested_arrival or not reached_target:
		return

	_target_anchor = null
	set_physics_process(false)
	arrived.emit()


func _get_curve_peak_slope() -> float:
	if move_curve == null or move_curve.point_count < 2:
		return 1.0

	# Lengthen the trip so the steepest part of the curve respects move_speed.
	var segments := move_curve.bake_resolution - 1
	var previous := move_curve.sample_baked(0.0)
	var peak_slope := 1.0
	for index in range(1, segments + 1):
		var weight := move_curve.sample_baked(float(index) / segments)
		peak_slope = maxf(peak_slope, absf(weight - previous) * segments)
		previous = weight
	return peak_slope
