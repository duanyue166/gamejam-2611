@tool
class_name DialogueTrigger
extends Interactable

signal dialogue_requested(player: Player, dialogue: DialogueData)

const DIALOGUE_PROMPT := preload("res://interaction/dialogue_prompt.tscn")

@export var dialogue: DialogueData
## Enable to start with the interaction key. Disable to start when the player enters the area.
@export var requires_interaction := true:
	set(value):
		requires_interaction = value
		if is_node_ready():
			_apply_trigger_state.call_deferred()
## By default this trigger plays once for each instance of the stage.
@export var repeatable := false
@export var dialogue_prompt_offset := Vector2(0, -112):
	set(value):
		dialogue_prompt_offset = value
		if is_instance_valid(_dialogue_prompt):
			_dialogue_prompt.position = value

var _has_played := false
var _has_interacted := false
var _trigger_active := true
var _dialogue_prompt: Sprite2D


func _ready() -> void:
	_dialogue_prompt = DIALOGUE_PROMPT.instantiate() as Sprite2D
	_dialogue_prompt.position = dialogue_prompt_offset
	add_child(_dialogue_prompt)
	if not Engine.is_editor_hint():
		body_entered.connect(_on_body_entered)
	_apply_trigger_state.call_deferred()


func set_trigger_active(active: bool) -> void:
	_trigger_active = active
	_apply_trigger_state.call_deferred()


func _apply_trigger_state() -> void:
	if Engine.is_editor_hint():
		_dialogue_prompt.visible = requires_interaction
		return
	set_collision_layer_value(2, requires_interaction)
	set_collision_mask_value(4, not requires_interaction)
	monitoring = _trigger_active and not requires_interaction
	monitorable = _trigger_active and requires_interaction
	refresh_dialogue_prompt()


func mark_interacted() -> void:
	_has_interacted = true
	refresh_dialogue_prompt()


func refresh_dialogue_prompt() -> void:
	_dialogue_prompt.visible = not _has_interacted and monitorable and is_interactable()


func mark_played() -> void:
	_has_played = true


func mark_finished(_dialogue: DialogueData) -> void:
	pass


func interact(body: Node2D) -> void:
	if is_interactable():
		_request_dialogue(body)


func is_interactable() -> bool:
	return requires_interaction and _trigger_active and super.is_interactable() and _get_dialogue() != null


func _get_dialogue() -> DialogueData:
	return dialogue if repeatable or not _has_played else null


func _on_body_entered(body: Node2D) -> void:
	if not requires_interaction and _trigger_active and can_interact:
		_request_dialogue(body)


func _request_dialogue(body: Node2D) -> void:
	var player := body as Player
	var next_dialogue := _get_dialogue()
	if player != null and next_dialogue != null:
		dialogue_requested.emit(player, next_dialogue)
