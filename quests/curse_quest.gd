extends Node

enum Ingredient { NECROMANCY_STONE, GHOST_FACE_FLOWER, DRAGON_FANG }

signal ingredient_collected(ingredient: Ingredient)
signal objective_changed(text: String)

var started := false
var met_witch := false
var heard_altar_instructions := false
var altar_guardian_defeated := false
var knight_defeated := false

var _ingredients: Dictionary[Ingredient, bool] = {}


func reset() -> void:
	_ingredients.clear()
	started = false
	met_witch = false
	heard_altar_instructions = false
	altar_guardian_defeated = false
	knight_defeated = false
	objective_changed.emit(get_objective_text())


func has_ingredient(ingredient: Ingredient) -> bool:
	return _ingredients.has(ingredient)


func has_all_ingredients() -> bool:
	return _ingredients.size() == Ingredient.size()


func collect_ingredient(ingredient: Ingredient) -> bool:
	if ingredient not in Ingredient.values() or has_ingredient(ingredient):
		return false
	_ingredients[ingredient] = true
	ingredient_collected.emit(ingredient)
	objective_changed.emit(get_objective_text())
	return true


func sync_inventory_items(items: Array[InventoryItem]) -> void:
	for item in items:
		if item == null:
			continue
		match item.id:
			&"necromancy_stone":
				collect_ingredient(Ingredient.NECROMANCY_STONE)
			&"ghost_face_flower":
				collect_ingredient(Ingredient.GHOST_FACE_FLOWER)
			&"dragon_fang":
				collect_ingredient(Ingredient.DRAGON_FANG)


func mark_dialogue_finished(dialogue: DialogueData) -> void:
	if dialogue == null:
		return
	match dialogue.id:
		&"p09":
			started = true
		&"p10":
			met_witch = true
		&"p12":
			heard_altar_instructions = true
	objective_changed.emit(get_objective_text())


func mark_altar_guardian_defeated() -> void:
	if altar_guardian_defeated:
		return
	altar_guardian_defeated = true
	objective_changed.emit(get_objective_text())


func mark_knight_defeated() -> void:
	if knight_defeated:
		return
	knight_defeated = true
	objective_changed.emit(get_objective_text())


func get_objective_text() -> String:
	if not started:
		return "前往王宫深处，听取手下的消息"
	if not met_witch:
		return "前往森林深处，寻找女巫"
	if not has_all_ingredients():
		var missing: Array[String] = []
		for ingredient in Ingredient.values():
			if not has_ingredient(ingredient):
				missing.append(_ingredient_name(ingredient))
		return "收集材料（%d/3）\n缺少：%s" % [_ingredients.size(), "、".join(missing)]
	if not heard_altar_instructions:
		return "带着三件材料回到女巫处"
	if not altar_guardian_defeated:
		return "前往诅咒祭坛，击败祭坛守卫"
	if not knight_defeated:
		return "击败祭坛中的王国骑士"
	return "回到魔王城，迎接骑士"


func _ingredient_name(ingredient: Ingredient) -> String:
	match ingredient:
		Ingredient.NECROMANCY_STONE:
			return "亡灵石"
		Ingredient.GHOST_FACE_FLOWER:
			return "鬼面花"
		Ingredient.DRAGON_FANG:
			return "龙牙"
	return "未知材料"
