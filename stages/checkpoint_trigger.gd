class_name CheckpointTrigger
extends Area2D

signal checkpoint_reached(player: Player, checkpoint_position: Vector2)
signal checkpoint_returned

@onready var _checkpoint: Marker2D = $CheckPoint


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	var player := Player.from_body(body)
	if player != null:
		checkpoint_reached.emit(player, _checkpoint.global_position)
