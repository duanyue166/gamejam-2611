@tool
class_name Interactable
extends Area2D

@export var interaction_text: String = "交互"
@export var can_interact: bool = true


func interact(_player: Node2D) -> void:
	pass


func on_interaction_pressed() -> void:
	pass


func on_interaction_progress(_progress: float) -> void:
	pass


func on_interaction_released() -> void:
	pass


func get_interaction_text(_player: Node2D = null) -> String:
	return interaction_text


func get_hold_duration() -> float:
	return 0.0


func is_interactable() -> bool:
	return can_interact


func accepts_pointer_at(_world_position: Vector2) -> bool:
	return false
