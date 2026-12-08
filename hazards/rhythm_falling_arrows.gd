@tool
class_name RhythmFallingArrows
extends "res://hazards/falling_arrows.gd"

## Seconds between drops. The arrows reset and fall again on each beat.
@export_range(0.01, 60.0, 0.01, "or_greater", "suffix:s") var period := 2.0
## Seconds from start() to the first drop. Zero drops immediately.
@export_range(0.0, 60.0, 0.01, "or_greater", "suffix:s") var phase := 0.0
@export var auto_start := true

@onready var _cycle_timer: Timer = $CycleTimer


func _ready() -> void:
	super._ready()
	if not Engine.is_editor_hint() and auto_start:
		start()


## Connect a trigger signal here to start cycling. Repeated calls keep the current rhythm.
func start(_trigger: Variant = null) -> void:
	if not is_node_ready() or not _cycle_timer.is_stopped():
		return
	if phase > 0.0:
		_cycle_timer.start(phase)
		return
	_cycle_timer.start(period)
	_drop()


func _on_cycle_timer_timeout() -> void:
	if _cycle_timer.wait_time != period:
		_cycle_timer.start(period)
	_drop()


func _drop() -> void:
	reset()
	fall()
