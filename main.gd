extends Node

enum Activity { MAIN_MENU, PLAYING, PAUSED, DEAD, CHANGING_STAGE, PLAYING_DIALOGUE, RETURNING_TO_CHECKPOINT, PLAYING_CUTSCENE, PLAYING_CREDITS }

const DebugUI := preload("res://debug_ui.gd")
const DebugMenu := preload("res://ui/debug_load_scene.gd")
const DEBUG_BALL := preload("res://debug_ball.tscn")
const CameraEventSceneEdits := preload("res://camera/camera_event_scene_edits.gd")
const FIRST_FOREST_STAGE := "res://stages/stage_forest_01.tscn"
const INTRO_SCENE_PATH := "res://stages/stage_intro.tscn"
const END_SCENE_PATH := "res://stages/stage_end.tscn"
const CREDITS_SCENE_PATH := "res://ui/credits.tscn"
const Credits := preload("res://ui/credits.gd")

@export var main_scene: PackedScene
@export var initial_spawn: StringName = StageTemplate.DEFAULT_SPAWN
@export var main_menu_bgm: AudioStream
@export var failure_bgm: AudioStream
@export var start_in_stage := false

@onready var player: Player = $Player
@onready var _stage_container: Node2D = $StageContainer
@onready var _gameplay_ui: GameplayUI = $GameplayUI
@onready var _dialogue_ui: DialogueUI = $DialogueUI
@onready var _cutscene_player: CutscenePlayer = $CutscenePlayer
@onready var _stage_transition: AnimationPlayer = $StageTransition/AnimationPlayer
@onready var _menu_ui: MenuUI = $MenuUI
@onready var _debug_menu: DebugMenu = $DebugMenu
@onready var _debug_ui: DebugUI = $DebugUI
@onready var _camera: CameraController = $CameraController

var _stage: StageTemplate
var _stage_scene: PackedScene
var _arrival_spawn_id: StringName
var _checkpoint_return_pending := false
var _activity_before_pause := Activity.PLAYING
var _activity := Activity.MAIN_MENU:
	set(value):
		_activity = value
		if is_instance_valid(_gameplay_ui):
			_gameplay_ui.set_pause_state(value == Activity.PAUSED,
				value in [Activity.PLAYING, Activity.PLAYING_DIALOGUE, Activity.PAUSED])
		if is_instance_valid(_debug_menu):
			_debug_menu.set_available(value == Activity.MAIN_MENU)
		if is_instance_valid(_debug_ui):
			_debug_ui.set_stage_actions(value == Activity.PLAYING, _can_restart_stage())


func _ready() -> void:
	#get_tree().debug_collisions_hint = true
	
	player.health_changed.connect(_gameplay_ui.set_health)
	_gameplay_ui.set_health(player.health, player.max_health)
	_gameplay_ui.pause_toggled.connect(_toggle_pause)
	_gameplay_ui.set_pause_state(false, false)
	player.inventory_changed.connect(_update_inventory_ui)
	CurseQuest.objective_changed.connect(_gameplay_ui.set_objective)
	player.item_added.connect(AudioManager.sfx.play_event.bind(&"item_obtained"))
	player.attack_started.connect(AudioManager.sfx.play_event.bind(&"sword_swing"))
	_update_inventory_ui()
	player.died.connect(_on_player_died)
	player.rewound.connect(func(_from_position: Vector2) -> void: _camera.snap_to_target())
	player.checkpoint_return_requested.connect(_on_checkpoint_return_requested)
	_menu_ui.start_requested.connect(_start_game)
	_menu_ui.pause_toggled.connect(_toggle_pause)
	_menu_ui.restart_requested.connect(_restart_stage.bind(true))
	_menu_ui.revive_requested.connect(_return_to_checkpoint.bind(true))
	_menu_ui.quick_respawn_requested.connect(_on_quick_respawn_requested)
	_menu_ui.main_menu_requested.connect(_return_to_main_menu)
	_dialogue_ui.set_text_speed(_menu_ui.get_text_speed())
	_menu_ui.text_speed_changed.connect(_dialogue_ui.set_text_speed)
	_cutscene_player.can_start = _can_start_cutscene
	_cutscene_player.cutscene_started.connect(_on_cutscene_started)
	_cutscene_player.cutscene_finished.connect(_on_cutscene_finished)
	_debug_menu.picker_requested.connect(_open_debug_scene_picker)
	_debug_menu.picker_closed.connect(_close_debug_scene_picker)
	_debug_menu.scene_requested.connect(_load_debug_scene)
	_debug_menu.set_available(true)
	_debug_ui.spawn_teleport_requested.connect(_debug_teleport_to_spawn)
	_debug_ui.position_teleport_requested.connect(_debug_teleport_to_position)
	_debug_ui.ball_placement_requested.connect(_debug_place_ball)
	_debug_ui.reload_stage_requested.connect(_restart_stage)
	_debug_ui.respawn_requested.connect(_return_to_checkpoint.bind(true))
	_debug_ui.set_stage_actions(false, false)
	_show_main_menu()
	if start_in_stage:
		_start_game.call_deferred()


