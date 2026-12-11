class_name InteractButton
extends Interactable

const ACTIVE_ROTATION := 55.0
const HANDLE_TRAVEL_TIME := 0.15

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
var _handle_tween: Tween
var _hold_start_rotation := 0.0

@onready var _handle: Sprite2D = $Visual/Handle
@onready var _rest_rotation: float = _handle.rotation_degrees


func interact(_player: Node2D) -> void:
	if not is_interactable():
		return

	_has_finished = true
	if hold_duration > 0.0:
		_handle.rotation_degrees = ACTIVE_ROTATION
	else:
		_animate_handle(ACTIVE_ROTATION)
		if not one_shot:
			_handle_tween.tween_property(_handle, ^"rotation_degrees", _rest_rotation, HANDLE_TRAVEL_TIME)
	finished.emit()


func on_interaction_pressed() -> void:
	if hold_duration > 0.0:
		if _handle_tween != null:
			_handle_tween.kill()
		_hold_start_rotation = _handle.rotation_degrees
	pressed.emit()


func on_interaction_progress(progress: float) -> void:
	_handle.rotation_degrees = lerpf(_hold_start_rotation, ACTIVE_ROTATION, progress)


func on_interaction_released() -> void:
	if hold_duration > 0.0 and (not _has_finished or not one_shot):
		_animate_handle(_rest_rotation)
	released.emit()


func get_hold_duration() -> float:
	return hold_duration


func is_interactable() -> bool:
	return super.is_interactable() and (not one_shot or not _has_finished)


func _animate_handle(target_rotation: float) -> void:
	if _handle_tween != null:
		_handle_tween.kill()
	_handle_tween = create_tween()
	_handle_tween.tween_property(_handle, ^"rotation_degrees", target_rotation, HANDLE_TRAVEL_TIME)
