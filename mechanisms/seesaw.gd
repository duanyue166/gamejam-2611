@tool
class_name Seesaw
extends Node2D

const PlatformSurface := preload("res://mechanisms/platform_surface.gd")
const WOOD_COLOR := Color(0.49, 0.31, 0.18)
const EDGE_COLOR := Color(0.78, 0.58, 0.36)
const HALF_THICKNESS := 12.0
const BASE_HEIGHT := 118.0
const TIP_CLEARANCE := 16.0
const RESTING_LOAD_RATIO := 0.8
const LANDING_REFERENCE_SPEED := 900.0
const LANDING_DECAY := 9.0
const TIP_SPEED_LIMIT := 205.0
const SETTLE_ANGLE := 0.0001

## Length of the board, measured through its pivot.
@export_range(128.0, 768.0, 8.0, "suffix:px") var beam_length := 480.0:
	set(value):
		beam_length = value
		if is_node_ready():
			_resize_beam()

## Maximum tilt on either side of the pivot.
@export_range(0.0, 28.0, 0.5, "degrees") var max_tilt := 18.0:
	set(value):
		max_tilt = value
		if is_node_ready():
			_resize_support()
## How quickly the board follows a change in rider position.
@export_range(0.5, 12.0, 0.1) var tilt_response := 5.0
## How quickly the empty board levels out.
@export_range(0.5, 12.0, 0.1) var return_response := 3.0
## Extra tilt briefly added by a fast landing. Zero disables the landing response.
@export_range(0.0, 1.0, 0.05) var landing_response := 0.55

var _rider_load := 0.0
var _landing_load := 0.0
var _landing_offset := 0.0

@onready var _beam: AnimatableBody2D = $Beam
@onready var _surface: CollisionPolygon2D = $Beam/Surface
@onready var _support: Polygon2D = $Support


func _ready() -> void:
	_surface.draw.connect(_draw_beam)
	_resize_beam()
	set_physics_process(not Engine.is_editor_hint())


func add_rider_load(contact: Vector2, gravity: Vector2, weight: float, fall_speed: float) -> void:
	var lever := clampf(_beam.to_local(contact).x / (beam_length * 0.5), -1.0, 1.0)
	var load := lever * weight * signf(gravity.dot(global_transform.y))
	_rider_load += load
	_landing_load += load * clampf(fall_speed / LANDING_REFERENCE_SPEED, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	# Riders report their floor contact before the board moves this tick.
	_landing_offset = clampf(_landing_offset + _landing_load * landing_response, -1.0, 1.0)
	var target_load := clampf(_rider_load * RESTING_LOAD_RATIO + _landing_offset, -1.0, 1.0)
	var target := deg_to_rad(max_tilt) * target_load
	var response := return_response if is_zero_approx(_rider_load) else tilt_response
	var angle := _beam.rotation
	var eased_angle := lerpf(angle, target, 1.0 - exp(-response * delta))
	# Limit the end of a long beam to the same speed as the end of a short one.
	var max_step := TIP_SPEED_LIMIT * delta / (beam_length * 0.5)
	var next_angle := move_toward(angle, eased_angle, max_step)
	_beam.rotation = target if absf(next_angle - target) < SETTLE_ANGLE else next_angle
	_landing_offset *= exp(-LANDING_DECAY * delta)
	_rider_load = 0.0
	_landing_load = 0.0


func _resize_beam() -> void:
	var half_length := beam_length * 0.5
	_surface.polygon = PackedVector2Array([
		Vector2(-half_length, -HALF_THICKNESS),
		Vector2(half_length, -HALF_THICKNESS),
		Vector2(half_length, HALF_THICKNESS),
		Vector2(-half_length, HALF_THICKNESS),
	])
	_surface.queue_redraw()
	_resize_support()


func _resize_support() -> void:
	var angle := deg_to_rad(max_tilt)
	var lowest_tip := beam_length * 0.5 * sin(angle) + HALF_THICKNESS * cos(angle)
	_support.scale.y = maxf(1.0, (lowest_tip + TIP_CLEARANCE) / BASE_HEIGHT)


func _draw_beam() -> void:
	PlatformSurface.draw_collision(_surface, WOOD_COLOR, EDGE_COLOR)
	for tip in [-1.0, 1.0]:
		var band_x: float = tip * (beam_length * 0.5 - 24.0)
		_surface.draw_rect(Rect2(band_x - 5.0, -HALF_THICKNESS + 2.0, 10.0, 20.0), Color(0.30, 0.25, 0.22))
