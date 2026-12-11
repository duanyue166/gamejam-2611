@tool
class_name CountdownPlatform
extends "res://mechanisms/floating_platform.gd"

@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var active_duration: float = 3.0
## A group of platforms on the same switch only needs one audible timer.
@export var play_countdown_audio := true
## Allow bodies to jump through from below and land on top.
@export var jump_through_from_below := false:
	set(value):
		jump_through_from_below = value
		if is_instance_valid(_collision_shape):
			_collision_shape.one_way_collision = value

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _timer: Timer = $Timer
@onready var _visual: VisibilityTransition2D = $Visual
@onready var _legacy_surface: Polygon2D = $Visual/Surface
@onready var _countdown_sound: AudioStreamPlayer2D = $CountdownSound
@onready var _bell_sound: AudioStreamPlayer2D = $BellSound


func _ready() -> void:
	_collision_shape.one_way_collision = jump_through_from_below
	super._ready()
	_set_artwork_mode(AnimationMode.COUNTDOWN)
	set_process(false)
	if not Engine.is_editor_hint():
		hide()


func activate() -> void:
	_reset_artwork_animation()
	_timer.start(active_duration)
	if not Engine.is_editor_hint() and play_countdown_audio:
		_bell_sound.stop()
		_countdown_sound.play()
	set_process(true)
	_collision_shape.set_deferred(&"disabled", false)
	show()
	_visual.appear()


func _process(_delta: float) -> void:
	_set_artwork_progress(1.0 - _timer.time_left / _timer.wait_time)


func _on_timer_timeout() -> void:
	if not Engine.is_editor_hint() and play_countdown_audio:
		_countdown_sound.stop()
		_bell_sound.play()
	set_process(false)
	_collision_shape.set_deferred(&"disabled", true)
	_break_artwork(_visual.exit_duration)
	_visual.disappear()


func _on_transition_finished(revealed: bool) -> void:
	if not revealed:
		hide()


func _on_platform_artwork_changed(enabled: bool) -> void:
	# Mask the placeholder without saving a visibility override in the editor.
	var tint := Color.TRANSPARENT if enabled else _legacy_surface.modulate
	RenderingServer.canvas_item_set_modulate(_legacy_surface.get_canvas_item(), tint)
