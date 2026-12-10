class_name SFXController
extends Node

@export_range(1, 32) var pool_size := 12
@export_range(1, 32) var ui_pool_size := 4
@export var cues: Dictionary[StringName, SFXCue] = {}

var _gameplay_players: Array[AudioStreamPlayer] = []
var _ui_players: Array[AudioStreamPlayer] = []
var _last_played: Dictionary[StringName, AudioStream] = {}


func _ready() -> void:
	_gameplay_players = _create_pool(pool_size, &"SFX", Node.PROCESS_MODE_PAUSABLE)
	_ui_players = _create_pool(ui_pool_size, &"UI", Node.PROCESS_MODE_ALWAYS)


func play(
	stream: AudioStream,
	volume_db := 0.0,
	pitch_min := 1.0,
	pitch_max := 1.0,
	bus: StringName = &"SFX"
) -> bool:
	if stream == null:
		return false
	var pool := _ui_players if bus == &"UI" else _gameplay_players
	if bus != &"UI" and get_tree().paused:
		return false
	for player in pool:
		if not player.playing:
			player.stream = stream
			player.volume_db = volume_db
			player.pitch_scale = _random_pitch(pitch_min, pitch_max)
			player.play()
			return true
	return false


func play_event(event: StringName) -> void:
	var cue: SFXCue = cues.get(event)
	if cue == null or cue.streams.is_empty():
		return
	var stream := _pick_stream(event, cue)
	if play(stream, cue.volume_db, cue.pitch_min, cue.pitch_max, cue.bus) and cue.avoid_immediate_repeat:
		_last_played[event] = stream


func play_event_on(event: StringName, player: AudioStreamPlayer2D) -> void:
	var cue: SFXCue = cues.get(event)
	if cue == null or cue.streams.is_empty() or player == null:
		return
	var stream := _pick_stream(event, cue)
	if stream != null:
		player.stream = stream
		player.volume_db = cue.volume_db
		player.pitch_scale = _random_pitch(cue.pitch_min, cue.pitch_max)
		player.play()
		if cue.avoid_immediate_repeat:
			_last_played[event] = stream


## A positional one-shot can finish after its source is freed or moves away.
static func play_event_at(event: StringName, source: Node2D) -> void:
	if not source.is_inside_tree() or source.get_tree().paused:
		return
	var sfx: SFXController = source.get_node("/root/AudioManager/SFXController")
	var cue: SFXCue = sfx.cues.get(event)
	if cue == null or cue.streams.is_empty():
		return
	var player := AudioStreamPlayer2D.new()
	player.top_level = true
	player.position = source.global_position
	player.max_distance = 1200.0
	player.bus = cue.bus
	source.get_parent().add_child(player, false, Node.INTERNAL_MODE_BACK)
	player.finished.connect(player.queue_free)
	sfx.play_event_on(event, player)
	if not player.playing:
		player.queue_free()


func _pick_stream(event: StringName, cue: SFXCue) -> AudioStream:
	if not cue.avoid_immediate_repeat:
		return cue.streams.pick_random()
	var last: AudioStream = _last_played.get(event)
	var choices: Array[AudioStream] = []
	for stream in cue.streams:
		if stream != null and stream != last:
			choices.append(stream)
	if not choices.is_empty():
		return choices.pick_random()
	return last if cue.streams.has(last) else null


func stop_gameplay() -> void:
	for player in _gameplay_players:
		player.stop()
		player.stream = null


func _create_pool(size: int, bus: StringName, mode: ProcessMode) -> Array[AudioStreamPlayer]:
	var pool: Array[AudioStreamPlayer] = []
	for i in size:
		var player := AudioStreamPlayer.new()
		player.bus = bus
		player.process_mode = mode
		add_child(player)
		pool.append(player)
	return pool


func _random_pitch(pitch_min: float, pitch_max: float) -> float:
	return maxf(randf_range(pitch_min, pitch_max), 0.01)
