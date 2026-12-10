extends AnimatableBody2D

signal opened

enum OpenSoundVariant { SHORT, LONG, VARIANT_1, VARIANT_2 }

const OPEN_SOUNDS: Dictionary[OpenSoundVariant, AudioStream] = {
	OpenSoundVariant.SHORT: preload("res://assets/音效素材/效果音/石门开（短）.wav"),
	OpenSoundVariant.LONG: preload("res://assets/音效素材/效果音/石门开（长）.wav"),
	OpenSoundVariant.VARIANT_1: preload("res://assets/音效素材/效果音/石门开1.wav"),
	OpenSoundVariant.VARIANT_2: preload("res://assets/音效素材/效果音/石门开2.wav"),
}

## Vertical distance the gate rises when opened.
@export_range(1.0, 2048.0, 1.0, "or_greater", "suffix:px") var open_height := 330.0
@export var open_sound_variant := OpenSoundVariant.SHORT

var _lift: Tween
var _opened := false

@onready var _shape: CollisionShape2D = $Shape
@onready var _closed_y := position.y
@onready var _open_sound: AudioStreamPlayer2D = $OpenSound


func open() -> void:
	if _opened:
		return
	start_opening()
	await opened


func start_opening() -> void:
	if _opened or _lift != null:
		return
	_open_sound.stream = OPEN_SOUNDS[open_sound_variant]
	_open_sound.play()
	_lift = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_lift.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_lift.tween_property(self, ^"position:y", _closed_y - open_height, 0.42)
	_lift.finished.connect(_finish_opening, CONNECT_ONE_SHOT)


func _finish_opening() -> void:
	var lift := _lift
	_shape.set_deferred(&"disabled", true)
	# Let the physics step apply the final transform and collision change before signaling.
	await get_tree().physics_frame
	if _lift != lift:
		return
	_lift = null
	_opened = true
	opened.emit()


func reset() -> void:
	_open_sound.stop()
	if _lift != null:
		_lift.kill()
		_lift = null
	_opened = false
	position.y = _closed_y
	reset_physics_interpolation()
	_shape.set_deferred(&"disabled", false)
