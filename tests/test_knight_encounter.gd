extends SceneTree
## Run with --headless --fixed-fps 60 --script res://tests/test_knight_encounter.gd.
## Uses the real altar geometry, player input actions, animation events and physics.
var stage: StageTemplate
var phases: PhaseContainer
var player: Player
var knight: Knight
var room: RoomPhase
var origin: Vector2
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		push_error(description)


func frames(count: int) -> void:
	for _i in count:
		await process_frame


func press(action: StringName) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)


func place(knight_x: float, player_x: float, face := 1.0) -> void:
	knight.global_position = origin + Vector2(knight_x, -2)
	knight.velocity = Vector2.ZERO
	knight.set_facing(face)
	knight.wait_and_watch(5.0)
	player.respawn(origin + Vector2(player_x, -2))
	await frames(5)


func bind_room() -> void:
	room = phases.get_active_phase()
	knight = room.get_node("Knight")
	# Isolate probability endpoints from the resources shared by other fixtures.
	knight.profile = knight.profile.duplicate()
	knight.brain.p = knight.profile


func _run() -> void:
	seed(20261208)
	stage = (load("res://stages/stage_altar.tscn") as PackedScene).instantiate()
	root.add_child(stage)
	phases = stage.get_node("PhaseContainer")
	origin = phases.global_position
	player = (load("res://player.tscn") as PackedScene).instantiate()
	root.add_child(player)
	player.rewind_effect_layer = stage.get_actor_container()
	player.stage_actors = stage.get_actor_container()
	stage.on_enter(player)
	bind_room()
	await phase_one()
	await phase_two()
	await phase_three()
	await check_stage_entry()
	print("Knight encounter: %d checks, %d failures %s" % [checks, failures.size(), str(failures)])
	quit(0 if failures.is_empty() else 1)


func phase_one() -> void:
	await check_spawn_pursuit()
	await check_platform_exits()
	await check_stairs_and_deep_drop()
	await check_crossing_and_sword_feedback()
	await place(660, 744)
	check(knight.is_on_floor() and player.is_on_floor(), "altar tile floor supports both actors")
	check(knight.brain.can_strike(), "front target is in range")
	knight.set_facing(-1)
	check(not knight.brain.can_strike(), "rear target excluded")
	knight.set_facing(1)
	player.position.y -= 160
	check(not knight.brain.can_strike(), "upper platform excluded")
	player.position.y += 160
	var wall := StaticBody2D.new()
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(12, 200)
	collision.shape = shape
	wall.add_child(collision)
	room.add_child(wall)
	wall.global_position = origin + Vector2(703, -90)
	await frames(3)
	check(not knight.brain.can_strike(), "solid wall blocks a close target")
	wall.queue_free()
	await frames(2)

	await place(660, 765)
	await press(&"ability_2")
	check(player.is_petrified(), "player entered stone form")
	knight.begin_attack(false)
	await frames(48)
	check(not player.is_petrified() and player.health == player.max_health and knight.hit_target, "melee shattered stone without HP loss")
	knight.profile.followup_chance = 1.0
	var followed := false
	for _i in 48:
		await process_frame
		followed = followed or knight.state == Knight.State.WINDUP
	check(followed, "stationary hit target triggers a second windup")

	await place(700, 790)
	knight.profile.cancel_windup = 1.0
	knight.begin_attack(false)
	player.position.x += 320
	await frames(3)
	check(knight.state == Knight.State.IDLE and knight.get_node("AttackArea/CollisionPolygon2D").disabled, "withdrawal cancels windup")
	await place(700, 785)
	knight.profile.cancel_windup = 0.0
	knight.begin_attack(false)
	player.position.x += 320
	await frames(70)
	check(knight.state == Knight.State.THINK and not knight.hit_target, "miss leaves a punish window")

	await place(800, 630)
	await press(&"ability_1")
	player.position.x += 570
	knight.begin_move(Knight.State.APPROACH, 1, 250)
	await press(&"ability_1")
	check(player.position.x < knight.position.x and knight.brain.toward_player() < 0, "real rewind replaces pursuit target")
	knight.profile.initiative = 1
	knight.profile.idle_aggression = 1
	knight.profile.wander_chance = 0
	knight.time_left = 0
	var start := knight.position.x
	await frames(16)
	check(knight.position.x < start, "AI pursues on the arena floor")

	await place(405, 510)
	player.global_position = origin + Vector2(522, -166)
	knight.profile.initiative = 1.0
	knight.time_left = 0.0
	await frames(48)
	check(knight.position.y < -140 and knight.is_on_floor(), "pursuit reaches a raised one-way ledge")
	player.global_position = origin + Vector2(645, -2)
	knight.wait_and_watch(0.0)
	await frames(80)
	check(knight.position.y > -20 and knight.is_on_floor(), "pursuit descends to a safe lower floor")

	await place(730, 641)
	var hp := knight.health
	player.sprite.flip_h = false
	await press(&"attack")
	await frames(6)
	check(knight.health == hp - 1 and knight.state == Knight.State.STUNNED, "real rear sword damages and stuns")
	await frames(20)
	check(knight.state == Knight.State.RETREAT and knight.direction == 1.0, "player hit forces retreat away from attacker")

	await place(1100, 970)
	player.global_position = knight.global_position + Vector2.UP * 290
	player.velocity.y = 450
	var before_slam := knight.health
	await press(&"ability_2")
	await frames(36)
	check(knight.health < before_slam, "first phase takes the player's real stone slam")

	for _hit in Knight.MAX_HEALTH:
		if knight.health <= 0:
			break
		await place(730, 641)
		await press(&"attack")
		await frames(8)
	await frames(65)
	bind_room()
	check(knight.profile.phase == 2, "phase one advances and replaces the room")


