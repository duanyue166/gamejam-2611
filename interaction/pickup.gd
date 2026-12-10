class_name Pickup
extends Interactable

signal picked_up

const IDLE_FLOAT_HEIGHT := 6.0
const IDLE_FLOAT_HALF_DURATION := 1.2

@export var item: InventoryItem

@onready var _sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	if item == null or item.id.is_empty():
		hide()
		return
	_sprite.texture = item.icon
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player != null:
		player.inventory_changed.connect(_remove_if_collected.bind(player))
		_remove_if_collected(player)
	if is_queued_for_deletion():
		return

	var rest_y := _sprite.position.y
	var idle_float := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	idle_float.tween_property(_sprite, ^"position:y", rest_y - IDLE_FLOAT_HEIGHT, IDLE_FLOAT_HALF_DURATION)
	idle_float.tween_property(_sprite, ^"position:y", rest_y, IDLE_FLOAT_HALF_DURATION)


func get_interaction_text(_player: Node2D = null) -> String:
	if item == null:
		return interaction_text
	return "%s%s" % [interaction_text, item.get_display_name()]


func is_interactable() -> bool:
	return super.is_interactable() and item != null and not item.id.is_empty()


func interact(body: Node2D) -> void:
	var player := body as Player
	if player == null or not is_interactable():
		return
	var added := player.add_item(item)
	_remove_if_collected(player)
	if added:
		picked_up.emit()


func _remove_if_collected(player: Player) -> void:
	if not is_queued_for_deletion() and player.has_item(item.id):
		_remove()


func _remove() -> void:
	can_interact = false
	hide()
	queue_free()
