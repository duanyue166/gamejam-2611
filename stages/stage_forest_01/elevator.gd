extends Node

@onready var moving_platform: MovingPlatform = $MovingPlatform

var state = 'down'

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_elevator_button_activated() -> void:
	if state == 'down':
		moving_platform.move_on()
		state = 'up'
	else:
		moving_platform.move_back()
		state = 'down'
