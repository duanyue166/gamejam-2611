extends Node

enum Ingredient { NECROMANCY_STONE, GHOST_FACE_FLOWER, DRAGON_FANG }

signal ingredient_collected(ingredient: Ingredient)

var met_witch := false
var heard_altar_instructions := false

var _ingredients: Dictionary[Ingredient, bool] = {}


func reset() -> void:
	_ingredients.clear()
	met_witch = false
	heard_altar_instructions = false


func has_ingredient(ingredient: Ingredient) -> bool:
	return _ingredients.has(ingredient)


func has_all_ingredients() -> bool:
	return _ingredients.size() == Ingredient.size()


func collect_ingredient(ingredient: Ingredient) -> bool:
	if ingredient not in Ingredient.values() or has_ingredient(ingredient):
		return false
	_ingredients[ingredient] = true
	ingredient_collected.emit(ingredient)
	return true
