class_name BGMController
extends Node

const DUCK_DB := -8.0

@onready var _player_a: AudioStreamPlayer = $PlayerA
@onready var _player_b: AudioStreamPlayer = $PlayerB
@onready var _players: Array[AudioStreamPlayer] = [_player_a, _player_b]
@onready var _duck_effect := _find_duck_effect()
@onready var _base_volume_db := _duck_effect.volume_db if _duck_effect != null else 0.0

var _active: AudioStreamPlayer
var _fade: Tween
var _duck_fade: Tween


func play(stream: AudioStream, duration := 1.0, restart := false) -> void:
	if stream == null:
		return
	if not restart and _active != null and _active.playing and _active.stream == stream:
		return

	var incoming: AudioStreamPlayer
	if not restart:
		for player in _players:
			if player.playing and player.stream == stream:
				incoming = player
				break
	if incoming == null:
		incoming = _available_player()
		_clear_player(incoming)
		incoming.stream = stream
		incoming.play()

	_active = incoming
	_fade_to(incoming, duration)


func stop_music(duration := 1.0) -> void:
	_active = null
	_fade_to(null, duration)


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


func _available_player() -> AudioStreamPlayer:
	for player in _players:
		if not player.playing:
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
		if player.playing:
			if _fade == null:
				_fade = create_tween().set_parallel()
			var gain := 1.0 if player == incoming else 0.0
			_fade.tween_property(player, ^"volume_linear", gain, duration)
	if _fade != null:
		_fade.finished.connect(_finish_fade.bind(incoming))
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
