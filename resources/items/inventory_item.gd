class_name InventoryItem
extends Resource

## Use the same ID wherever a pickup or an interaction refers to this item.
@export var id: StringName
@export var display_name: String
@export var icon: Texture2D


func get_display_name() -> String:
	return display_name if not display_name.is_empty() else String(id)
