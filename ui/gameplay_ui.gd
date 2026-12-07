class_name GameplayUI
extends CanvasLayer

const HEART_SIZE := Vector2(80, 80)
const ITEM_ICON_SIZE := Vector2(64, 64)

@export var full_heart_texture: Texture2D
@export var empty_heart_texture: Texture2D

@onready var _hearts: HFlowContainer = %Hearts
@onready var _inventory_title: Label = $Inventory/Title
@onready var _inventory_items: HFlowContainer = $Inventory/Items


func set_health(current_health: int, max_health: int) -> void:
	var heart_count := maxi(max_health, 0)
	while _hearts.get_child_count() < heart_count:
		var heart := TextureRect.new()
		heart.custom_minimum_size = HEART_SIZE
		heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heart.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hearts.add_child(heart)

	while _hearts.get_child_count() > heart_count:
		var heart := _hearts.get_child(-1)
		_hearts.remove_child(heart)
		heart.queue_free()

	for index in heart_count:
		var heart := _hearts.get_child(index) as TextureRect
		heart.texture = full_heart_texture if index < current_health else empty_heart_texture


func set_inventory(items: Array[InventoryItem]) -> void:
	for child in _inventory_items.get_children():
		_inventory_items.remove_child(child)
		child.queue_free()

	_inventory_title.text = "物品栏（空）" if items.is_empty() else "物品栏"
	for item in items:
		var slot := PanelContainer.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_inventory_items.add_child(slot)

		var contents := HBoxContainer.new()
		contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
		contents.add_theme_constant_override(&"separation", 8)
		slot.add_child(contents)
		if item.icon != null:
			var icon := TextureRect.new()
			icon.texture = item.icon
			icon.custom_minimum_size = ITEM_ICON_SIZE
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			contents.add_child(icon)

		var label := Label.new()
		label.text = item.get_display_name()
		contents.add_child(label)
