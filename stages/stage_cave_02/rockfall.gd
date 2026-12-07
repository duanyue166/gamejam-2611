extends Node2D

const ROCK := preload("res://hazards/falling_rock.tscn")

@export_range(0.1, 2.0, 0.05) var warning_time := 0.55

@onready var _warning: Polygon2D = $Warning
@onready var _timer: Timer = $Timer

var _rock: CharacterBody2D
var _triggered := false


func _ready() -> void:
	_rock = $HangingRock
	_rock.tree_exiting.connect(_warning.hide)


func reset() -> void:
	if not _triggered:
		return
	_triggered = false
	_timer.stop()
	if is_instance_valid(_rock):
		remove_child(_rock)
		_rock.queue_free()
	_warning.hide()
	_rock = ROCK.instantiate()
	_rock.position = $ReleasePoint.position
	_rock.set(&"fall_speed", 960.0)
	add_child(_rock)
	_rock.tree_exiting.connect(_warning.hide)


func _on_approach_entered(body: Node2D) -> void:
	if _triggered or Player.from_body(body) == null:
		return
	_triggered = true
	_warning.show()
	_timer.start(warning_time)


func _release() -> void:
	_rock.call(&"fall")