func phase_two() -> void:
	await check_spawn_pursuit()
	await check_platform_exits()
	await check_anticipation_and_riposte()
	# Start the approach on safe ground so spikes do not knock the player back.
	await place(1250, 1030)
	knight.profile.approach_retreat = 1
	player.sprite.flip_h = false
	Input.action_press(&"move_right")
	await frames(12)
	Input.action_release(&"move_right")
	check(knight.state == Knight.State.RETREAT and knight.direction > 0, "recognises an approaching player")
	await place(1080, 1080)
	player.global_position = knight.global_position + Vector2.UP * 285
	player.velocity.y = 410
	knight.profile.slam_retreat = 1
	await press(&"ability_2")
	await frames(9)
	check(knight.state == Knight.State.RETREAT, "incoming stone causes an ordinary retreat")
	await place(790, 1010)
	check(not knight.brain.can_step(1) or knight.brain.should_jump(1), "next step checks spikes")
	await place(475, 780)
	check(not knight.brain.can_step(1) and knight.brain.should_jump(1), "ordinary movement jumps the plate")
	var plate_presses: Array[bool] = []
	room.get_node("Mechanisms/Plate").pressed.connect(func(): plate_presses.append(true))
	knight.begin_move(Knight.State.APPROACH, 1.0, 300)
	await frames(7)
	check(knight.velocity.y < 0, "AI starts a normal jump before reaching the plate")
	await frames(48)
	check(knight.position.x > 640 and plate_presses.is_empty(), "AI crosses the plate without activating it")
	await place(475, 780)
	knight.profile.notice_projectile = 1
	var arrow: ArrowProjectile = (load("res://stages/stage_altar/arena_arrow.tscn") as PackedScene).instantiate()
	room.add_child(arrow)
	arrow.launch(knight.global_position + Vector2(170, -70), knight.global_position + Vector2(-300, -70), 650, 1)
	await frames(4)
	check(knight.velocity.y < 0, "incoming environmental arrow prompts physical evasion")
	arrow.queue_free()

	# Charge over the plate, then stand in its arrow lane during recovery.
	await place(405, 625)
	knight.profile.cancel_windup = 0
	var volleys: Array[bool] = []
	room.get_node("Mechanisms/Plate").pressed.connect(func(): volleys.append(true))
	var prior_hp := knight.health
	knight.begin_attack(false)
	await frames(105)
	check(not volleys.is_empty(), "a committed strike triggers the real pressure plate")
	check(knight.health < prior_hp, "pressure plate launches arrows that damage the knight")

	await place(1200, 545)
	await press(&"ability_2")
	await frames(60)
	check(not player.is_petrified() and player.health == player.max_health, "plate volley breaks stone without HP loss")
	# Start the lure on a fresh attempt, with no arrows from the volley in flight.
	phases.restart_current_phase()
	bind_room()

	await place(780, 650)
	knight.profile.cancel_windup = 0
	var before := knight.health
	await press(&"ability_1")
	player.position.x = origin.x + 1020
	knight.begin_attack(false)
	# Put the stored anchor behind the committed strike, then recall to it.
	await frames(20)
	await press(&"ability_1")
	await frames(27)
	check(knight.health < before and knight.state == Knight.State.STUNNED, "locked strike crosses spikes and takes environmental stun")
	# Each fresh physical entry can trigger the same spikes again.
	for _hit in Knight.MAX_HEALTH:
		if knight.health <= 0:
			break
		await place(780, 1020)
		knight.begin_attack(false)
		await frames(48)
	await frames(65)
	bind_room()
	check(knight.profile.phase == 3, "environment hits advance to final phase")


