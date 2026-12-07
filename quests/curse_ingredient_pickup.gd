extends Pickup

const INGREDIENT_ITEMS: Dictionary[CurseQuest.Ingredient, InventoryItem] = {
	CurseQuest.Ingredient.NECROMANCY_STONE: preload("res://resources/items/necromancy_stone.tres"),
	CurseQuest.Ingredient.GHOST_FACE_FLOWER: preload("res://resources/items/ghost_face_flower.tres"),
	CurseQuest.Ingredient.DRAGON_FANG: preload("res://resources/items/dragon_fang.tres"),
}

@export var ingredient := CurseQuest.Ingredient.NECROMANCY_STONE


func _ready() -> void:
	if CurseQuest.has_ingredient(ingredient):
		_remove()
		return
	item = INGREDIENT_ITEMS.get(ingredient)
	$Sprite2D.hframes = 1
	picked_up.connect(_on_picked_up)
	CurseQuest.ingredient_collected.connect(_on_ingredient_collected)
	super._ready()


func _on_picked_up() -> void:
	CurseQuest.collect_ingredient(ingredient)


func _on_ingredient_collected(collected: CurseQuest.Ingredient) -> void:
	if collected == ingredient:
		_remove()
