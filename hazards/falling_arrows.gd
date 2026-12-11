@tool
extends Node2D

const ARROW_SCENE := preload("res://hazards/falling_arrow.tscn")
const FallingHazard := preload("res://hazards/falling_hazard.gd")

@export_range(1, 128, 1, "or_greater") var arrow_count := 3:
	set(value):
		arrow_count = maxi(value, 1)
		_queue_preview_update()
## Horizontal distance between adjacent arrows, in local pixels.
@export_range(1.0, 512.0, 1.0, "or_greater", "suffix:px") var arrow_spacing := 32.0:
	set(value):
		arrow_spacing = maxf(value, 1.0)
		_queue_preview_update()
## Local position of the first arrow. The row extends to the right.
@export var start_offset := Vector2.ZERO:
	set(value):
		start_offset = value
		_queue_preview_update()

## Disable automatic rearming. The whole row can still be rearmed with reset().
@export var one_shot := true
## Time each repeating arrow stays hidden before rearming. The row waits for every arrow.
@export_range(0.0, 60.0, 0.01, "or_greater", "suffix:s") var reset_cooldown := 1.0
@export_range(1.0, 2000.0, 1.0, "or_greater", "suffix:px/s") var fall_speed := 480.0
## End the drop at this distance if there is no floor.
@export_range(1.0, 4096.0, 1.0, "or_greater", "suffix:px") var max_fall_distance := 2048.0
@export_range(1, 99, 1, "or_greater") var enemy_damage := 1

var _arrows: Array[FallingHazard] = []
var _preview_update_queued := false


func _ready() -> void:
	_build_arrows()


## Connect a trigger such as body_entered, pressed or timeout to drop this row.
func fall(_trigger: Variant = null) -> void:
	for arrow in _arrows:
		if not arrow.is_armed():
			return
	for arrow in _arrows:
		arrow.fall()


func reset() -> void:
	for arrow in _arrows:
		arrow.reset()


func _queue_preview_update() -> void:
	if not Engine.is_editor_hint() or not is_node_ready() or _preview_update_queued:
		return
	_preview_update_queued = true
	_build_arrows.call_deferred()


func _build_arrows() -> void:
	_preview_update_queued = false
	for arrow in _arrows:
		arrow.free()
	_arrows.clear()

	for index in range(arrow_count):
		var arrow := ARROW_SCENE.instantiate() as FallingHazard
		arrow.position = start_offset + Vector2(index * arrow_spacing, 0.0)
		if not Engine.is_editor_hint():
			arrow.one_shot = one_shot
			arrow.reset_cooldown = reset_cooldown
			arrow.fall_speed = fall_speed
			arrow.max_fall_distance = max_fall_distance
			arrow.enemy_damage = enemy_damage
		add_child(arrow, false, Node.INTERNAL_MODE_BACK)
		_arrows.append(arrow)
