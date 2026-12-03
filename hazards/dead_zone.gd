class_name DeadZone
extends Area2D

@export_range(1, 99, 1, "or_greater") var damage := 1


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	var player := Player.from_body(body)
	if player != null:
		player.request_checkpoint_return(damage)
