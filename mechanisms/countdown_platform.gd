class_name CountdownPlatform
extends StaticBody2D

@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var active_duration: float = 3.0

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _timer: Timer = $Timer


func _ready() -> void:
	hide()


func activate() -> void:
	_timer.start(active_duration)
	_collision_shape.set_deferred(&"disabled", false)
	show()


func _on_timer_timeout() -> void:
	_collision_shape.set_deferred(&"disabled", true)
	hide()
