class_name LockedDoor
extends Interactable

signal opened
signal open_restored

@export var required_item: InventoryItem
## Unique across stages. Keep this ID stable when moving or renaming the door.
@export var world_state_id: String

var _is_open := false

@onready var _door_body := get_node_or_null(^"DoorBody") as StaticBody2D


func _ready() -> void:
	if not world_state_id.is_empty() and WorldState.get_object_state(world_state_id).get("opened", false):
		_apply_open_state()
		var player := get_tree().get_first_node_in_group(&"player") as Player
		if player != null and required_item != null:
			player.remove_item(required_item.id)
		open_restored.emit()


func get_interaction_text(body: Node2D = null) -> String:
	if _has_required_item(body as Player):
		return interaction_text
	if required_item == null or required_item.id.is_empty():
		return "门已上锁"
	return "需要%s" % required_item.get_display_name()


func is_interactable() -> bool:
	return super.is_interactable() and not _is_open


func interact(body: Node2D) -> void:
	var player := body as Player
	if not is_interactable() or not _has_required_item(player):
		return
	_apply_open_state()
	WorldState.set_object_state(world_state_id, {"opened": true})
	player.remove_item(required_item.id)
	opened.emit()


func _apply_open_state() -> void:
	_is_open = true
	if _door_body != null:
		_door_body.get_node(^"CollisionShape2D").set_deferred(&"disabled", true)
		_door_body.hide()


func _has_required_item(player: Player) -> bool:
	return player != null and required_item != null and player.has_item(required_item.id)
