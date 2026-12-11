extends AnimatableBody2D

signal opened

enum OpenSoundVariant { SHORT, LONG, VARIANT_1, VARIANT_2 }
enum State { CLOSED, OPENING, OPEN, CLOSING }

const OPEN_SOUNDS: Dictionary[OpenSoundVariant, AudioStream] = {
	OpenSoundVariant.SHORT: preload("res://assets/音效素材/效果音/石门开（短）.wav"),
	OpenSoundVariant.LONG: preload("res://assets/音效素材/效果音/石门开（长）.wav"),
	OpenSoundVariant.VARIANT_1: preload("res://assets/音效素材/效果音/石门开1.wav"),
	OpenSoundVariant.VARIANT_2: preload("res://assets/音效素材/效果音/石门开2.wav"),
}

## Vertical distance the gate rises when opened.
@export_range(1.0, 2048.0, 1.0, "or_greater", "suffix:px") var open_height := 330.0
## Average ascent speed in pixels per second, including easing.
@export_range(1.0, 2000.0, 1.0, "or_greater", "suffix:px/s") var open_speed := 800.0
## Average descent speed in pixels per second, including easing.
@export_range(1.0, 2000.0, 1.0, "or_greater", "suffix:px/s") var close_speed := 800.0
@export var open_sound_variant := OpenSoundVariant.SHORT

var _motion: Tween
var _state := State.CLOSED

@onready var _shape: CollisionShape2D = $Shape
@onready var _closed_y := position.y
@onready var _open_sound: AudioStreamPlayer2D = $OpenSound


func open() -> void:
	if _state == State.OPEN:
		return
	start_opening()
	await opened


func restore_open() -> void:
	_stop_motion()
	_state = State.OPEN
	# Move the gate immediately while the stage is being mounted.
	var was_synced := sync_to_physics
	sync_to_physics = false
	position.y = _closed_y - open_height
	force_update_transform()
	sync_to_physics = was_synced
	reset_physics_interpolation()
	_shape.disabled = true


func start_opening() -> void:
	if _state == State.OPEN or _state == State.OPENING:
		return
	_stop_motion()
	_state = State.OPENING
	_open_sound.stream = OPEN_SOUNDS[open_sound_variant]
	_open_sound.play()
	_move_to(_closed_y - open_height, open_speed)
	_motion.finished.connect(_finish_opening, CONNECT_ONE_SHOT)


## Lower the gate from its current position to its closed position.
func start_closing() -> void:
	if _state == State.CLOSED or _state == State.CLOSING:
		return
	_stop_motion()
	_state = State.CLOSING
	_open_sound.stop()
	_shape.set_deferred(&"disabled", false)
	_move_to(_closed_y, close_speed)
	_motion.finished.connect(_finish_closing, CONNECT_ONE_SHOT)


func _move_to(target_y: float, speed: float) -> void:
	var distance := absf(target_y - position.y)
	var duration := distance / maxf(speed, 1.0)
	_motion = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_property(self, ^"position:y", target_y, duration)


func _stop_motion() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null


func _finish_opening() -> void:
	var motion := _motion
	_shape.set_deferred(&"disabled", true)
	# Let the physics step apply the final transform and collision change before signaling.
	await get_tree().physics_frame
	if _motion != motion:
		return
	_motion = null
	_state = State.OPEN
	opened.emit()


func _finish_closing() -> void:
	_motion = null
	_state = State.CLOSED


func reset() -> void:
	_open_sound.stop()
	_stop_motion()
	_state = State.CLOSED
	position.y = _closed_y
	reset_physics_interpolation()
	_shape.set_deferred(&"disabled", false)
