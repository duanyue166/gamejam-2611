extends Interactable

@export var event: StringName


func interact(_player: Node2D) -> void:
	AudioManager.sfx.play_event(event)
