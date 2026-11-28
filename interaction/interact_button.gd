class_name InteractButton
extends Interactable

signal activated

@export var one_shot: bool = true

var _has_activated := false
var _press_tween: Tween

@onready var _handle: Polygon2D = $Handle
@onready var _rest_rotation: float = _handle.rotation_degrees


func interact(_player: Node2D) -> void:
	if not is_interactable():
		return

	_has_activated = true
	if _press_tween != null:
		_press_tween.kill()
	_press_tween = create_tween()
	_press_tween.tween_property(_handle, ^"rotation_degrees", 55.0, 0.15)
	if not one_shot:
		_press_tween.tween_property(_handle, ^"rotation_degrees", _rest_rotation, 0.15)
	activated.emit()


func is_interactable() -> bool:
	return super.is_interactable() and (not one_shot or not _has_activated)
