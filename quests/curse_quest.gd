extends Node

enum Ingredient { NECROMANCY_STONE, GHOST_FACE_FLOWER, DRAGON_FANG }

signal ingredient_collected(ingredient: Ingredient)
signal objective_changed(text: String)

const INGREDIENTS_BY_ID: Dictionary[String, Ingredient] = {
	"necromancy_stone": Ingredient.NECROMANCY_STONE,
	"ghost_face_flower": Ingredient.GHOST_FACE_FLOWER,
	"dragon_fang": Ingredient.DRAGON_FANG,
}

var started := false
var met_witch := false
var heard_altar_instructions := false
var altar_ritual_completed := false
var altar_guardian_defeated := false
var knight_defeated := false

var _ingredients: Dictionary[Ingredient, bool] = {}


func reset() -> void:
	restore_progress({})


func capture_progress() -> Dictionary:
	var ingredient_ids: Array[String] = []
	for ingredient_id in INGREDIENTS_BY_ID:
		if has_ingredient(INGREDIENTS_BY_ID[ingredient_id]):
			ingredient_ids.append(ingredient_id)
	return {
		"ingredients": ingredient_ids,
		"started": started,
		"met_witch": met_witch,
		"heard_altar_instructions": heard_altar_instructions,
		"altar_ritual_completed": altar_ritual_completed,
		"altar_guardian_defeated": altar_guardian_defeated,
		"knight_defeated": knight_defeated,
	}


func restore_progress(progress: Dictionary) -> void:
	_ingredients.clear()
	for ingredient_id in progress.get("ingredients", []):
		if INGREDIENTS_BY_ID.has(ingredient_id):
			_ingredients[INGREDIENTS_BY_ID[ingredient_id]] = true
	met_witch = progress.get("met_witch", false)
	started = progress.get("started", false) or met_witch
	heard_altar_instructions = progress.get("heard_altar_instructions", false)
	altar_ritual_completed = progress.get("altar_ritual_completed", false)
	altar_guardian_defeated = progress.get("altar_guardian_defeated", false)
	knight_defeated = progress.get("knight_defeated", false)
	objective_changed.emit(get_objective_text())


func has_ingredient(ingredient: Ingredient) -> bool:
	return _ingredients.has(ingredient)


func has_all_ingredients() -> bool:
	return _ingredients.size() == Ingredient.size()


func get_missing_ingredients() -> Array[Ingredient]:
	var missing: Array[Ingredient] = []
	for ingredient: Ingredient in Ingredient.values():
		if not has_ingredient(ingredient):
			missing.append(ingredient)
	return missing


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
		var item_id := String(item.id)
		if INGREDIENTS_BY_ID.has(item_id):
			collect_ingredient(INGREDIENTS_BY_ID[item_id])


func mark_dialogue_finished(dialogue: DialogueData) -> void:
	if dialogue == null:
		return
	match dialogue.id:
		&"p09":
			mark_started()
			return
		&"p10":
			started = true
			met_witch = true
		&"p12":
			heard_altar_instructions = true
		&"p13":
			altar_ritual_completed = true
		_:
			return
	objective_changed.emit(get_objective_text())


func mark_started() -> void:
	if started:
		return
	started = true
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
	if knight_defeated:
		return "主线任务已完成"
	if altar_guardian_defeated:
		return "击败祭坛中的王国骑士"
	if altar_ritual_completed:
		return "击败祭坛守卫"
	if not started:
		return "前往魔王城出口，和手下交谈"
	if not met_witch:
		return "前往森林深处，寻找女巫"
	if not has_all_ingredients():
		var missing: Array[String] = []
		for ingredient in get_missing_ingredients():
			missing.append(get_ingredient_name(ingredient))
		return "收集材料（%d/3）\n缺少：%s" % [_ingredients.size(), "、".join(missing)]
	if not heard_altar_instructions:
		return "带着三件材料回到女巫处"
	return "前往诅咒祭坛，合成魔剑"


func get_ingredient_name(ingredient: Ingredient) -> String:
	match ingredient:
		Ingredient.NECROMANCY_STONE:
			return "亡灵石"
		Ingredient.GHOST_FACE_FLOWER:
			return "鬼面花"
		Ingredient.DRAGON_FANG:
			return "龙牙"
	return "未知材料"