func phase_three() -> void:
	await check_spawn_pursuit()
	await check_platform_exits()
	await check_anticipation_and_riposte()
	await check_final_recovery_guard()
	await place(320, 210)
	knight.profile.dodge_chance = 1
	player.sprite.flip_h = false
	await press(&"attack")
	await frames(2)
	check(knight.state == Knight.State.DODGE and knight.dodge_cooldown > 0, "sword prompts a dedicated dodge with cooldown")
	var health := knight.health
	knight.take_environment_damage(1, room)
	check(knight.health == health - 1 and knight.state == Knight.State.STUNNED, "environment interrupts dedicated dodge")

	await place(370, 260)
	player.global_position = knight.global_position + Vector2.UP * 275
	player.velocity.y = 480
	await press(&"ability_2")
	await frames(8)
	check(knight.dodge_cooldown > 0 and knight.state != Knight.State.DODGE, "second imminent attack respects dodge cooldown")

	await place(370, 370)
	knight.dodge_cooldown = 0
	player.global_position = knight.global_position + Vector2.UP * 275
	player.velocity.y = 480
	await press(&"ability_2")
	var saw_dodge := false
	for _tick in 12:
		await process_frame
		saw_dodge = saw_dodge or knight.state == Knight.State.DODGE
	check(saw_dodge, "final phase can dodge a predicted slam")

	await place(1100, 1240)
	knight.dodge_cooldown = 0
	knight.guard_cooldown = 1.0
	knight.profile.counter_chance = 1
	player.sprite.flip_h = true
	await press(&"attack")
	await frames(17)
	check(knight.position.x > player.global_position.x - origin.x and knight.facing < 0 and knight.state == Knight.State.WINDUP, "dodge behind the attacker can start a telegraphed counter")

	await place(340, 790)
	knight.profile.ranged_chance = 1.0
	knight.ranged_cooldown = 0
	knight.brain.decide()
	check(knight.ranged and knight.state == Knight.State.WINDUP, "distance selects homing attack")
	var launcher := knight.get_node("Launcher")
	var count := launcher.get_child_count()
	var before_interrupt := knight.health
	player.global_position = knight.global_position + Vector2(82, 0)
	player.sprite.flip_h = true
	await press(&"attack")
	await frames(45)
	check(launcher.get_child_count() == count and not knight._shot_fired and knight.health < before_interrupt, "real sword interrupts ranged windup before release")

	await place(300, 750)
	await press(&"ability_2")
	knight.begin_attack(true)
	await frames(33)
	check(launcher.get_child_count() == count, "no shot before last attack frame")
	await frames(9)
	check(launcher.get_child_count() == count + 1, "one projectile released on last frame")
	knight.wait_and_watch(4.0)
	await frames(75)
	check(not player.is_petrified() and player.health == player.max_health, "real homing arrow shatters shell only")
	await place(300, 750)
	knight.begin_attack(true)
	await frames(45)
	knight.wait_and_watch(3.0)
	await frames(80)
	check(player.health == player.max_health - 1, "homing arrow damages an unprotected player")

	phases.restart_current_phase()
	bind_room()
	var mechanism := room.get_node("Mechanisms/Hoist")
	var rock := mechanism.get_node("Rock") as Area2D
	var rest := rock.position
	await place(1248, 1350)
	health = knight.health
	knight.begin_attack(false)
	await frames(43)
	check(mechanism.state != mechanism.State.READY, "knight sword cuts the load-bearing rope")
	await frames(64)
	check(knight.health < health, "falling boulder hits the knight")
	knight.wait_and_watch(4.0)
	await frames(175)
	check(mechanism.state == mechanism.State.READY and rock.position.is_equal_approx(rest), "hoist cooldown restores rope and rock")

	await place(1650, 1244)
	player.sprite.flip_h = false
	await press(&"attack")
	await frames(65)
	check(player.health == player.max_health - 1, "falling boulder damages a player in its footprint once")
	await frames(165)

	# Direct attacks can interrupt at the last HP. A trap must deliver the finish.
	knight.wait_and_watch(2.0, true)
	knight.receive_hit(20, player)
	check(knight.health == 1, "final HP reserved for an environmental hit")
	await place(990, 1410)
	await press(&"ability_1")
	player.global_position.x = origin.x + 1190
	knight.profile.cancel_windup = 0
	knight.begin_attack(false)
	await frames(24)
	await press(&"ability_1")
	player.sprite.flip_h = true
	await press(&"attack")
	await frames(12)
	check(mechanism.state != mechanism.State.READY, "player sword cuts rope")
	check(knight.facing == 1 and knight.position.x > 1030, "rewind lures the locked knight under the falling rock")
	await frames(130)
	check(stage.get_node("StageExits/Leave").visible and stage.get_node("FightHUD/Status").text.contains("已被击败"), "boulder wins fight and unlocks exit")


