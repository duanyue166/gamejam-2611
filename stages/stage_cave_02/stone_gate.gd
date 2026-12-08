extends AnimatableBody2D

signal opened

## Vertical distance the gate rises when opened.
@export_range(1.0, 2048.0, 1.0, "or_greater", "suffix:px") var open_height := 330.0

var _opening := false
var _opened := false

@onready var _shape: CollisionShape2D = $Shape


func open() -> void:
	if _opened:
		return
	if _opening:
		await opened
		return
	_opening = true
	var raised_y := position.y - open_height
	var lift := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	lift.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	lift.tween_property(self, ^"position:y", raised_y, 0.42)
	await lift.finished
	_shape.set_deferred(&"disabled", true)
	# Let the physics step apply the final transform and collision change before draining.
	await get_tree().physics_frame
	_opening = false
	_opened = true
	opened.emit()
