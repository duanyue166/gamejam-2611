class_name CutscenePlayer
extends CanvasLayer

signal cutscene_started
signal cutscene_finished(completed: bool)

enum State { IDLE, PLAYING, WAITING, DIALOGUE, FADING_OUT, FADING_IN }

const INTERACT := &"interact"
const FADE := &"reveal"

## The host scene can restrict when a cutscene may start.
var can_start: Callable

@export var clips: Array[CutsceneData]
@export_range(0.1, 10.0, 0.1, "or_greater", "suffix:s") var subtitle_seconds := 2.5

@onready var dialogue_ui: DialogueUI = get_node_or_null("DialogueUI")
@onready var _screen: Control = $Screen
@onready var _frame: AspectRatioContainer = $Screen/Frame
@onready var _video: VideoStreamPlayer = $Screen/Frame/VideoStreamPlayer
@onready var _sound: AudioStreamPlayer = $StorySound
@onready var _music: AudioStreamPlayer = get_node_or_null("Music")
@onready var _subtitle: Label = $Screen/Subtitle
@onready var _prompt: Label = $Screen/ContinuePrompt
@onready var _fade: ColorRect = $Screen/Fade
@onready var _animation: AnimationPlayer = $AnimationPlayer

var _state := State.IDLE
var _owner: Node
var _pause_points := PackedFloat64Array()
var _next_point := 0
var _sequence: Array[CutsceneData]
var _clip_index := 0
var _clip: CutsceneData
var _stream_length := 0.0
var _dialogue_pending := false
var _skip_after_dialogue := false
var _music_fade: Tween
var _music_gain := 1.0


func _ready() -> void:
	_video.finished.connect(_on_video_finished)
	_animation.animation_finished.connect(_on_fade_finished)
	if _music != null:
		_music.finished.connect(_music.play)
	set_process(false)
	set_process_input(false)
	if not clips.is_empty():
		_start_scene.call_deferred()


func _start_scene() -> void:
	if not _play_sequence(clips):
		cutscene_finished.emit(false)


func play_cutscene(data: CutsceneData, owner: Node = null) -> bool:
	return _play_sequence([data], owner)


func _play_sequence(sequence: Array[CutsceneData], owner: Node = null) -> bool:
	if not is_node_ready() or not is_inside_tree() or _state != State.IDLE:
		return false
	if sequence.is_empty() or (can_start.is_valid() and not can_start.call()):
		return false
	for data in sequence:
		if data == null or data.stream == null or (data.dialogue != null and dialogue_ui == null):
			return false
	_sequence = sequence
	_clip_index = 0
	if not _play_clip(sequence[0]):
		_sequence = []
		return false
	_owner = owner
	_screen.show()
	_start_fade_in()
	if _music != null:
		_music_gain = _music.volume_linear
		_music.volume_linear = 0.0
		_music.play()
		_music_fade = create_tween()
		_music_fade.tween_property(_music, ^"volume_linear", _music_gain, _animation.current_animation_length)
	EventSequenceContext.set_pause_owner(self, true)
	set_process(true)
	set_process_input(true)
	cutscene_started.emit()
	return true


func _play_clip(data: CutsceneData) -> bool:
	_video.stop()
	_sound.stop()
	_clip = data
	_dialogue_pending = data.dialogue != null
	_video.stream = data.stream
	_video.paused = false
	_video.play()
	if not _video.is_playing():
		_video.stream = null
		return false
	_sound.stream = data.sound
	_sound.stream_paused = false
	if data.sound != null:
		_sound.play()
	var texture := _video.get_video_texture()
	if texture != null and texture.get_height() > 0:
		_frame.ratio = float(texture.get_width()) / texture.get_height()
	else:
		_frame.ratio = 16.0 / 9.0
	_stream_length = _video.get_stream_length()
	_pause_points = PackedFloat64Array()
	for point in data.pause_points:
		if not is_finite(point) or point < 0.0 or (_stream_length > 0.0 and point >= _stream_length):
			continue
		if not _pause_points.has(point):
			_pause_points.append(point)
	_pause_points.sort()
	_next_point = 0
	_state = State.PLAYING
	_update_subtitle(0.0)
	_update_playing_prompt()
	return true


func _process(_delta: float) -> void:
	if _video.paused or _state == State.IDLE:
		return
	var position := _video.stream_position
	_update_subtitle(position)
	if _state in [State.FADING_OUT, State.FADING_IN]:
		return
	if _state == State.PLAYING:
		if _dialogue_pending and position >= _clip.dialogue_time:
			_play_dialogue(false)
		elif _next_point < _pause_points.size() and position >= _pause_points[_next_point]:
			_next_point += 1
			pause_at_marker()
	if _stream_length <= 0.0:
		return
	var remaining := _stream_length - position
	if remaining <= 0.0:
		# The video may still be draining its embedded audio at the end.
		_on_video_finished()
	elif _state == State.PLAYING and not _dialogue_pending and _next_point == _pause_points.size():
		if remaining <= _animation.get_animation(FADE).length:
			_start_fade_out()


