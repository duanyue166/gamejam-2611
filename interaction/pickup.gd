@tool
class_name Pickup
extends Interactable

signal picked_up

const IDLE_FLOAT_HEIGHT := 6.0
const IDLE_FLOAT_HALF_DURATION := 1.2

@export var item: InventoryItem:
	set(value):
		item = value
		if Engine.is_editor_hint() and is_node_ready():
			_refresh_editor_preview()

var _preview_item: InventoryItem

@onready var _sprite := get_node_or_null(^"Sprite2D") as Sprite2D


func _ready() -> void:
	if Engine.is_editor_hint():
		if _sprite == null:
			_sprite = Sprite2D.new()
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			add_child(_sprite, false, Node.INTERNAL_MODE_BACK)
		_refresh_editor_preview()
		return

	if item == null or item.id.is_empty():
		hide()
		return
	if _sprite == null:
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


func _get_preview_item() -> InventoryItem:
	return item


func _refresh_editor_preview() -> void:
	var preview_item := _get_preview_item()
	if preview_item != _preview_item:
		if _preview_item != null:
			_preview_item.changed.disconnect(_update_preview_texture)
		_preview_item = preview_item
		if _preview_item != null:
			_preview_item.changed.connect(_update_preview_texture)
	_update_preview_texture()


func _update_preview_texture() -> void:
	if is_instance_valid(_sprite):
		_sprite.texture = _preview_item.icon if _preview_item != null else null


func get_interaction_text(_player: Node2D = null) -> String:
	if item == null:
		return interaction_text
	return "%s%s" % [interaction_text, item.get_display_name()]


func is_interactable() -> bool:
	return super.is_interactable() and is_visible_in_tree() and item != null and not item.id.is_empty()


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
