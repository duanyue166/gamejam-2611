class_name PressurePlate
extends Area2D
## Add CollisionShape2D or CollisionPolygon2D children to define the trigger area.

## Emitted when the first body steps onto the plate.
signal pressed
## Emitted when the last body leaves the plate.
signal released

var _pressed := false


func _on_body_overlap_changed(_body: Node2D) -> void:
	# Evaluate after all overlap changes from this physics step, including petrification.
	_update_pressed_state.call_deferred()


func _update_pressed_state() -> void:
	# The overlap list can still contain bodies that have just left the scene tree.
	var plate_occupied := monitoring and get_overlapping_bodies().any(overlaps_body)
	if plate_occupied == _pressed:
		return
	_pressed = plate_occupied
	if _pressed:
		pressed.emit()
	else:
		released.emit()
