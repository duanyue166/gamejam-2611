@tool
class_name EventAction
extends Resource
## Node paths are relative to the EventTrigger that owns this action.

enum Type { GAME_PAUSE, PLAYER_INPUT, MOVE, CAMERA, DIALOGUE, CUSTOM, WAIT, CALL_METHOD, CUTSCENE, BACKGROUND_PAUSE }
enum CameraOperation { APPLY, RESTORE }

@export var type := Type.WAIT:
	set(value):
		type = value
		notify_property_list_changed()

## Acquire or release this sequence's game, input, or background pause.
@export var paused := true

## Empty targets use the trigger's player, or the body that entered it.
@export_node_path("CharacterBody2D", "MovingPlatform") var target: NodePath
@export_node_path("Node2D") var destination: NodePath
## Optional intermediate destinations, visited in order before Destination.
@export var waypoints: Array[NodePath] = []
## Zero uses the character's normal speed, or the platform's configured speed.
@export_range(0.0, 3000.0, 1.0, "or_greater", "suffix:px/s") var move_speed := 0.0
## For platforms. Empty uses their existing movement curve.
@export var move_curve: Curve
@export var allow_jump := true
@export_range(1.0, 100.0, 1.0, "or_greater", "suffix:px") var arrival_tolerance := 12.0
## Background movements continue alongside subsequent actions. The sequence waits for them before finishing.
@export var wait_for_completion := true
## Movement and custom script timeout. Zero allows unlimited time.
@export_range(0.0, 120.0, 0.5, "or_greater", "suffix:s") var timeout := 15.0

@export var camera_operation := CameraOperation.APPLY:
	set(value):
		camera_operation = value
		notify_property_list_changed()
@export_node_path("CameraEventTrigger") var camera_event: NodePath

@export var dialogue: DialogueData
@export var cutscene: CutsceneData
## A script extending EventSequenceScript, with run(context) and optional cleanup(context).
@export var custom_script: Script
@export_range(0.0, 120.0, 0.05, "or_greater", "suffix:s") var duration := 1.0
## The scene node that receives the method call.
@export_node_path("Node") var method_target: NodePath
## The method is called without arguments, using any declared defaults.
@export var method_name: StringName


func _validate_property(property: Dictionary) -> void:
	var fields: Dictionary = {
		"paused": [Type.GAME_PAUSE, Type.PLAYER_INPUT, Type.BACKGROUND_PAUSE],
		"target": [Type.MOVE], "destination": [Type.MOVE], "waypoints": [Type.MOVE],
		"move_speed": [Type.MOVE], "move_curve": [Type.MOVE], "allow_jump": [Type.MOVE],
		"arrival_tolerance": [Type.MOVE], "wait_for_completion": [Type.MOVE],
		"timeout": [Type.MOVE, Type.CUSTOM], "camera_operation": [Type.CAMERA],
		"camera_event": [Type.CAMERA], "dialogue": [Type.DIALOGUE],
		"cutscene": [Type.CUTSCENE],
		"custom_script": [Type.CUSTOM], "duration": [Type.WAIT],
		"method_target": [Type.CALL_METHOD], "method_name": [Type.CALL_METHOD],
	}
	var field := String(property.name)
	if fields.has(field) and not fields[field].has(type):
		property.usage &= ~PROPERTY_USAGE_EDITOR
	if field == "camera_event" and camera_operation == CameraOperation.RESTORE:
		property.usage &= ~PROPERTY_USAGE_EDITOR


static func can_call_without_arguments(method: Dictionary) -> bool:
	return not (method.flags & METHOD_FLAG_VIRTUAL) and method.args.size() == method.default_args.size()