func _update_inventory_ui() -> void:
	var items := player.get_inventory_items()
	CurseQuest.sync_inventory_items(items)
	_gameplay_ui.set_inventory(items)
	_gameplay_ui.set_objective(CurseQuest.get_objective_text())


## Serializable progress for the current run.
func capture_session_progress() -> Dictionary:
	return {
		"world": WorldState.capture_snapshot(),
		"inventory": player.capture_inventory(),
		"curse_quest": CurseQuest.capture_progress(),
	}


func _show_main_menu() -> void:
	EventSequenceContext.set_scene_paused(get_tree(), true)
	AudioManager.bgm.discard_paused_music()
	AudioManager.bgm.set_ducked(false)
	_play_bgm(main_menu_bgm)
	_gameplay_ui.hide()
	_menu_ui.show_main_menu()


func _start_game() -> void:
	_enter_stage_from_menu(main_scene, initial_spawn, {}, true)


func play_cutscene(data: CutsceneData) -> bool:
	return _cutscene_player.play_cutscene(data)


## Call after the final battle dialogue has finished.
func play_credits() -> void:
	if not _can_start_cutscene():
		return
	_activity = Activity.PLAYING_CREDITS
	_show_credits.call_deferred()


func _show_credits(show_ending := true) -> void:
	if _activity != Activity.PLAYING_CREDITS:
		return
	EventSequenceContext.set_scene_paused(get_tree(), true)
	AudioManager.sfx.stop_gameplay()
	AudioManager.bgm.stop_music(0.3)
	await _fade_out()
	if show_ending:
		await _play_story_stage(END_SCENE_PATH)
	var scene := load(CREDITS_SCENE_PATH) as PackedScene
	var credits := scene.instantiate() as Credits
	add_child(credits)
	await credits.finished
	remove_child(credits)
	credits.queue_free()
	await _finish_return_to_main_menu()


func _play_story_stage(path: String) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var story := scene.instantiate() as CutscenePlayer
	add_child(story)
	if story.dialogue_ui != null:
		story.dialogue_ui.set_text_speed(_menu_ui.get_text_speed())
	await story.cutscene_finished
	remove_child(story)
	story.queue_free()


func _can_start_cutscene() -> bool:
	return _activity == Activity.PLAYING and not _dialogue_ui.is_playing()


func _on_cutscene_started() -> void:
	_activity = Activity.PLAYING_CUTSCENE


func _on_cutscene_finished(_completed: bool) -> void:
	if _activity == Activity.PLAYING_CUTSCENE:
		_activity = Activity.PLAYING


func _open_debug_scene_picker() -> void:
	if _activity != Activity.MAIN_MENU or not OS.is_debug_build():
		return
	_menu_ui.set_input_enabled(false)
	_debug_menu.show_picker()


