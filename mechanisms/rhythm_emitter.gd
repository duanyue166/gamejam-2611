@tool
class_name RhythmEmitter
extends Node

## Connect this signal to the action that should run on a beat.
signal triggered


## Receive a beat from a RhythmController.
func trigger() -> void:
	triggered.emit()
