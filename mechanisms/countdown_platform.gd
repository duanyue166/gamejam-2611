@tool
class_name CountdownPlatform
extends "res://mechanisms/floating_platform.gd"

@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var active_duration: float = 3.0

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _timer: Timer = $Timer
@onready var _visual: VisibilityTransition2D = $Visual
@onready var _legacy_surface: Polygon2D = $Visual/Surface


func _ready() -> void:
	super._ready()
	_set_artwork_mode(AnimationMode.COUNTDOWN)
	set_process(false)
	if not Engine.is_editor_hint():
		hide()


func activate() -> void:
	_reset_artwork_animation()
	_timer.start(active_duration)
	set_process(true)
	_collision_shape.set_deferred(&"disabled", false)
	show()
	_visual.appear()


func _process(_delta: float) -> void:
	_set_artwork_progress(1.0 - _timer.time_left / _timer.wait_time)


func _on_timer_timeout() -> void:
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