func _close_debug_scene_picker() -> void:
	_menu_ui.set_input_enabled(true)


func _load_debug_scene(scene: PackedScene) -> void:
	if _activity != Activity.MAIN_MENU or not _debug_menu.is_picker_open() or scene == null:
		return
	match scene.resource_path:
		CREDITS_SCENE_PATH:
			_activity = Activity.PLAYING_CREDITS
			_show_credits.call_deferred(false)
		END_SCENE_PATH:
			_activity = Activity.PLAYING_CUTSCENE
			_preview_ending.call_deferred()
		_:
			_enter_stage_from_menu(scene, StageTemplate.DEFAULT_SPAWN)


func _preview_ending() -> void:
	AudioManager.bgm.stop_music(0.3)
	await _fade_out()
	await _play_story_stage(END_SCENE_PATH)
	await _finish_return_to_main_menu()


func _enter_stage_from_menu(
	scene: PackedScene, spawn_id: StringName, progress: Dictionary = {}, show_intro := false
) -> void:
	if _activity != Activity.MAIN_MENU:
		return
	var stage := _instantiate_stage(scene, spawn_id)
	if stage == null:
		if _debug_menu.is_picker_open():
			_debug_menu.show_load_error()
		return
	_activity = Activity.CHANGING_STAGE
	# Pickups and world objects read the restored state when they enter the tree.
	WorldState.restore_snapshot(progress.get("world", {}))
	CurseQuest.restore_progress(progress.get("curse_quest", {}))
	var inventory: Array = progress.get("inventory", [])
	if CurseQuest.altar_ritual_completed:
		inventory = inventory.filter(func(item_id: Variant) -> bool:
			return not CurseQuest.INGREDIENTS_BY_ID.has(item_id)
		)
	player.restore_inventory(inventory)
	if show_intro:
		AudioManager.bgm.stop_music(0.3)
	await _fade_out()
	_menu_ui.hide_menu()
	if show_intro:
		await _play_story_stage(INTRO_SCENE_PATH)
	_mount_stage(stage, scene, spawn_id, true)
	_gameplay_ui.show()
	await _fade_in()
	_resume_game()


func _toggle_pause() -> void:
	if is_instance_valid(_debug_ui) and _debug_ui.handle_camera_event_cancel():
		return
	match _activity:
		Activity.PLAYING, Activity.PLAYING_DIALOGUE:
			# The dialogue request sets the activity before the UI opens on a deferred call.
			if _activity == Activity.PLAYING_DIALOGUE and not _dialogue_ui.visible:
				return
			_dialogue_ui.set_dialogue_paused(true)
			_activity_before_pause = _activity
			_activity = Activity.PAUSED
			EventSequenceContext.set_scene_paused(get_tree(), true)
			AudioManager.bgm.set_gameplay_paused(true)
			_menu_ui.show_pause_menu()
		Activity.PAUSED:
			_menu_ui.hide_menu()
			if _dialogue_ui.visible:
				_activity = _activity_before_pause
				AudioManager.bgm.set_gameplay_paused(false)
				EventSequenceContext.set_scene_paused(get_tree(), false)
				_dialogue_ui.set_dialogue_paused(false)
			else:
				_resume_game()


func _resume_game() -> void:
	_activity = Activity.PLAYING
	AudioManager.bgm.set_gameplay_paused(false)
	EventSequenceContext.set_scene_paused(get_tree(), false)
	AudioManager.bgm.set_ducked(false)


func _can_restart_stage() -> bool:
	return _stage != null and _activity in [Activity.PLAYING, Activity.PAUSED, Activity.DEAD]


func _restart_spawn_id() -> StringName:
	if _stage.get_spawn_point(StageTemplate.DEFAULT_SPAWN) != null:
		return StageTemplate.DEFAULT_SPAWN
	return _arrival_spawn_id


