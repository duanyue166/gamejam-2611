extends SceneTree
## Run with --headless --script res://tests/test_supplemental_audio.gd.

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _check_player_sounds()
	await _check_trampoline_sound()
	await _check_cave_ambience()
	await _check_reservoir_sound()
	(root.get_node(^"AudioManager/SFXController") as SFXController).stop_gameplay()
	await create_timer(0.2).timeout
	print("Supplemental audio checks: %d, failures: %d" % [_checks, _failures])
	quit(int(_failures > 0))


func _check_player_sounds() -> void:
	var fixture := Node2D.new()
	root.add_child(fixture)
	var player := (load("res://player.tscn") as PackedScene).instantiate() as Player
	fixture.add_child(player)
	player.set_physics_process(false)
	var hurt := player.get_node(^"HurtSound") as AudioStreamPlayer2D
	var splash := player.get_node(^"WaterEnterSound") as AudioStreamPlayer2D
	var exit_splash := player.get_node(^"WaterExitSound") as AudioStreamPlayer2D
	player.take_damage(0, Vector2.ZERO)
	_check(not hurt.playing, "Zero damage has no hurt sound")
	player.take_damage(1, Vector2.ZERO)
	_check(player.health == player.max_health - 1 and hurt.playing, "Accepted damage plays the hurt sound")
	_check(hurt.stream.resource_path.ends_with("受伤扣血音效.mp3") and hurt.bus == &"SFX", "Hurt sound uses the supplied SFX clip")
	hurt.stop()
	player.take_damage(1, Vector2.ZERO)
	_check(player.health == player.max_health - 1 and not hurt.playing, "Invulnerability suppresses repeated hurt sound")
	player.reset_for_spawn()
	player.call("_petrify")
	player.take_damage(1, Vector2.ZERO)
	_check(not hurt.playing, "Petrification suppresses hurt sound when damage is blocked")
	player.reset_for_spawn()
	await _frames(2)
	player.apply_dead_zone_damage(0)
	_check(not hurt.playing, "Zero checkpoint damage has no hurt sound")
	player.apply_dead_zone_damage(1)
	_check(hurt.playing, "Checkpoint damage plays the hurt sound")
	hurt.stop()

	var water := (load("res://mechanisms/water.tscn") as PackedScene).instantiate() as WaterVolume
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(512, 512)
	shape.shape = rectangle
	shape.position.y = 256.0
	water.add_child(shape)
	fixture.add_child(water)
	player.global_position = Vector2(0, 10)
	await _frames(3)
	player.call("_update_water")
	_check(splash.playing and player.health > 0, "First shallow water contact plays the splash sound")
	_check(splash.stream.resource_path.ends_with("落水音效.mp3") and splash.bus == &"SFX", "Splash uses the supplied SFX clip")
	splash.stop()
	player.call("_update_water")
	_check(not splash.playing and not exit_splash.playing, "Remaining in water does not repeat the splash")
	player.jump_impulse()
	await physics_frame
	player.call("_move_with_trampoline", 1.0 / 60.0)
	_check(exit_splash.playing and not splash.playing, "Jumping clear of water plays one exit splash")
	_check(exit_splash.stream == splash.stream and exit_splash.bus == &"SFX", "Both crossings use the supplied clip and effects bus")
	exit_splash.stop()
	player.call("_move_with_trampoline", 1.0 / 60.0)
	_check(not exit_splash.playing, "Remaining above water does not repeat the exit splash")
	player.global_position = Vector2(1000, -1000)
	await _frames(3)
	player.call("_update_water")
	player.global_position = Vector2(0, 10)
	await _frames(3)
	player.call("_update_water")
	_check(splash.playing, "Leaving and reentering water plays another splash")
	splash.stop()
	player.reset_for_spawn()
	var checkpoint_damage: Array[int] = []
	player.checkpoint_return_requested.connect(func(damage: int) -> void: checkpoint_damage.append(damage))
	player.global_position = Vector2(0, 400)
	await _frames(3)
	player.call("_update_water")
	_check(checkpoint_damage == [1] and splash.playing, "Full submersion requests a one-point checkpoint return and starts the splash")
	player.global_position = Vector2(1000, -1000)
	player.reset_for_spawn()
	player.apply_dead_zone_damage(checkpoint_damage[0] if not checkpoint_damage.is_empty() else 0)
	player.call("_update_water")
	_check(splash.playing and not exit_splash.playing, "Returning to the checkpoint preserves the entry splash without playing an exit splash")
	player.respawn(Vector2(1000, -1000))
	hurt.stop()
	player.take_damage(player.max_health, Vector2.ZERO)
	paused = true
	_check(hurt.can_process() and hurt.playing, "Fatal damage sound can finish through the death pause")
	paused = false
	fixture.queue_free()
	await process_frame


func _check_trampoline_sound() -> void:
	var trampoline := (load("res://mechanisms/trampoline.tscn") as PackedScene).instantiate() as Trampoline
	root.add_child(trampoline)
	var sound := trampoline.get_node(^"BounceSound") as AudioStreamPlayer2D
	var launch: Vector2 = trampoline.call("_bounce", Vector2.UP, 980.0, 980.0, 1.0 / 60.0, 0.0)
	_check(launch.y < 0.0 and sound.playing, "A mushroom launch plays the bounce sound")
	_check(sound.stream.resource_path.ends_with("踩蘑菇.wav") and sound.bus == &"SFX", "The trampoline uses the supplied mushroom clip")
	sound.stop()
	launch = trampoline.call("_bounce", Vector2.UP, 0.0, 0.0, 1.0 / 60.0, 0.0)
	_check(launch == Vector2.ZERO and not sound.playing, "A rejected launch has no bounce sound")
	trampoline.queue_free()
	await process_frame


