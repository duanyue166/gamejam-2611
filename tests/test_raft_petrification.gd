extends SceneTree

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var sfx := root.get_node(^"AudioManager/SFXController") as SFXController
	sfx.cues.clear()
	await _check_repeat_petrification(2, true)
	await _check_repeat_petrification(14, true)
	await _check_repeat_petrification(14, false)
	print("Raft petrification check. Failures: ", _failures)
	quit(int(_failures > 0))


func _check_repeat_petrification(human_frames: int, moving: bool) -> void:
	var cave := (load("res://stages/stage_cave_02.tscn") as PackedScene).instantiate() as StageTemplate
	root.add_child(cave)
	var route := cave.get_node(^"Reservoir/Ship/MovingPlatform") as MovingPlatform
	var raft := route.get_node(^"WoodenRaft") as WoodenRaft
	var player := (load("res://player.tscn") as PackedScene).instantiate() as Player
	player.position = raft.global_position + Vector2(0, -65)
	player.stage_actors = cave.get_actor_container()
	player.stage_actors.add_child(player)
	cave.on_enter(player)
	await _tick(70)
	_check(player.is_on_floor(), "Human rider boards the raft")
	if moving:
		route.move_on()
		await _tick(120)
		_check(raft.linear_velocity.x > 500.0, "The raft is underway")

	await _toggle_petrification()
	await _tick(24)
	_check(player.is_petrified() and raft.linear_velocity.y > 0.0, "The first petrification sinks the raft")
	await _toggle_petrification()
	_check(not player.is_petrified(), "The player returns to human form")
	await _tick(human_frames)
	if human_frames == 14:
		_check(raft.linear_velocity.y < 0.0, "The second petrification happens while the raft is rising")

	var deck_offset := player.global_position.x - raft.global_position.x
	await _toggle_petrification()
	var stone := player.get("_stone") as PlayerStone
	_check(stone != null and stone.is_on_floor(), "The second stone form stays in contact with the deck")
	if stone != null:
		var max_drift := 0.0
		var max_relative_speed := 0.0
		for frame in range(24):
			max_drift = maxf(max_drift, absf(stone.global_position.x - raft.global_position.x - deck_offset))
			max_relative_speed = maxf(max_relative_speed, absf(stone.get_real_velocity().x - raft.linear_velocity.x))
			await physics_frame
		_check(max_drift < 5.0, "The second petrification does not shift the rider along the deck (%.1f px)" % max_drift)
		_check(max_relative_speed < 5.0, "The rider follows the raft's horizontal speed (%.1f px/s difference)" % max_relative_speed)
		_check(stone.is_on_floor() and player.health == player.max_health, "The stone rider remains safely aboard")
	cave.queue_free()
	await process_frame


func _toggle_petrification() -> void:
	Input.action_press(&"ability_2")
	await _tick(2)
	Input.action_release(&"ability_2")


func _tick(frames: int) -> void:
	for frame in range(frames):
		await physics_frame


func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