func _restart_stage(from_checkpoint := false) -> void:
	if not _can_restart_stage():
		return
	var keep_checkpoint := from_checkpoint or _activity == Activity.DEAD
	var spawn_id := _arrival_spawn_id if keep_checkpoint else _restart_spawn_id()
	var scene := _stage_scene
	var stage := _instantiate_stage(scene, spawn_id)
	if stage == null:
		return
	_mount_stage(stage, scene, spawn_id, true, keep_checkpoint)
	_menu_ui.hide_menu()
	_resume_game()


func _on_quick_respawn_requested() -> void:
	if _activity in [Activity.PLAYING, Activity.DEAD]:
		get_viewport().set_input_as_handled()
		_return_to_checkpoint(true)


func _return_to_checkpoint(restore_health := false) -> void:
	if not _can_restart_stage():
		return
	if _activity == Activity.DEAD:
		_restart_stage()
		return
	_dialogue_ui.close_dialogue(false)
	_place_player_at_checkpoint(restore_health)
	_menu_ui.hide_menu()
	_resume_game()


func _place_player_at_checkpoint(restore_health: bool) -> void:
	_place_player(player.checkpoint_position, restore_health, player.checkpoint_trigger == null)
	_stage.notify_checkpoint_returned(player.checkpoint_trigger)


func _on_checkpoint_return_requested(damage: int) -> void:
	if _checkpoint_return_pending or _activity not in [Activity.PLAYING, Activity.PLAYING_DIALOGUE]:
		return
	if _activity == Activity.PLAYING:
		_activity = Activity.RETURNING_TO_CHECKPOINT
	# Teleport after the Area2D physics callback and coalesce overlapping dead zones.
	_checkpoint_return_pending = true
	_recover_from_dead_zone.call_deferred(damage)


func _recover_from_dead_zone(damage: int) -> void:
	# A deferred dialogue can fail to open and restore PLAYING before recovery runs.
	if _activity in [Activity.RETURNING_TO_CHECKPOINT, Activity.PLAYING_DIALOGUE, Activity.PLAYING]:
		_place_player_at_checkpoint(false)
		player.apply_dead_zone_damage(damage)
		# Restoring the player's collider after petrification can report an old overlap.
		await get_tree().physics_frame
	_checkpoint_return_pending = false
	if _activity == Activity.RETURNING_TO_CHECKPOINT:
		_activity = Activity.PLAYING


func _debug_teleport_to_spawn(spawn_id: StringName) -> void:
	if _activity != Activity.PLAYING:
		return
	var marker := _stage.get_spawn_point(spawn_id)
	if marker != null:
		_place_player(marker.global_position, false)


func _debug_teleport_to_position(viewport_position: Vector2) -> void:
	if _activity != Activity.PLAYING:
		return
	var world_position := player.get_canvas_transform().affine_inverse() * viewport_position
	_place_player(world_position, false, false)


func _debug_place_ball(viewport_position: Vector2, collision_layer: int, collision_mask: int) -> void:
	if _activity != Activity.PLAYING:
		return
	var actors := _stage.get_actor_container()
	var ball := DEBUG_BALL.instantiate() as RigidBody2D
	ball.collision_layer = collision_layer
	ball.collision_mask = collision_mask
	ball.position = actors.get_global_transform_with_canvas().affine_inverse() * viewport_position
	actors.add_child(ball)


func _return_to_main_menu() -> void:
	if _activity not in [Activity.PAUSED, Activity.DEAD]:
		return
	_activity = Activity.CHANGING_STAGE
	await _fade_out()
	await _finish_return_to_main_menu()


func _finish_return_to_main_menu() -> void:
	if _stage != null:
		player.reset_for_spawn()
		_unmount_stage()
		WorldState.reset()
		CurseQuest.reset()
		player.clear_inventory()
	_show_main_menu()
	await _fade_in()
	_activity = Activity.MAIN_MENU