func _check_cave_ambience() -> void:
	var bgm := root.get_node(^"AudioManager/BGMController") as BGMController
	for path in ["res://stages/stage_cave_01.tscn", "res://stages/stage_cave_02.tscn"]:
		var cave := (load(path) as PackedScene).instantiate() as StageTemplate
		root.add_child(cave)
		var ambience := cave.get_node(^"CaveAmbience") as AudioStreamPlayer
		bgm.play(cave.bgm, 0.0)
		await _frames(3)
		var music := bgm.get("_active") as AudioStreamPlayer
		_check(ambience.playing and music.playing, "%s plays ambience together with music" % path.get_file())
		_check(ambience.bus == &"SFX" and music.bus == &"SceneBGM", "Cave ambience follows the effects bus")
		_check((ambience.stream as AudioStreamMP3).loop, "Cave ambience is imported as a loop")
		paused = true
		_check(not ambience.can_process(), "Cave ambience pauses with gameplay")
		paused = false
		await _frames(2)
		var ambience_ref: WeakRef = weakref(ambience)
		cave.queue_free()
		await process_frame
		_check(ambience_ref.get_ref() == null, "Unloading a cave removes its ambience player")
	bgm.stop_music(0.0)


func _check_reservoir_sound() -> void:
	var cave := (load("res://stages/stage_cave_02.tscn") as PackedScene).instantiate() as StageTemplate
	root.add_child(cave)
	var player := (load("res://player.tscn") as PackedScene).instantiate() as Player
	player.position = Vector2(0, -10000)
	player.stage_actors = cave.get_actor_container()
	player.stage_actors.add_child(player)
	player.set_physics_process(false)
	cave.on_enter(player)
	var flow := cave.get_node(^"SFXArea/WaterSFX/WaterFlowSound") as AudioStreamPlayer
	var pool := cave.get_node(^"Reservoir/Pool") as WaterVolume
	var low := cave.get_node(^"Reservoir/WaterLow") as Marker2D
	var mid := cave.get_node(^"Reservoir/WaterMid") as Marker2D
	await _frames(4)
	_check(not flow.playing, "High water outside WaterSFX stays silent")
	_check(flow.bus == &"SFX" and (flow.stream as AudioStreamMP3).loop, "Reservoir water uses a looping SFX stream")
	player.global_position = Vector2(7500, 2900)
	await _frames(4)
	_check(flow.playing, "Entering WaterSFX at high water starts the flow")
	var playback_id := flow.get_stream_playback().get_instance_id()
	await _frames(4)
	_check(flow.get_stream_playback().get_instance_id() == playback_id, "Remaining in WaterSFX keeps the current playback")
	pool.position.y = mid.position.y
	await _frames(3)
	_check(flow.playing, "Mid water in WaterSFX keeps playing")
	pool.position.y = low.position.y - 0.5
	await _frames(3)
	_check(flow.playing, "The flow continues until water reaches WaterLow")
	pool.position.y = low.position.y
	await _frames(3)
	_check(not flow.playing, "Reaching WaterLow stops the flow while the player stays inside")
	player.global_position = Vector2(0, -10000)
	await _frames(3)
	player.global_position = Vector2(7500, 2900)
	await _frames(3)
	_check(not flow.playing, "Reentering WaterSFX at WaterLow stays silent")
	pool.position.y = mid.position.y
	await _frames(3)
	_check(flow.playing, "Water above WaterLow with the player inside starts playback")
	player.call("_petrify")
	var stone := player.get("_stone") as PlayerStone
	stone.set_physics_process(false)
	await _frames(4)
	_check(flow.playing, "The controlled stone form counts as the player in WaterSFX")
	player.reset_for_spawn()
	player.global_position = Vector2(0, -10000)
	await _frames(4)
	_check(not flow.playing, "Leaving WaterSFX stops the flow")
	var abandoned_stone := (load("res://player_stone.tscn") as PackedScene).instantiate() as PlayerStone
	abandoned_stone.position = Vector2(7500, 2900)
	cave.get_actor_container().add_child(abandoned_stone)
	abandoned_stone.set_physics_process(false)
	await _frames(4)
	_check(not flow.playing, "An uncontrolled stone in WaterSFX keeps the flow silent")
	player.global_position = Vector2(7500, 2900)
	await _frames(4)
	cave.call("_lower_water", low.position.y)
	await _frames(60)
	_check(flow.playing and pool.position.y < low.position.y, "The flow continues during the final drain")
	await _frames(140)
	_check(is_equal_approx(pool.position.y, low.position.y) and not flow.playing, "The real drain tween stops the flow at WaterLow")
	pool.position.y = mid.position.y
	await _frames(3)
	var playing_before_pause := flow.playing
	paused = true
	_check(playing_before_pause and not flow.can_process(), "The reservoir loop pauses with gameplay")
	paused = false
	_check(flow.playing, "The reservoir loop resumes with gameplay")
	await _frames(2)
	var flow_ref: WeakRef = weakref(flow)
	cave.queue_free()
	await process_frame
	_check(flow_ref.get_ref() == null, "Unloading the cave removes the reservoir sound")


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame
	await process_frame


func _check(passed: bool, message: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		push_error(message)
