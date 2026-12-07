class_name InteractButton
extends Interactable

## Emitted when the player starts pressing the button.
signal pressed
## Emitted when the required hold duration is reached.
signal finished
## Emitted when the player releases the button or the interaction is interrupted.
signal released

## Whether the button can be activated only once per scene instance.
@export var one_shot: bool = true
## Seconds to hold the interact action. Set to 0 for an immediate press.
@export_range(0.0, 10.0, 0.05, "or_greater", "suffix:s") var hold_duration := 0.0

var _has_finished := false
var _press_tween: Tween

@onready var _handle: Polygon2D = $Handle
@onready var _rest_rotation: float = _handle.rotation_degrees


func interact(_player: Node2D) -> void:
	if not is_interactable():
		return

	_has_finished = true
	if _press_tween != null:
		_press_tween.kill()
	_press_tween = create_tween()
	_press_tween.tween_property(_handle, ^"rotation_degrees", 55.0, 0.15)
	if not one_shot:
		_press_tween.tween_property(_handle, ^"rotation_degrees", _rest_rotation, 0.15)
	finished.emit()


func on_interaction_pressed() -> void:
	pressed.emit()


func on_interaction_released() -> void:
	released.emit()


func get_hold_duration() -> float:
	return hold_duration


func is_interactable() -> bool:
	return super.is_interactable() and (not one_shot or not _has_finished)
