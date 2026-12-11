extends CanvasLayer

signal finished

const FRAME_SIZE := Vector2(1920, 1080)
const FADE_DURATION := 0.6
const THANK_YOU_DURATION := 3.0

@export_range(1.0, 120.0, 0.5, "or_greater", "suffix:s") var scroll_duration := 41.0

@onready var _screen: Control = $Screen
@onready var _frame: Control = $Screen/Frame
@onready var _reel: Control = $Screen/Frame/Reel
@onready var _thank_you: Label = $Screen/Frame/Reel/ThankYou
@onready var _fade: ColorRect = $Screen/Fade
@onready var _music: AudioStreamPlayer = $Music

var _scroll: Tween
var _end_scroll_y: float


func _ready() -> void:
	_screen.resized.connect(_fit_frame)
	_fit_frame()
	_music.play()

	create_tween().tween_property(_fade, ^"color:a", 0.0, FADE_DURATION)

	_end_scroll_y = _frame.size.y * 0.5 - _thank_you.get_rect().get_center().y
	_scroll = create_tween()
	_scroll.tween_interval(0.8)
	_scroll.tween_property(_reel, ^"position:y", _end_scroll_y, scroll_duration)
	_scroll.tween_callback(_hold_end)


func _fit_frame() -> void:
	var fit := minf(_screen.size.x / FRAME_SIZE.x, _screen.size.y / FRAME_SIZE.y)
	_frame.position = (_screen.size - FRAME_SIZE * fit) * 0.5
	_frame.scale = Vector2.ONE * fit


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if _scroll != null and event.is_action_pressed(&"ui_cancel"):
		_scroll.kill()
		_hold_end()


func _hold_end() -> void:
	_scroll = null
	_reel.position.y = _end_scroll_y
	var end := create_tween()
	end.tween_interval(THANK_YOU_DURATION)
	end.tween_property(_fade, ^"color:a", 1.0, FADE_DURATION)
	end.parallel().tween_property(_music, ^"volume_linear", 0.0, FADE_DURATION)
	end.tween_callback(_finish)


func _finish() -> void:
	_music.stop()
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file.call_deferred("res://game_window.tscn")
	else:
		finished.emit()
