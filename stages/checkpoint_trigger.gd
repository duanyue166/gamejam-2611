class_name CheckpointTrigger
extends Area2D

signal checkpoint_reached(player: Player, checkpoint_position: Vector2)
signal checkpoint_returned

@onready var _checkpoint: Marker2D = $CheckPoint
@onready var _animation: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	set_checked(false)
	body_entered.connect(_on_body_entered)


func set_checked(checked: bool) -> void:
	_animation.play(&"checked" if checked else &"default")
	_animation.advance(0.0)


func _on_body_entered(body: Node2D) -> void:
	var player := Player.from_body(body)
	if player != null and player.health > 0:
		checkpoint_reached.emit(player, _checkpoint.global_position)
