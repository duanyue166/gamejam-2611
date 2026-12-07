extends DialogueTrigger

# The blink frames go between source frames 2 and 5.
const BLINK_INSERT_FRAME := 2
const FIRST_MEETING := preload("res://resources/dialogue/story/dialogues/p10.tres")
const MATERIALS_COMPLETE := preload("res://resources/dialogue/story/dialogues/p12.tres")
const ALTAR_HINTS: Array[DialogueData] = [
	preload("res://resources/dialogue/story/dialogues/w07.tres"),
	preload("res://resources/dialogue/story/dialogues/w08.tres"),
]
const MATERIAL_TOPICS := {
	CurseQuest.Ingredient.NECROMANCY_STONE: [
		preload("res://resources/dialogue/story/dialogues/w01.tres"),
		preload("res://resources/dialogue/story/dialogues/w02.tres"),
	],
	CurseQuest.Ingredient.GHOST_FACE_FLOWER: [
		preload("res://resources/dialogue/story/dialogues/w03.tres"),
		preload("res://resources/dialogue/story/dialogues/w04.tres"),
	],
	CurseQuest.Ingredient.DRAGON_FANG: [
		preload("res://resources/dialogue/story/dialogues/w05.tres"),
		preload("res://resources/dialogue/story/dialogues/w06.tres"),
	],
}

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _blink_timer: Timer = $BlinkTimer
@onready var _interaction_shape: CollisionShape2D = $CollisionShape2D

var _topic_index := 0


func _ready() -> void:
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


func accepts_pointer_at(world_position: Vector2) -> bool:
	return _interaction_shape.shape.get_rect().has_point(_interaction_shape.to_local(world_position))


func mark_finished(played_dialogue: DialogueData) -> void:
	if played_dialogue == FIRST_MEETING:
		CurseQuest.met_witch = true
	elif played_dialogue == MATERIALS_COMPLETE:
		CurseQuest.heard_altar_instructions = true
		_topic_index = 0
	else:
		var topic_count := MATERIAL_TOPICS.size()
		if not CurseQuest.has_all_ingredients():
			topic_count += ALTAR_HINTS.size()
		_topic_index = (_topic_index + 1) % topic_count


func _on_body_entered(body: Node2D) -> void:
	if not CurseQuest.met_witch:
		_request_dialogue(body)


func _get_dialogue() -> DialogueData:
	if not CurseQuest.met_witch:
		return FIRST_MEETING
	if CurseQuest.has_all_ingredients() and not CurseQuest.heard_altar_instructions:
		return MATERIALS_COMPLETE
	if _topic_index >= MATERIAL_TOPICS.size():
		return ALTAR_HINTS[_topic_index - MATERIAL_TOPICS.size()]
	var ingredient: CurseQuest.Ingredient = MATERIAL_TOPICS.keys()[_topic_index]
	var topics: Array = MATERIAL_TOPICS[ingredient]
	return topics[1] if CurseQuest.has_ingredient(ingredient) else topics[0]