func check_spawn_pursuit() -> void:
	var phase := knight.profile.phase
	var bar: ProgressBar = stage.get_node("FightHUD/Status/HealthBar")
	check(knight.health == 6 and bar.value == 6 and bar.max_value == 6, "phase %d starts with a single six-point health bar" % phase)
	player.respawn(stage.get_spawn_point(&"BossRoom").global_position)
	var spawn_x := knight.global_position.x
	var idle_frames := 0
	var longest_idle := 0
	var landed_sword := false
	for _i in 420:
		await process_frame
		var distance := absf(player.global_position.x - knight.global_position.x)
		if knight.state == Knight.State.IDLE and distance > knight.profile.melee_reach + knight.profile.lunge_distance:
			idle_frames += 1
			longest_idle = maxi(longest_idle, idle_frames)
		else:
			idle_frames = 0
		if knight.hit_target and not knight.ranged:
			landed_sword = true
			break
	check(longest_idle < 12, "phase %d keeps moving or attacking at a distance" % phase)
	check(spawn_x - knight.global_position.x > 500 and landed_sword and player.health < player.max_health,
		"phase %d closes from spawn and strikes a stationary player with default settings" % phase)
	phases.restart_current_phase()
	bind_room()


func check_platform_exits() -> void:
	var phase := knight.profile.phase
	var cases := [[^"WestLedge", 0], [^"EastLedge", 0], [^"WestLedge", 335]]
	if phase == 3:
		cases.append([^"Mechanisms/MovingPlatform", 0])
	for sample in cases:
		phases.restart_current_phase()
		bind_room()
		var platform: Node2D = room.get_node(sample[0])
		if platform is MovingPlatform:
			await frames(104)
		knight.global_position = platform.global_position - Vector2(0, 12)
		knight.velocity = Vector2.ZERO
		knight.wait_and_watch(2.0)
		player.respawn(Vector2(knight.global_position.x + sample[1], origin.y - 2))
		await frames(6)
		check(knight.is_on_floor() and knight.position.y < -120, "starts on %s" % sample[0])
		knight.wait_and_watch(0.0)
		var came_down := false
		for tick in 180:
			await process_frame
			if knight.is_on_floor() and absf(knight.position.y) < 12.0:
				came_down = true
				break
		check(came_down and knight.health == Knight.MAX_HEALTH,
			"phase %d leaves %s for the safe lower floor (offset %d)" % [phase, sample[0], sample[1]])
	phases.restart_current_phase()
	bind_room()


