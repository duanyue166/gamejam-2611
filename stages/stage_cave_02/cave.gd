extends StageTemplate

enum ReservoirStep { AT_A, TO_B, AT_B, DRAINING_TO_MID, AT_C, TO_D, AT_D, DRAINING_TO_LOW, COMPLETE }
enum ReservoirLevel { HIGH, MID, LOW }

const DRAIN_DURATION := 3.2
const RESERVOIR_STATE_ID := "cave_02.reservoir"

@onready var _pool: WaterVolume = $Reservoir/Pool
@onready var _ship_route: MovingPlatform = $Reservoir/Ship/MovingPlatform
@onready var _raft: WoodenRaft = $Reservoir/Ship/MovingPlatform/WoodenRaft
@onready var _ship_button: InteractButton = $Reservoir/Ship/MovingPlatform/WoodenRaft/InteractButton
@onready var _pool_down_1: InteractButton = $Reservoir/PoolDown1
@onready var _pool_down_2: InteractButton = $Reservoir/PoolDown2
@onready var _stone: RollingRock = $RollingGallery/Boulder
@onready var _boulder_release: InteractButton = $RollingGallery/Release
@onready var _east_lift: MovingPlatform = $Reservoir/Lift
@onready var _echo: Timer = $Resonance/Echo
@onready var _low_lever: InteractButton = $Resonance/Low/Lever
@onready var _high_lever: InteractButton = $Resonance/High/Lever
@onready var _high_lever_visual: VisibilityTransition2D = $Resonance/High/Lever/Visual
@onready var _water_sfx_area: Area2D = $SFXArea/WaterSFX
@onready var _water_flow_sound: AudioStreamPlayer = $SFXArea/WaterSFX/WaterFlowSound

var _player: Player
var _player_support: RigidBodySupport
var _reservoir_step: ReservoirStep = ReservoirStep.AT_A
var _drain: Tween
var _boulder_reached_chute := false
var _resonance_open := false
var _east_lift_raised := false
var _visited_checkpoints: Dictionary[CheckpointTrigger, bool] = {}


func _ready() -> void:
	super()
	_high_lever_visual.effect = PaperFlipEffect.new()
	_high_lever_visual.set_revealed_immediately(false)
	$Reservoir/StoneGateUp.opened.connect(_start_drain_to_mid)
	$Reservoir/StoneGateLow.opened.connect(_start_drain_to_low)
	_restore_reservoir()
	# Let the boulder settle against the closed gate under gravity.
	_stone.roll()
	checkpoint_returned.connect(_reset_transient_mechanisms)
	for post in get_checkpoint_triggers():
		post.checkpoint_reached.connect(_light_checkpoint.bind(post))
	_open_direct_preview.call_deferred()


func on_enter(player: Player) -> void:
	_player = player
	_player_support = player.get_node(^"RigidBodySupport")


func _physics_process(_delta: float) -> void:
	var should_play := false
	if is_instance_valid(_player) and _pool.position.y < $Reservoir/WaterLow.position.y:
		for body in _water_sfx_area.get_overlapping_bodies():
			if Player.from_body(body) == _player:
				should_play = true
				break
	if should_play == _water_flow_sound.playing:
		return
	if should_play:
		_water_flow_sound.play()
	else:
		_water_flow_sound.stop()


func _open_direct_preview() -> void:
	if get_tree().current_scene == self:
		var main := (load("res://main.tscn") as PackedScene).instantiate()
		main.set(&"main_scene", load(scene_file_path))
		get_tree().change_scene_to_node(main)


func _light_checkpoint(player: Player, _position: Vector2, post: CheckpointTrigger) -> void:
	if _visited_checkpoints.has(post):
		return
	_visited_checkpoints[post] = true
	post.get_node(^"Crystal").modulate = Color("#b1f6d6")
	if player.health < player.max_health:
		player.health += 1
		player.health_changed.emit(player.health, player.max_health)


func _reset_transient_mechanisms() -> void:
	for rockfall in get_tree().get_nodes_in_group(&"cave_02_rockfalls"):
		if is_ancestor_of(rockfall):
			rockfall.reset()
	if not _boulder_reached_chute and not _boulder_release.can_interact:
		_stone.reset()
		$RollingGallery/Gate.reset()
		_stone.roll()
		_boulder_release.can_interact = true
	_close_resonance_window()
	_east_lift.reset_to_start()
	_east_lift_raised = false
	match _reservoir_step:
		ReservoirStep.AT_A, ReservoirStep.TO_B, ReservoirStep.AT_B:
			_reset_ship_to_departure(ReservoirStep.AT_A)
		ReservoirStep.AT_C, ReservoirStep.TO_D, ReservoirStep.AT_D:
			_reset_ship_to_departure(ReservoirStep.AT_C)
		ReservoirStep.DRAINING_TO_MID, ReservoirStep.DRAINING_TO_LOW:
			_restore_reservoir()


func _restore_reservoir() -> void:
	if _drain != null:
		_drain.kill()
		_drain = null
	_pool.surface_velocity_y = 0.0
	var saved_level: int = WorldState.get_object_state(RESERVOIR_STATE_ID).get("level", ReservoirLevel.HIGH)
	if saved_level == ReservoirLevel.HIGH:
		_pool.position.y = $Reservoir/WaterHigh.position.y
		_reset_ship_to_departure(ReservoirStep.AT_A)
		return

	$Reservoir/StoneGateUp.restore_open()
	_enable_east_dock_step()
	if saved_level == ReservoirLevel.MID:
		_pool.position.y = $Reservoir/WaterMid.position.y
		_finish_mid_drain()
		_raft.reset_to(Vector2(_ship_route.anchor_a.global_position.x, _pool.global_position.y))
		return

	$Reservoir/StoneGateLow.restore_open()
	_pool.position.y = $Reservoir/WaterLow.position.y
	# Let the raft settle on the drained west side from its last dock.
	_ship_route.anchor_a = $Reservoir/Ship/D
	_ship_route.reset_to_start()
	_raft.reset_to(_ship_route.anchor_a.global_position)
	_set_reservoir_step(ReservoirStep.COMPLETE)


