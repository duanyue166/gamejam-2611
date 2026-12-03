class_name DialogueTrigger
extends Interactable

signal dialogue_requested(player: Player, dialogue: DialogueData)

@export var dialogue: DialogueData
## By default this trigger plays once for each instance of the stage.
@export var repeatable := false

var _has_played := false


func mark_started() -> void:
	_has_played = true


func mark_finished(_dialogue: DialogueData) -> void:
	pass


func interact(body: Node2D) -> void:
	if is_interactable():
		_request_dialogue(body)


func is_interactable() -> bool:
	return super.is_interactable() and _get_dialogue() != null


func _get_dialogue() -> DialogueData:
	return dialogue if repeatable or not _has_played else null


func _on_body_entered(body: Node2D) -> void:
	_request_dialogue(body)


func _request_dialogue(body: Node2D) -> void:
	var player := body as Player
	var next_dialogue := _get_dialogue()
	if player != null and next_dialogue != null:
		dialogue_requested.emit(player, next_dialogue)