func check_anticipation_and_riposte() -> void:
	await place(1100, 1220)
	knight.profile.anticipate_guard = 1.0
	knight.profile.parry_counter_chance = 1.0
	Input.action_press(&"move_left")
	await frames(8)
	Input.action_release(&"move_left")
	check(knight.state == Knight.State.GUARD and not player.is_attacking(), "reads the approach and guards before the sword starts")
	var hp := knight.health
	await press(&"attack")
	await frames(2)
	check(knight.health == hp and knight._parried and player._sword_recovery_left > 0.0,
		"a confirmed frontal parry deflects the real sword into recovery")
	await press(&"attack")
	check(not player.is_attacking(), "an immediate second swing cannot cancel sword recoil")
	var countered := false
	for tick in 50:
		await process_frame
		countered = countered or (knight.state == Knight.State.WINDUP and knight._riposte)
	check(countered and player.health < player.max_health, "telegraphed riposte lands on an attacker who stays put")

	# Recall behind the guard during the short blade recoil.
	await place(1100, 990)
	await press(&"ability_1")
	player.global_position = origin + Vector2(1190, -2)
	player.sprite.flip_h = true
	knight.begin_guard()
	await press(&"attack")
	await press(&"ability_1")
	var opening := false
	for tick in 15:
		await process_frame
		opening = opening or knight.state == Knight.State.THINK
	check(player.global_position.x < knight.global_position.x and opening and player.health == player.max_health,
		"rewind during sword recoil evades the riposte and leaves a punish window")

	await place(1100, 1010)
	knight.begin_guard()
	player.sprite.flip_h = false
	hp = knight.health
	await press(&"attack")
	await frames(3)
	check(knight.health == hp - 1 and knight.sprite.animation == &"hurt", "sword behind the defense pose breaks guard")
	knight.begin_guard()
	knight.take_environment_damage(1, room)
	check(knight.health == hp - 2 and knight.state == Knight.State.STUNNED, "arena damage bypasses an active guard")
	phases.restart_current_phase()
	bind_room()


func check_stairs_and_deep_drop() -> void:
	var stairs := StaticBody2D.new()
	room.add_child(stairs)
	# Three adjoining solid treads above the actual arena floor.
	for index in 3:
		var height := 66.0 * (3 - index)
		var surface := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = Vector2(170, height)
		surface.shape = box
		surface.position = Vector2(680 + 170 * index, -height / 2.0)
		stairs.add_child(surface)
	knight.global_position = origin + Vector2(680, -200)
	knight.velocity = Vector2.ZERO
	player.respawn(origin + Vector2(1280, -2))
	knight.wait_and_watch(0.12)
	var visited := {}
	for tick in 230:
		await process_frame
		if knight.is_on_floor():
			visited[roundi(knight.position.y)] = true
		if knight.hit_target:
			break
	check(visited.has(-132) and visited.has(-66) and visited.has(0) and knight.hit_target,
		"walks down each solid tread and resumes melee on the lower floor")
	# The same stairs now end high above the floor. Stop at the last lip.
	stairs.position.y -= 450
	knight.global_position = origin + Vector2(1020, -519)
	knight.velocity = Vector2.ZERO
	knight.wait_and_watch(0.12)
	await frames(155)
	check(knight.is_on_floor() and knight.position.y < -500, "declines a drop beyond the safe landing depth")
	phases.restart_current_phase()
	bind_room()


func check_final_recovery_guard() -> void:
	await place(1100, 1190)
	knight.profile.frontal_guard = 1.0
	knight.profile.cancel_windup = 0.0
	knight.begin_attack(false)
	for tick in 70:
		await process_frame
		if knight.state == Knight.State.RECOVERY and knight.sprite.frame == 2:
			break
	check(knight.hit_target, "third-phase sword connected before covering recovery")
	player.respawn(knight.global_position + Vector2(90, 0))
	player.sprite.flip_h = true
	await press(&"attack")
	await frames(2)
	check(knight._parried and knight.sprite.animation == &"defense" and knight.health == Knight.MAX_HEALTH,
		"final phase can cover the end of a successful attack")
	await place(1100, 1190)
	knight.begin_attack(false)
	player.global_position.x += 340
	await frames(66)
	player.respawn(knight.global_position + Vector2(90, 0))
	player.sprite.flip_h = true
	knight.guard_cooldown = 0.0
	await press(&"attack")
	await frames(2)
	check(knight.health == Knight.MAX_HEALTH - 1 and knight.state == Knight.State.STUNNED,
		"third-phase whiff is punishable even with the guard ready")
	phases.restart_current_phase()
	bind_room()