func _fade_out() -> void:
	_menu_ui.set_input_enabled(false)
	_stage_transition.play(&"fade_out")
	await _stage_transition.animation_finished


func _fade_in() -> void:
	_stage_transition.play(&"fade_in")
	await _stage_transition.animation_finished
	_menu_ui.set_input_enabled(true)


func _on_player_died() -> void:
	_activity = Activity.DEAD
	# Fatal damage can be emitted by a physics callback.
	_show_death_menu.call_deferred()


func _show_death_menu() -> void:
	if _activity != Activity.DEAD:
		return
	EventSequenceContext.set_scene_paused(get_tree(), true)
	_cutscene_player.cancel_cutscene()
	AudioManager.bgm.play(failure_bgm, 0.0)
	_menu_ui.show_death_menu()


func _mount_stage(stage: StageTemplate, scene: PackedScene, spawn_id: StringName, restore_health: bool, keep_checkpoint := false) -> void:
	var spawn_position := player.checkpoint_position
	var checkpoint: CheckpointTrigger
	if keep_checkpoint and is_instance_valid(player.checkpoint_trigger) and _stage.is_ancestor_of(player.checkpoint_trigger):
		var checkpoint_path := _stage.get_path_to(player.checkpoint_trigger)
		checkpoint = stage.get_node_or_null(checkpoint_path) as CheckpointTrigger
	if _stage != null:
		_unmount_stage()

	_stage = stage
	_stage_scene = scene
	_arrival_spawn_id = spawn_id
	_stage_container.add_child(_stage)
	# Tile collisions are normally built at the end of the frame. Resolve them before spawning.
	for layer in _stage.find_children("*", "TileMapLayer", true, false):
		if layer.enabled and layer.collision_enabled:
			layer.update_internals()
	player.stage_actors = _stage.get_actor_container()
	var bounds := _stage.camera_boundary.get_world_bounds() if _stage.camera_boundary != null else Rect2()
	_camera.configure_stage(player, _stage.get_camera_event_triggers(), _stage.camera_profile, bounds, _stage.camera_fixed_point)
	_camera.draw_debug_overlay = _stage.camera_debug_overlay
	if not keep_checkpoint:
		spawn_position = _stage.get_spawn_point(spawn_id).global_position
	player.set_checkpoint(spawn_position, checkpoint)
	_place_player(spawn_position, restore_health, checkpoint == null)
	for gate in _stage.get_gates():
		gate.stage_change_requested.connect(_on_stage_change_requested)
	for trigger in _stage.get_dialogue_triggers():
		trigger.dialogue_requested.connect(_on_dialogue_requested.bind(trigger))
	for trigger in _stage.get_checkpoint_triggers():
		trigger.checkpoint_reached.connect(player.on_checkpoint_reached.bind(trigger))
	_play_bgm(_stage.bgm)
	_stage.on_enter(player)
	if scene.resource_path == FIRST_FOREST_STAGE:
		CurseQuest.mark_started()
	if keep_checkpoint:
		_stage.notify_checkpoint_returned(checkpoint)
	if is_instance_valid(_debug_ui):
		_debug_ui.set_camera_event_stage(_stage, _camera)
		_debug_ui.set_spawn_points(StageTemplate.collect_spawn_points(_stage).keys())


func _play_bgm(stream: AudioStream) -> void:
	if stream == null:
		AudioManager.bgm.stop_music()
	else:
		AudioManager.bgm.play(stream)


func _place_player(spawn_position: Vector2, restore_health: bool, snap_to_ground := true) -> void:
	if restore_health:
		player.respawn(spawn_position, snap_to_ground)
	else:
		player.global_position = spawn_position
		player.reset_for_spawn(snap_to_ground)
	for gate in _stage.get_gates():
		gate.suppress_arrival_overlap(player)
	_camera.snap_to_target()


