@tool
class_name RoomPhase
extends Node2D

## Emitted once when this phase is finished.
signal phase_finished

## Optional smoke origin. A RectangleShape2D child of this Area2D defines the smoke bounds.
@export var smoke_area: Area2D

var _is_finished := false


## Connect a mechanism's completion signal to this method.
func finished() -> void:
	if Engine.is_editor_hint() or _is_finished:
		return
	_is_finished = true
	phase_finished.emit()