func check_crossing_and_sword_feedback() -> void:
	await place(725, 610)
	Input.action_press(&"move_right")
	await frames(45)
	Input.action_release(&"move_right")
	check(player.global_position.x > knight.global_position.x + 80 and is_equal_approx(knight.position.x, 725),
		"player walks through the knight without pushing either body")
	await place(660, 770)
	knight.begin_move(Knight.State.APPROACH, 1.0, 240)
	await frames(36)
	check(knight.global_position.x > player.global_position.x + 80 and is_equal_approx(player.global_position.x - origin.x, 770),
		"knight walks through a stationary player")
	await place(700, 700)
	player.global_position = knight.global_position + Vector2.UP * 290
	player.velocity.y = 450
	await press(&"ability_2")
	await frames(36)
	check(knight.health == Knight.MAX_HEALTH - 2, "the direct crush and its landing wave count as a single slam")
	phases.restart_current_phase()
	bind_room()
	await place(700, 800)
	player.global_position.y = knight.global_position.y - 290
	player.velocity.y = 450
	await press(&"ability_2")
	await frames(36)
	check(knight.health == Knight.MAX_HEALTH - 1, "the landing wave still damages a nearby knight missed by the falling statue")
	phases.restart_current_phase()
	bind_room()
	await place(700, 790)
	player.sprite.flip_h = true
	knight.profile.frontal_guard = 1.0
	var hp := knight.health
	var material := knight.sprite.material as ShaderMaterial
	knight.begin_attack(false)
	await press(&"attack")
	await frames(3)
	check(knight.health == hp and knight.sprite.animation == &"defense" and material.get_shader_parameter(&"flash_color") == Knight.GUARD_COLOR,
		"frontal parry replaces the windup with the defense pose and gives a distinct flash")

	await place(700, 790)
	player.sprite.flip_h = true
	await press(&"attack")
	await frames(3)
	check(knight.health == hp - 1 and knight.sprite.animation == &"hurt" and material.get_shader_parameter(&"flash_color") == Knight.HURT_COLOR and material.get_shader_parameter(&"flash_amount") > 0,
		"real frontal sword outside the guard window takes HP and starts the red hurt pose")
	# Keep the knight in a real environmental stun long enough for two separate player swings.
	phases.restart_current_phase()
	bind_room()
	await place(700, 790)
	knight.take_environment_damage(Knight.MAX_HEALTH - 2, room)
	player.sprite.flip_h = true
	await press(&"attack")
	await frames(25)
	check(knight.health == 1 and knight.state == Knight.State.STUNNED and not knight._retreat_after_stun,
		"one swing damages once during environmental stun without ending the opening")
	material = knight.sprite.material
	check(is_zero_approx(material.get_shader_parameter(&"flash_amount")), "hit flash returns to normal")
	await press(&"attack")
	await frames(3)
	check(knight.health == 0 and knight.sprite.animation == &"hurt" and material.get_shader_parameter(&"flash_amount") > 0,
		"second sword in the same opening restarts damage feedback on the finishing hit")
	phases.restart_current_phase()
	bind_room()


func check_stage_entry() -> void:
	# Exercise the actual menu, gate wiring, checkpoint and camera as a fresh run.
	stage.queue_free()
	player.queue_free()
	await frames(2)
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	main._open_debug_scene_picker()
	main._load_debug_scene(load("res://stages/stage_altar.tscn"))
	await frames(100)
	var altar: StageTemplate = main._stage
	var actor: Player = main.player
	check(altar != null and actor.is_on_floor(), "menu loads the altar at its original entrance")
	Input.action_press(&"move_left")
	await frames(60)
	Input.action_release(&"move_left")
	await frames(100)
	var area: CameraEventTrigger = altar.get_node("CameraEvents/ArenaCamera")
	var marker := altar.get_spawn_point(&"BossRoom")
	check(area.contains_point(actor.global_position) and actor.is_on_floor(), "walking into the entrance places the player safely inside")
	check(actor.checkpoint_position.distance_to(marker.global_position) < 1, "checkpoint belongs to the boss room")
	check(area.boundary.get_world_bounds().grow(1.0).encloses(main._camera.get_view_bounds()), "camera confines the viewport to the altar room")
	var container: PhaseContainer = altar.get_node("PhaseContainer")
	var first := container.get_active_phase()
	main._return_to_checkpoint(true)
	await frames(10)
	check(container.get_active_phase() != first and container.get_active_phase().get_node("Knight").health == 6, "retry rebuilds the current encounter")
	var starting_health := actor.health
	await frames(240)
	check(actor.health < starting_health, "knight reaches the idle player after retry through the real menu and gate")
