class_name LockedDoor
extends Interactable

signal opened

@export var required_item: InventoryItem

var _is_open := false

@onready var _door_body := get_node_or_null(^"DoorBody") as StaticBody2D


func get_interaction_text(body: Node2D = null) -> String:
	if _has_required_item(body as Player):
		return interaction_text
	if required_item == null or required_item.id.is_empty():
		return "门已上锁"
	return "需要%s" % required_item.get_display_name()


func is_interactable() -> bool:
	return super.is_interactable() and not _is_open


func interact(body: Node2D) -> void:
	if not is_interactable() or not _has_required_item(body as Player):
		return
	_is_open = true
	if _door_body != null:
		_door_body.get_node(^"CollisionShape2D").set_deferred(&"disabled", true)
		_door_body.hide()
	opened.emit()


func _has_required_item(player: Player) -> bool:
	return player != null and required_item != null and player.has_item(required_item.id)