func _unmount_stage() -> void:
	_cutscene_player.cancel_cutscene()
	_dialogue_ui.close_dialogue(false)
	AudioManager.sfx.stop_gameplay()
	if is_instance_valid(_debug_ui):
		_debug_ui.set_camera_event_stage(null, null)
	_camera.clear_stage()
	_stage.on_exit(player)
	player.stage_actors = null
	_stage_container.remove_child(_stage)
	_stage.queue_free()
	_stage = null
	_stage_scene = null


func _on_stage_change_requested(body: Player, stage_path: String, spawn_id: StringName) -> void:
	if _activity != Activity.PLAYING or body != player or player.health <= 0:
		return
	_activity = Activity.CHANGING_STAGE
	# Area2D emits during the physics flush. Pause and change the tree afterward.
	_change_stage.call_deferred(stage_path, spawn_id)


func _change_stage(stage_path: String, spawn_id: StringName) -> void:
	if _activity != Activity.CHANGING_STAGE:
		return
	var target_stage := ResourceLoader.load(stage_path, "PackedScene") as PackedScene
	if target_stage == null:
		push_error("Could not load stage exit target: %s" % stage_path)
		_activity = Activity.PLAYING
		return

	var same_stage := target_stage.resource_path == _stage_scene.resource_path
	var next_stage: StageTemplate
	var spawn: Marker2D
	if same_stage:
		spawn = _stage.get_spawn_point(spawn_id)
		if spawn == null:
			push_error("Spawn point '%s' not found in %s" % [spawn_id, stage_path])
			_activity = Activity.PLAYING
			return
	else:
		next_stage = _instantiate_stage(target_stage, spawn_id)
		if next_stage == null:
			_activity = Activity.PLAYING
			return

	var tree := get_tree()
	var was_paused := EventSequenceContext.is_scene_paused(tree)
	EventSequenceContext.set_scene_paused(tree, true)
	await _fade_out()

	if same_stage:
		_arrival_spawn_id = spawn_id
		_place_player(spawn.global_position, false)
	else:
		_mount_stage(next_stage, target_stage, spawn_id, false)

	await _fade_in()
	EventSequenceContext.set_scene_paused(tree, was_paused)
	_activity = Activity.PLAYING


func _on_dialogue_requested(body: Player, dialogue: DialogueData, trigger: DialogueTrigger) -> void:
	if _activity != Activity.PLAYING or body != player or player.health <= 0 or player.is_input_locked():
		return
	_activity = Activity.PLAYING_DIALOGUE
	player.set_dialogue_active(true)
	_play_dialogue.call_deferred(dialogue, trigger)


func _play_dialogue(dialogue: DialogueData, trigger: DialogueTrigger) -> void:
	if _activity != Activity.PLAYING_DIALOGUE:
		return
	if (
		not is_instance_valid(trigger)
		or not _stage.is_ancestor_of(trigger)
		or not _dialogue_ui.play_dialogue(dialogue)
	):
		player.set_dialogue_active(false)
		_activity = Activity.PLAYING
		return
	trigger.mark_interacted()
	var completed: bool = await _dialogue_ui.dialogue_finished
	player.set_dialogue_active(false)
	if not completed:
		return
	if is_instance_valid(trigger):
		trigger.mark_played()
		trigger.mark_finished(dialogue)
		CurseQuest.mark_dialogue_finished(dialogue)
	_activity = Activity.PLAYING


func _instantiate_stage(scene: PackedScene, spawn_id: StringName) -> StageTemplate:
	if scene == null:
		push_error("No initial stage configured.")
		return null

	var instance := CameraEventSceneEdits.instantiate_scene(scene)
	var stage := instance as StageTemplate
	if stage == null:
		if instance != null:
			instance.free()
		push_error("Stage scene must inherit StageTemplate: %s" % scene.resource_path)
		return null
	if stage.get_spawn_point(spawn_id) == null:
		stage.free()
		push_error("Spawn point '%s' not found in %s" % [spawn_id, scene.resource_path])
		return null
	CameraEventSceneEdits.apply_saved_overrides(stage)
	return stage