func _reset_ship_to_departure(step: ReservoirStep) -> void:
	_ship_route.reset_to_start()
	_raft.reset_to(Vector2(_ship_route.anchor_a.global_position.x, _pool.global_position.y))
	_set_reservoir_step(step)


func _set_reservoir_step(step: ReservoirStep) -> void:
	_reservoir_step = step
	_ship_button.can_interact = step == ReservoirStep.AT_A or step == ReservoirStep.AT_C
	_ship_button.interaction_text = "开船去西岸" if step == ReservoirStep.AT_C else "开船去东岸"
	_pool_down_1.can_interact = step == ReservoirStep.AT_B
	_pool_down_2.can_interact = step == ReservoirStep.AT_D


func _on_ship_button_finished() -> void:
	if not is_instance_valid(_player_support) or _player_support.supporting_raft != _raft:
		return
	match _reservoir_step:
		ReservoirStep.AT_A:
			_set_reservoir_step(ReservoirStep.TO_B)
		ReservoirStep.AT_C:
			_set_reservoir_step(ReservoirStep.TO_D)
		_:
			return
	_ship_route.move_on()


func _on_ship_arrived() -> void:
	match _reservoir_step:
		ReservoirStep.TO_B:
			_set_reservoir_step(ReservoirStep.AT_B)
		ReservoirStep.TO_D:
			_set_reservoir_step(ReservoirStep.AT_D)


func _on_pool_down_1_finished() -> void:
	_set_reservoir_step(ReservoirStep.DRAINING_TO_MID)
	_save_reservoir_checkpoint(_pool_down_1, ReservoirLevel.MID)
	$Reservoir/StoneGateUp.start_opening()


func _enable_east_dock_step() -> void:
	$Reservoir/EastDockStep.show()
	$Reservoir/EastDockStep/CollisionShape2D.disabled = false


func _start_drain_to_mid() -> void:
	_enable_east_dock_step()
	_lower_water($Reservoir/WaterMid.position.y, _finish_mid_drain)


func _finish_mid_drain() -> void:
	_ship_route.anchor_a = $Reservoir/Ship/C
	_ship_route.anchor_b = $Reservoir/Ship/D
	_ship_route.reset_to_start()
	_set_reservoir_step(ReservoirStep.AT_C)


func _on_pool_down_2_finished() -> void:
	_set_reservoir_step(ReservoirStep.DRAINING_TO_LOW)
	_save_reservoir_checkpoint(_pool_down_2, ReservoirLevel.LOW)
	$Reservoir/StoneGateLow.start_opening()


func _start_drain_to_low() -> void:
	_lower_water($Reservoir/WaterLow.position.y, _set_reservoir_step.bind(ReservoirStep.COMPLETE))


func _save_reservoir_checkpoint(lever: InteractButton, level: ReservoirLevel) -> void:
	# The checkpoint commits the target level even if the drain animation is interrupted.
	WorldState.set_object_state(RESERVOIR_STATE_ID, {"level": level})
	if is_instance_valid(_player):
		_player.set_checkpoint(lever.global_position)


func _lower_water(level: float, on_finished: Callable) -> void:
	_drain = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_drain.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_drain.tween_method(_set_water_height, _pool.position.y, level, DRAIN_DURATION)
	_drain.finished.connect(func() -> void:
		_drain = null
		_pool.surface_velocity_y = 0.0
		on_finished.call()
	)


func _set_water_height(level: float) -> void:
	var previous_height := _pool.global_position.y
	_pool.position.y = level
	_pool.surface_velocity_y = (_pool.global_position.y - previous_height) / get_physics_process_delta_time()


func _toggle_east_lift() -> void:
	_east_lift_raised = not _east_lift_raised
	if _east_lift_raised:
		_east_lift.move_on()
	else:
		_east_lift.move_back()


func _on_boulder_release_activated() -> void:
	_boulder_release.can_interact = false
	$RollingGallery/Gate.start_opening()


func _on_boulder_gate_opened() -> void:
	# The resting boulder can sleep while it is blocked by the gate.
	_stone.sleeping = false


func _set_boulder_chute_pressed(pressed: bool) -> void:
	if pressed:
		_boulder_reached_chute = true
	var collider: CollisionShape2D = $RollingGallery/BoulderChute/PlayerSupport/CollisionShape2D
	var shape: RectangleShape2D = collider.shape
	var compressed_ratio := float(PressurePlate.STONE_PRESSED.get_height()) / PressurePlate.STONE_IDLE.get_height()
	collider.position.y = shape.size.y * (1.0 - compressed_ratio) if pressed else 0.0


func _on_low_crystal_activated() -> void:
	if _resonance_open:
		return
	_echo.start()
	_high_lever.can_interact = true
	_high_lever_visual.appear()


func _on_high_crystal_activated() -> void:
	if _echo.is_stopped() or _resonance_open:
		return
	_resonance_open = true
	_low_lever.can_interact = false
	_close_resonance_window()
	$Resonance/Gate.open()


func _close_resonance_window() -> void:
	_echo.stop()
	_high_lever.can_interact = false
	_high_lever_visual.disappear()
