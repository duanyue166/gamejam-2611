class_name CutscenePlayer
extends CanvasLayer

signal cutscene_started
signal cutscene_finished(completed: bool)

enum State { IDLE, PLAYING, WAITING, ENDING }

const INTERACT := &"interact"
const FADE := &"reveal"

## The host scene can restrict when a cutscene may start.
var can_start: Callable

@onready var _screen: Control = $Screen
@onready var _frame: AspectRatioContainer = $Screen/Frame
@onready var _video: VideoStreamPlayer = $Screen/Frame/VideoStreamPlayer
@onready var _prompt: Label = $Screen/ContinuePrompt
@onready var _animation: AnimationPlayer = $AnimationPlayer

var _state := State.IDLE
var _owner: Node
var _pause_points := PackedFloat64Array()
var _next_point := 0


func _ready() -> void:
	_video.finished.connect(skip)
	_animation.animation_finished.connect(_on_fade_finished)
	set_process(false)
	set_process_input(false)


func play_cutscene(data: CutsceneData, owner: Node = null) -> bool:
	if not is_node_ready() or not is_inside_tree() or _state != State.IDLE:
		return false
	if data == null or data.stream == null or (can_start.is_valid() and not can_start.call()):
		return false
	_video.stream = data.stream
	_video.paused = false
	_video.play()
	if not _video.is_playing():
		_video.stream = null
		return false
	var texture := _video.get_video_texture()
	if texture != null and texture.get_height() > 0:
		_frame.ratio = float(texture.get_width()) / texture.get_height()
	else:
		_frame.ratio = 16.0 / 9.0
	_pause_points = PackedFloat64Array()
	for point in data.pause_points:
		if is_finite(point) and point >= 0.0 and not _pause_points.has(point):
			_pause_points.append(point)
	_pause_points.sort()
	_next_point = 0
	_owner = owner
	_state = State.PLAYING
	_screen.show()
	_animation.play(FADE)
	_animation.advance(0.0)
	EventSequenceContext.set_pause_owner(self, true)
	set_process(true)
	set_process_input(true)
	cutscene_started.emit()
	return true


func _process(_delta: float) -> void:
	if _state != State.PLAYING or _next_point >= _pause_points.size():
		return
	if _video.stream_position >= _pause_points[_next_point]:
		_next_point += 1
		pause_at_marker()


func pause_at_marker() -> void:
	if _state != State.PLAYING:
		return
	_state = State.WAITING
	_video.paused = true
	_prompt.show()


func _input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if _state == State.WAITING and event.is_action_pressed(INTERACT):
		_state = State.PLAYING
		_prompt.hide()
		_video.paused = false


## Finish successfully and let the calling event continue.
func skip() -> void:
	if _state == State.IDLE or _state == State.ENDING:
		return
	_state = State.ENDING
	_video.paused = true
	_prompt.hide()
	# Reverse the fade from its current position if playback ended during fade-in.
	var was_fading_in := _animation.is_playing()
	_animation.play_backwards(FADE)
	if not was_fading_in:
		_animation.seek(_animation.current_animation_length, true)


func cancel_cutscene(owner: Node = null) -> void:
	if _state != State.IDLE and (owner == null or _owner == owner):
		_finish(false)


func _on_fade_finished(_animation_name: StringName) -> void:
	if _state == State.ENDING:
		_finish(true)


func _finish(completed: bool) -> void:
	_state = State.IDLE
	_owner = null
	set_process(false)
	set_process_input(false)
	_screen.hide()
	_prompt.hide()
	_animation.stop()
	_video.stop()
	_video.paused = false
	_video.stream = null
	EventSequenceContext.set_pause_owner(self, false)
	cutscene_finished.emit(completed)


func _exit_tree() -> void:
	cancel_cutscene()
