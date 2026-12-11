@tool
extends ProximityDialogueCharacter

# The blink frames go between source frames 2 and 5.
const BLINK_INSERT_FRAME := 2
const FIRST_MEETING := preload("res://resources/dialogue/story/dialogues/p10.tres")
const MATERIALS_COMPLETE := preload("res://resources/dialogue/story/dialogues/p12.tres")
const ALTAR_REMINDER := preload("res://resources/dialogue/story/dialogues/w08.tres")
const WITCH_SPEAKER := preload("res://resources/dialogue/story/characters/女巫.tres")
const MATERIAL_HINTS: Dictionary[CurseQuest.Ingredient, DialogueData] = {
	CurseQuest.Ingredient.NECROMANCY_STONE: preload("res://resources/dialogue/story/dialogues/w01.tres"),
	CurseQuest.Ingredient.GHOST_FACE_FLOWER: preload("res://resources/dialogue/story/dialogues/w03.tres"),
	CurseQuest.Ingredient.DRAGON_FANG: preload("res://resources/dialogue/story/dialogues/w05.tres"),
}

@onready var _sprite: AnimatedSprite2D = $Visual/AnimatedSprite2D
@onready var _blink_timer: Timer = $BlinkTimer


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	_sprite.frame_changed.connect(_on_sprite_frame_changed)
	_sprite.animation_finished.connect(_on_sprite_animation_finished)
	_schedule_blink()


func _schedule_blink() -> void:
	_blink_timer.start(randf_range(3.0, 5.0))


func _on_sprite_frame_changed() -> void:
	if _sprite.animation == &"idle" and _sprite.frame == BLINK_INSERT_FRAME and _blink_timer.is_stopped():
		_sprite.play(&"blink")


func _on_sprite_animation_finished() -> void:
	if _sprite.animation == &"blink":
		_schedule_blink()
		_sprite.play(&"idle")
		_sprite.set_frame_and_progress(BLINK_INSERT_FRAME, 0.0)


func _get_dialogue() -> DialogueData:
	if not CurseQuest.met_witch:
		return FIRST_MEETING
	var missing_ingredients := CurseQuest.get_missing_ingredients()
	if missing_ingredients.is_empty():
		return ALTAR_REMINDER if CurseQuest.heard_altar_instructions else MATERIALS_COMPLETE
	return _make_material_hints(missing_ingredients)


func _make_material_hints(missing_ingredients: Array[CurseQuest.Ingredient]) -> DialogueData:
	var hints := DialogueData.new()
	hints.id = &"witch_material_hints"
	var summary := DialogueLine.new()
	summary.speaker = WITCH_SPEAKER
	summary.portrait_id = &"普通2"
	summary.portrait_side = DialogueLine.PortraitSide.RIGHT
	hints.lines.append(summary)

	var missing_names: Array[String] = []
	for ingredient in missing_ingredients:
		missing_names.append(CurseQuest.get_ingredient_name(ingredient))
		hints.lines.append_array(MATERIAL_HINTS[ingredient].lines)
	summary.text = "你还缺少%s。" % "、".join(missing_names)
	return hints
