@tool
class_name StageExit
extends Area2D

signal stage_change_requested(player: Player, stage_path: String, spawn_id: StringName)
signal target_stage_changed

## Destination scene inheriting StageTemplate, loaded on entry to allow return exits.
## Leave empty to disable this exit.
@export_file("*.tscn", "*.scn") var target_stage_path: String:
	set(value):
		if target_stage_path != value:
			target_stage_path = value
			target_stage_changed.emit()

@export var target_spawn: StringName = &"default"

var _arrival_player: Player


func _ready() -> void:
	set_physics_process(false)


func suppress_arrival_overlap(player: Player) -> void:
	if monitoring and not target_stage_path.is_empty() and _intersects_body(player.get_active_collision_body()):
		_arrival_player = player
		set_physics_process(true)


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_arrival_player) or not _intersects_body(_arrival_player.get_active_collision_body()):
		_arrival_player = null
		set_physics_process(false)


## Request a stage change from a script without requiring the player to overlap the exit.
func request_stage_change(player: Player) -> void:
	if Engine.is_editor_hint() or not is_instance_valid(player) or target_stage_path.is_empty():
		return
	stage_change_requested.emit(player, target_stage_path, target_spawn)


func _on_body_entered(body: Node2D) -> void:
	if Engine.is_editor_hint():
		return
	var player := Player.from_body(body)
	if player == null or player == _arrival_player or target_stage_path.is_empty():
		return
	# Mounting a stage can queue a contact before Main moves the player to the spawn.
	if _intersects_body(body as PhysicsBody2D):
		request_stage_change(player)


func _intersects_body(body: PhysicsBody2D) -> bool:
	# Area2D's overlap list is still stale when Main places the player.
	for gate_owner in get_shape_owners():
		if is_shape_owner_disabled(gate_owner):
			continue
		var gate_transform := global_transform * shape_owner_get_transform(gate_owner)
		for body_owner in body.get_shape_owners():
			if body.is_shape_owner_disabled(body_owner):
				continue
			var body_transform := body.global_transform * body.shape_owner_get_transform(body_owner)
			for gate_index in shape_owner_get_shape_count(gate_owner):
				var gate_shape := shape_owner_get_shape(gate_owner, gate_index)
				for body_index in body.shape_owner_get_shape_count(body_owner):
					var body_shape := body.shape_owner_get_shape(body_owner, body_index)
					if gate_shape.collide(gate_transform, body_shape, body_transform):
						return true
	return false
