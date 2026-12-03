extends Interactable

const INGREDIENT_NAMES := {
	CurseQuest.Ingredient.NECROMANCY_STONE: "亡灵石",
	CurseQuest.Ingredient.GHOST_FACE_FLOWER: "鬼面花",
	CurseQuest.Ingredient.DRAGON_FANG: "龙牙",
}

@export var ingredient := CurseQuest.Ingredient.NECROMANCY_STONE


func _ready() -> void:
	if CurseQuest.has_ingredient(ingredient):
		queue_free()
		return
	$Sprite2D.frame = ingredient
	CurseQuest.ingredient_collected.connect(_on_ingredient_collected)


func get_interaction_text() -> String:
	return "拾取" + INGREDIENT_NAMES[ingredient]


func interact(player: Node2D) -> void:
	if player is Player and is_interactable():
		CurseQuest.collect_ingredient(ingredient)


func _on_ingredient_collected(collected: CurseQuest.Ingredient) -> void:
	if collected == ingredient:
		can_interact = false
		hide()
		queue_free()