func pause_at_marker() -> void:
	if _state != State.PLAYING:
		return
	_state = State.WAITING
	_video.paused = true
	_sound.stream_paused = true
	_prompt.text = "按 E 继续"


func _update_subtitle(position: float) -> void:
	var line := floori(position / subtitle_seconds)
	_subtitle.text = _clip.subtitles[line] if line >= 0 and line < _clip.subtitles.size() else ""


func _update_playing_prompt() -> void:
	if _next_point < _pause_points.size():
		_prompt.text = "按 E 跳到下一暂停点"
	else:
		_prompt.text = "按 E 跳过" if not clips.is_empty() else "按 E 结束播片"
	_prompt.show()


func _input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if not event.is_action_pressed(INTERACT) or _animation.is_playing():
		return
	match _state:
		State.WAITING:
			_resume_clip()
		State.PLAYING:
			if _next_point >= _pause_points.size():
				skip()
				return
			_video.stream_position = _pause_points[_next_point]
			_next_point += 1
			pause_at_marker()


## Skip to the clip's pending dialogue or advance the sequence.
func skip() -> void:
	if _state not in [State.PLAYING, State.WAITING] or _animation.is_playing():
		return
	if _dialogue_pending:
		if _state == State.WAITING:
			_resume_clip()
		if _play_dialogue(true):
			return
	_start_fade_out()


func _start_fade_out() -> void:
	_state = State.FADING_OUT
	_prompt.hide()
	set_process_input(true)
	_animation.play_backwards(FADE)
	_animation.seek(_animation.current_animation_length, true)
	if _music != null and _clip_index == _sequence.size() - 1:
		_music_fade.kill()
		_music_fade = create_tween()
		_music_fade.tween_property(_music, ^"volume_linear", 0.0, _animation.current_animation_length)


func _start_fade_in() -> void:
	_state = State.FADING_IN
	_prompt.hide()
	_animation.play(FADE)
	_animation.seek(0.0, true)


func _on_video_finished() -> void:
	if _state not in [State.PLAYING, State.WAITING, State.DIALOGUE]:
		return
	_sound.stop()
	_video.paused = true
	_subtitle.hide()
	if _state == State.DIALOGUE:
		return
	if not _dialogue_pending or not _play_dialogue(false):
		_start_fade_out()


func _play_dialogue(skip_after: bool) -> bool:
	_dialogue_pending = false
	if not dialogue_ui.play_dialogue(_clip.dialogue):
		return false
	_state = State.DIALOGUE
	_skip_after_dialogue = skip_after
	_subtitle.hide()
	_prompt.hide()
	set_process_input(false)
	dialogue_ui.dialogue_finished.connect(_on_dialogue_finished, CONNECT_ONE_SHOT)
	return true


func _on_dialogue_finished(completed: bool) -> void:
	if not completed:
		_finish(false)
	elif _skip_after_dialogue or _video.paused:
		_start_fade_out()
	else:
		_resume_clip()


func _resume_clip() -> void:
	if _state == State.WAITING:
		_video.paused = false
		_sound.stream_paused = false
	_state = State.PLAYING
	_subtitle.show()
	_update_playing_prompt()
	set_process_input(true)


func _advance_clip() -> void:
	_sound.stop()
	_clip_index += 1
	if _clip_index < _sequence.size():
		if _play_clip(_sequence[_clip_index]):
			_subtitle.show()
			_start_fade_in()
		else:
			_finish(false)
		return
	_finish(true)


func cancel_cutscene(owner: Node = null) -> void:
	if _state != State.IDLE and (owner == null or _owner == owner):
		_finish(false)


func _on_fade_finished(_animation_name: StringName) -> void:
	match _state:
		State.FADING_OUT:
			_advance_clip()
		State.FADING_IN:
			_state = State.PLAYING
			_update_playing_prompt()
			if not _video.is_playing():
				_on_video_finished()


func _finish(completed: bool) -> void:
	if _state == State.DIALOGUE and is_instance_valid(dialogue_ui):
		if dialogue_ui.dialogue_finished.is_connected(_on_dialogue_finished):
			dialogue_ui.dialogue_finished.disconnect(_on_dialogue_finished)
			dialogue_ui.close_dialogue(false)
	_state = State.IDLE
	_owner = null
	_sequence = []
	_clip = null
	set_process(false)
	set_process_input(false)
	_screen.hide()
	_prompt.hide()
	_subtitle.text = ""
	_subtitle.show()
	_animation.stop()
	if _music != null:
		_music_fade.kill()
		_music.stop()
		_music.volume_linear = _music_gain
	_sound.stop()
	_sound.stream = null
	_sound.volume_linear = 1.0
	_video.stop()
	_video.paused = false
	_video.stream = null
	_video.volume = 1.0
	_fade.color.a = 0.0
	EventSequenceContext.set_pause_owner(self, false)
	cutscene_finished.emit(completed)


func _exit_tree() -> void:
	cancel_cutscene()
