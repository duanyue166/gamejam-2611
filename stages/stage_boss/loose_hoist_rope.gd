extends RefCounted

const POINT_SPACING := 24.0
const GRAVITY := 4400.0
const DAMPING := 0.98
const SOLVER_PASSES := 6
const TERRAIN_LAYER := 1

var _path: CurvedRope2D
var _points := PackedVector2Array()
var _previous := PackedVector2Array()
var _lengths := PackedFloat32Array()
var _anchor_to_rock: bool
var _rock_bounds: Rect2
var _radius: float


func _init(path: CurvedRope2D, rock_bounds: Rect2, anchor_to_rock: bool) -> void:
	_path = path
	_rock_bounds = rock_bounds
	_anchor_to_rock = anchor_to_rock
	_radius = path.rope_width * 0.5

	var length := path.curve.get_baked_length()
	var sample_count := maxi(1, ceili(length / POINT_SPACING))
	for i in range(sample_count + 1):
		var point := path.to_global(path.curve.sample_baked(length * i / sample_count))
		_points.append(point)
		# A small sideways release lets a vertical rope fold when it reaches the slab.
		var drift := 0.9 + 0.7 * sin(i * 0.7)
		_previous.append(point + Vector2(drift, 0.0))
		if i > 0:
			_lengths.append(_points[i - 1].distance_to(point))


func step(delta: float, space: PhysicsDirectSpaceState2D) -> void:
	var first_free := int(_anchor_to_rock)
	var gravity_step := Vector2.DOWN * GRAVITY * delta * delta
	for i in range(first_free, _points.size()):
		var point := _points[i]
		_points[i] += (point - _previous[i]) * DAMPING + gravity_step
		_previous[i] = point

	var floor_query := PhysicsRayQueryParameters2D.new()
	floor_query.collision_mask = TERRAIN_LAYER
	var floors := PackedFloat32Array()
	floors.resize(_points.size())
	for i in range(first_free, _points.size()):
		var x := _points[i].x
		floor_query.from = Vector2(x, _rock_bounds.position.y - 80.0)
		floor_query.to = Vector2(x, _rock_bounds.end.y + 200.0)
		var hit := space.intersect_ray(floor_query)
		var floor_y: float = floor_query.to.y if hit.is_empty() else hit.position.y
		if x >= _rock_bounds.position.x and x <= _rock_bounds.end.x:
			floor_y = minf(floor_y, _rock_bounds.position.y)
		floors[i] = floor_y - _radius

	for _pass in SOLVER_PASSES:
		for i in _lengths.size():
			var offset := _points[i + 1] - _points[i]
			var stretch := offset - offset.normalized() * _lengths[i]
			if _anchor_to_rock and i == 0:
				_points[i + 1] -= stretch
			else:
				_points[i] += stretch * 0.5
				_points[i + 1] -= stretch * 0.5
		for i in range(first_free, _points.size()):
			_points[i].y = minf(_points[i].y, floors[i])

	var curve := Curve2D.new()
	for point in _points:
		curve.add_point(_path.to_local(point))
	_path.curve = curve
