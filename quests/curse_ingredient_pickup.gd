@tool
extends Pickup

const INGREDIENT_ITEMS: Dictionary[CurseQuest.Ingredient, InventoryItem] = {
	CurseQuest.Ingredient.NECROMANCY_STONE: preload("res://resources/items/necromancy_stone.tres"),
	CurseQuest.Ingredient.GHOST_FACE_FLOWER: preload("res://resources/items/ghost_face_flower.tres"),
	CurseQuest.Ingredient.DRAGON_FANG: preload("res://resources/items/dragon_fang.tres"),
}

@export var ingredient := CurseQuest.Ingredient.NECROMANCY_STONE:
	set(value):
		ingredient = value
		if Engine.is_editor_hint() and is_node_ready():
			_refresh_editor_preview()


func _ready() -> void:
	if Engine.is_editor_hint():
		super._ready()
		return
	if CurseQuest.has_ingredient(ingredient):
		_remove()
		return
	item = INGREDIENT_ITEMS.get(ingredient)
	picked_up.connect(_on_picked_up)
	CurseQuest.objective_changed.connect(_remove_if_ingredient_collected.unbind(1))
	super._ready()


func _get_preview_item() -> InventoryItem:
	return INGREDIENT_ITEMS.get(ingredient)


func _on_picked_up() -> void:
	CurseQuest.collect_ingredient(ingredient)


func _remove_if_ingredient_collected() -> void:
	if not is_queued_for_deletion() and CurseQuest.has_ingredient(ingredient):
		_remove()
