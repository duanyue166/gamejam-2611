class_name CableCar
extends Node2D
## Add a Path2D for the route and an AnimatableBody2D for the moving platform.
## Put the platform's collision and visuals on the body.

enum TravelMode { ONE_WAY, PING_PONG }

signal started
signal stopped
## True at the end of the path, false at the beginning.
signal arrived(at_end: bool)

const SPEED_MULTIPLIER_DATA := "缆车速度"

## The route to follow. Uses the first direct Path2D child when left empty.
@export var path: Path2D
## The direct child to move. Uses the first AnimatableBody2D child when left empty.
@export var platform: AnimatableBody2D
## Uses the nearest ancestor's TileMapLayer1x when left empty.
@export var speed_map: TileMapLayer
## Speed in Path2D-local pixels per second.
@export_range(1.0, 1000.0, 1.0, "or_greater", "suffix:px/s") var move_speed: float = 160.0
## Starts traveling as soon as the scene is ready.
@export var auto_start: bool = false
## Controls whether the car stops or turns around at an endpoint.
@export var travel_mode: TravelMode = TravelMode.ONE_WAY
## The position to project onto the route when restarting from a checkpoint.
@export var checkpoint_restart_point: Marker2D

var _distance: float = 0.0
var _toward_end: bool = true
var _default_speed_map: TileMapLayer
var _route: Path2D
var _platform: AnimatableBody2D


func _ready() -> void:
	set_physics_process(false)
	_default_speed_map = _find_default_speed_map()
	reset()
	if auto_start:
		start()


## Starts or resumes moving toward the currently selected endpoint.
func start() -> void:
	if not is_node_ready() or is_running() or move_speed <= 0.0:
		return
	_bind_platform()
	_route = _find_path()
	var curve := _get_curve()
	if curve == null or _platform == null:
		return
	var length := curve.get_baked_length()
	if is_zero_approx(length):
		return
	_distance = clampf(_distance, 0.0, length)
	_apply_position(curve)
	if _distance == (length if _toward_end else 0.0):
		return
	set_physics_process(true)
	started.emit()


## Stops in place, keeping the current direction for start().
func stop() -> void:
	if not is_running():
		return
	set_physics_process(false)
	stopped.emit()


## Returns to the path's first point and stops.
func reset() -> void:
	_distance = 0.0
	_toward_end = true
	_bind_platform()
	_route = _find_path()
	var curve := _get_curve()
	if _platform != null and curve != null and curve.point_count > 0:
		_apply_position(curve)
		_platform.reset_physics_interpolation()
	stop()


## Repositions the car on the route and continues toward its end.
func restart_from_checkpoint() -> void:
	if not is_node_ready() or not is_instance_valid(checkpoint_restart_point):
		return
	_bind_platform()
	_route = _find_path()
	var curve := _get_curve()
	if _platform == null or curve == null or is_zero_approx(curve.get_baked_length()):
		return
	_distance = curve.get_closest_offset(_route.to_local(checkpoint_restart_point.global_position))
	_toward_end = true
	_apply_position(curve)
	_platform.reset_physics_interpolation()
	start()


## Starts or redirects the car toward the first point.
func move_to_start() -> void:
	_toward_end = false
	start()


## Starts or redirects the car toward the last point.
func move_to_end() -> void:
	_toward_end = true
	start()


func is_running() -> bool:
	return is_node_ready() and is_physics_processing()


func get_progress_ratio() -> float:
	var curve := _get_curve()
	if curve == null:
		return 0.0
	var length := curve.get_baked_length()
	if is_zero_approx(length):
		return 0.0
	return clampf(_distance / length, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	var curve := _get_curve()
	if (curve == null or move_speed <= 0.0
			or not is_instance_valid(_platform) or _platform.get_parent() != self):
		stop()
		return
	var length := curve.get_baked_length()
	if is_zero_approx(length):
		stop()
		return

	var target := length if _toward_end else 0.0
	var speed := move_speed * _get_speed_multiplier(_platform.global_position)
	_distance = move_toward(clampf(_distance, 0.0, length), target, speed * delta)
	_apply_position(curve)
	if _distance != target:
		return

	var at_end := _toward_end
	if travel_mode == TravelMode.PING_PONG:
		_toward_end = not _toward_end
	else:
		stop()
	arrived.emit(at_end)


func _get_curve() -> Curve2D:
	if not is_instance_valid(_route) or not _route.is_inside_tree():
		return null
	if is_instance_valid(_platform) and _platform.is_ancestor_of(_route):
		return null
	return _route.curve


func _apply_position(curve: Curve2D) -> void:
	_platform.global_position = _route.to_global(curve.sample_baked(_distance))


func _find_default_speed_map() -> TileMapLayer:
	var ancestor := get_parent()
	while ancestor != null:
		var layer := ancestor.get_node_or_null(^"TileMapLayer1x") as TileMapLayer
		if layer != null:
			return layer
		ancestor = ancestor.get_parent()
	return null


func _get_speed_multiplier(world_position: Vector2) -> float:
	var layer := speed_map if is_instance_valid(speed_map) else _default_speed_map
	if not is_instance_valid(layer) or not layer.is_inside_tree() or layer.tile_set == null:
		return 1.0
	var cell := layer.local_to_map(layer.to_local(world_position))
	var tile_data := layer.get_cell_tile_data(cell)
	if tile_data == null or not tile_data.has_custom_data(SPEED_MULTIPLIER_DATA):
		return 1.0
	var multiplier: Variant = tile_data.get_custom_data(SPEED_MULTIPLIER_DATA)
	if multiplier is float and is_finite(multiplier) and multiplier > 0.0:
		return multiplier
	return 1.0


func _find_path() -> Path2D:
	if is_instance_valid(path):
		return path
	for child in get_children():
		if child is Path2D:
			return child
	return null


func _bind_platform() -> void:
	_platform = _find_platform()
	if _platform != null:
		# Keep its transform current when assigning the sampled position in a physics tick.
		_platform.sync_to_physics = false


func _find_platform() -> AnimatableBody2D:
	if is_instance_valid(platform):
		return platform if platform.get_parent() == self else null
	for child in get_children():
		if child is AnimatableBody2D:
			return child
	return null
