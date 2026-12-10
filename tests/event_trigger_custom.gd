extends EventSequenceScript
## A temporary stage effect with guaranteed restoration, including cancellation.

var _lamp: Polygon2D
var _previous_color: Color


func run(context: EventSequenceContext) -> void:
	_lamp = context.resolve(^"../Beacon") as Polygon2D
	if _lamp == null:
		return
	_previous_color = _lamp.color
	_lamp.color = Color(1.0, 0.8, 0.25)
	await context.wait(0.75)


func cleanup(_context: EventSequenceContext) -> void:
	if is_instance_valid(_lamp):
		_lamp.color = _previous_color
