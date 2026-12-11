extends Node2D

signal drop_finished

const Boulder := preload("res://stages/stage_altar/boulder.gd")
const CuttableRope := preload("res://stages/stage_altar/rope.gd")
const LooseRope := preload("res://stages/stage_boss/loose_hoist_rope.gd")
const ROPE_SETTLE_TIME := 1.35

var _loose_ropes: Array[LooseRope] = []
var _settle_time_left := 0.0

@export_range(0.1, 10.0, 0.05, "or_greater", "suffix:s") var reset_delay := 2.75

@onready var _rock: Boulder = $StoneGate
@onready var _up: CurvedRope2D = $Ropes/Up
@onready var _up_left: CurvedRope2D = $Ropes/UpLeft
@onready var _tie: CuttableRope = $Ropes/UpLeft/Tie
@onready var _deco: Node2D = $Deco
@onready var _rock_shape: CollisionShape2D = $StoneGate/CollisionShape2D
@onready var _reset_timer: Timer = $ResetTimer
@onready var _rock_rest := _rock.position
@onready var _up_rest := _up.position
@onready var _up_left_rest := _up_left.position
@onready var _deco_rest := _deco.position
@onready var _up_curve := _up.curve
@onready var _up_left_curve := _up_left.curve
@onready var _up_left_direction := _up_left.curve.get_point_position(1).direction_to(
	_up_left.curve.get_point_position(0)
)


func _ready() -> void:
	_tie.cut.connect(_on_rope_cut)
	_reset_timer.timeout.connect(_reset)
	set_physics_process(false)


func _on_rope_cut() -> void:
	if not _rock.is_armed():
		return
	_tie.set_deferred(&"monitorable", false)
	_rock.fall()
	set_physics_process(true)


func wait_for_drop() -> void:
	if is_physics_processing():
		await drop_finished


func _physics_process(delta: float) -> void:
	if not _loose_ropes.is_empty():
		for rope in _loose_ropes:
			rope.step(delta, get_world_2d().direct_space_state)
		_settle_time_left -= delta
		if _settle_time_left <= 0.0:
			_loose_ropes.clear()
			set_physics_process(false)
			_reset_timer.start(maxf(reset_delay - ROPE_SETTLE_TIME, 0.001))
			drop_finished.emit()
		return

	# This runs after the rock's physics step, including the final step at impact.
	_sync_ropes()
	if not _rock.is_physics_processing():
		var rock_bounds := _rock_shape.global_transform * _rock_shape.shape.get_rect()
		_loose_ropes.append(LooseRope.new(_up, rock_bounds, true))
		_loose_ropes.append(LooseRope.new(_up_left, rock_bounds, false))
		_settle_time_left = ROPE_SETTLE_TIME


func _sync_ropes() -> void:
	var drop: Vector2 = _rock.position - _rock_rest
	var distance := drop.length()
	_up.position = _up_rest + drop
	_up_left.position = _up_left_rest + _up_left_direction * distance
	_deco.position = _deco_rest + drop


func _reset() -> void:
	_rock.reset()
	_up.curve = _up_curve
	_up_left.curve = _up_left_curve
	_sync_ropes()
	reset_physics_interpolation()
	_tie.set_deferred(&"monitorable", true)
