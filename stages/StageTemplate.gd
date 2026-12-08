class_name StageTemplate
extends Node2D

signal checkpoint_returned

const DEFAULT_SPAWN := &"default"

@export_group("Camera")
@export var camera_profile: CameraProfile
@export var camera_boundary: CameraBoundary
@export var camera_fixed_point: Node2D
@export var camera_debug_overlay := false
@export_storage var camera_event_overrides: Dictionary[NodePath, Dictionary] = {}

@export_group("Audio")
## Music for this stage. An empty stream fades out the previous stage's music.
@export var bgm: AudioStream


func _ready() -> void:
	for node in find_children("*", "Node", true, false):
		if node is AutoResetSupport:
			node.connect_checkpoint_return(checkpoint_returned)


func notify_checkpoint_returned(checkpoint: CheckpointTrigger) -> void:
	if is_instance_valid(checkpoint) and is_ancestor_of(checkpoint):
		checkpoint.checkpoint_returned.emit()
	checkpoint_returned.emit()


# Also used by the Inspector on off-tree stages with non-tool scripts.
static func collect_spawn_points(stage: Node) -> Dictionary[StringName, Marker2D]:
	var points: Dictionary[StringName, Marker2D] = {}
	var default_marker := stage.get_node_or_null(^"SpawnPoint") as Marker2D
	if default_marker != null:
		points[DEFAULT_SPAWN] = default_marker

	var container := stage.get_node_or_null(^"SpawnPoints")
	if container != null:
		for child in container.get_children():
			if child is Marker2D and not points.has(child.name):
				points[child.name] = child
	return points


func get_spawn_point(id: StringName) -> Marker2D:
	return collect_spawn_points(self).get(id)


func get_gates() -> Array[StageExit]:
	var gates: Array[StageExit] = []
	for area in find_children("*", "Area2D", true, false):
		if area is StageExit:
			gates.append(area)
	return gates


func get_dialogue_triggers() -> Array[DialogueTrigger]:
	var triggers: Array[DialogueTrigger] = []
	for area in find_children("*", "Area2D", true, false):
		if area is DialogueTrigger:
			triggers.append(area)
	return triggers


func get_checkpoint_triggers() -> Array[CheckpointTrigger]:
	var triggers: Array[CheckpointTrigger] = []
	for area in find_children("*", "Area2D", true, false):
		if area is CheckpointTrigger:
			triggers.append(area)
	return triggers


func get_camera_event_triggers() -> Array[CameraEventTrigger]:
	var triggers: Array[CameraEventTrigger] = []
	for node in find_children("*", "Node2D", true, false):
		if node is CameraEventTrigger:
			triggers.append(node)
	return triggers


func get_actor_container() -> Node2D:
	return $Actors


func on_enter(_player: Player) -> void:
	pass


func on_exit(_player: Player) -> void:
	pass
