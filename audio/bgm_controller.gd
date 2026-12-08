class_name BGMController
extends Node

const DUCK_DB := -8.0

@export_range(0.0, 2.0, 0.05, "or_greater") var pause_fade_duration := 0.4

@onready var _player_a: AudioStreamPlayer = $PlayerA
@onready var _player_b: AudioStreamPlayer = $PlayerB
@onready var _players: Array[AudioStreamPlayer] = [_player_a, _player_b]
@onready var _pause_player: AudioStreamPlayer = $PausePlayer
@onready var _scene_bus_index := AudioServer.get_bus_index(&"SceneBGM")
@onready var _duck_effect := _find_duck_effect()
@onready var _base_volume_db := _duck_effect.volume_db if _duck_effect != null else 0.0

var _active: AudioStreamPlayer
var _fade: Tween
var _duck_fade: Tween
var _gameplay_paused := false
var _pause_fade: Tween
var _scene_gain := 1.0


func play(stream: AudioStream, duration := 1.0, restart := false) -> void:
	if stream == null:
		return
	if not restart and _active != null and _has_playback(_active) and _active.stream == stream:
		return

	var incoming: AudioStreamPlayer
	if not restart:
		for player in _players:
			if _has_playback(player) and player.stream == stream:
				incoming = player
				break
	if incoming == null:
		incoming = _available_player()
		_clear_player(incoming)
		incoming.stream = stream
		incoming.play()
		if _gameplay_paused:
			incoming.stream_paused = true

	_active = incoming
	_fade_to(incoming, duration)


func stop_music(duration := 1.0) -> void:
	_active = null
	_fade_to(null, duration)


func set_gameplay_paused(paused: bool) -> void:
	if _gameplay_paused == paused:
		return
	_gameplay_paused = paused
	if _pause_fade != null:
		_pause_fade.kill()
		_pause_fade = null

	if paused:
		if _fade != null:
			_fade.pause()
		if not _pause_player.playing:
			_pause_player.volume_linear = 0.0
			_pause_player.play()
	else:
		for player in _players:
			player.stream_paused = false
		if _fade != null:
			_fade.play()

	var scene_gain := 0.0 if paused else 1.0
	var pause_gain := 1.0 if paused else 0.0
	if pause_fade_duration <= 0.0:
		_set_scene_gain(scene_gain)
		_pause_player.volume_linear = pause_gain
		_finish_pause_fade()
		return

	_pause_fade = create_tween().set_parallel()
	_pause_fade.tween_method(_set_scene_gain, _scene_gain, scene_gain, pause_fade_duration)
	_pause_fade.tween_property(_pause_player, ^"volume_linear", pause_gain, pause_fade_duration)
	_pause_fade.finished.connect(_finish_pause_fade)


func _set_scene_gain(gain: float) -> void:
	_scene_gain = gain
	AudioServer.set_bus_volume_db(_scene_bus_index, linear_to_db(gain))


func _finish_pause_fade() -> void:
	_pause_fade = null
	if _gameplay_paused:
		for player in _players:
			player.stream_paused = true
	else:
		_pause_player.stop()


func discard_paused_music() -> void:
	if _gameplay_paused:
		stop_music(0.0)
		set_gameplay_paused(false)


func set_ducked(ducked: bool, duration := 0.2) -> void:
	if _duck_effect == null:
		return
	if _duck_fade != null:
		_duck_fade.kill()

	var target_db := _base_volume_db + DUCK_DB if ducked else _base_volume_db
	if duration <= 0.0:
		_duck_effect.volume_db = target_db
		return

	_duck_fade = create_tween()
	_duck_fade.tween_property(_duck_effect, ^"volume_db", target_db, duration)


func _find_duck_effect() -> AudioEffectAmplify:
	var bus_index := AudioServer.get_bus_index(&"BGM")
	if bus_index >= 0:
		for index in AudioServer.get_bus_effect_count(bus_index):
			var effect := AudioServer.get_bus_effect(bus_index, index) as AudioEffectAmplify
			if effect != null and effect.resource_name == "Pause Ducking":
				return effect
	return null


func _has_playback(player: AudioStreamPlayer) -> bool:
	return player.playing or player.stream_paused


func _available_player() -> AudioStreamPlayer:
	for player in _players:
		if not _has_playback(player):
			return player
	# A third track can only take one voice. Keep the louder track for the fade-out.
	return _player_a if _player_a.volume_linear <= _player_b.volume_linear else _player_b


func _fade_to(incoming: AudioStreamPlayer, duration: float) -> void:
	if _fade != null:
		_fade.kill()
		_fade = null
	if duration <= 0.0:
		if incoming != null:
			incoming.volume_linear = 1.0
		_finish_fade(incoming)
		return

	for player in _players:
		if _has_playback(player):
			if _fade == null:
				_fade = create_tween().set_parallel()
			var gain := 1.0 if player == incoming else 0.0
			_fade.tween_property(player, ^"volume_linear", gain, duration)
	if _fade != null:
		_fade.finished.connect(_finish_fade.bind(incoming))
		if _gameplay_paused:
			_fade.pause()
	else:
		_finish_fade(incoming)


func _finish_fade(incoming: AudioStreamPlayer) -> void:
	for player in _players:
		if player != incoming:
			_clear_player(player)
	_fade = null


func _clear_player(player: AudioStreamPlayer) -> void:
	player.stop()
	player.stream = null
	player.volume_linear = 0.0
