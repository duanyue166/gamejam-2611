class_name EventSequenceContext
extends Node
## One sequence's temporary ownership. Custom scripts receive this object.

signal advanced(delta: float)
signal cancelled

const PAUSE_META := &"event_sequence_pause_state"
const PLATFORM_META := &"event_sequence_platform_owner"

var trigger: Area2D
var activator: Node2D
var player: Player
var camera: CameraController
var dialogue_ui: DialogueUI
var running := true
var error := ""

var _elapsed := 0.0
var _cleaned := false
var _process_modes: Dictionary[Node, int] = {}
var _cleanup_callbacks: Array[Callable] = []
var _motions: Dictionary[CharacterBody2D, EventActorMotion] = {}
var _platform_states: Dictionary[MovingPlatform, Dictionary] = {}
var _platform_jobs: Dictionary[MovingPlatform, Dictionary] = {}
var _dialogue_owned := false
var _dialogue_done := false
var _dialogue_completed := false
var _dialogue_input_lock := Node.new()
var _custom_done := false
var _custom_instances: Array[EventSequenceScript] = []


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -100
	add_child(_dialogue_input_lock)


## Main's menu/stage pauses and event pauses share ownership through this state.
static func _pause_state(tree: SceneTree) -> Dictionary:
	if not tree.has_meta(PAUSE_META):
		tree.set_meta(PAUSE_META, {"scene_paused": tree.paused, "owners": []})
	return tree.get_meta(PAUSE_META)


static func set_scene_paused(tree: SceneTree, paused: bool) -> void:
	var state := _pause_state(tree)
	state.scene_paused = paused
	tree.paused = paused or not state.owners.is_empty()
	PhysicsServer2D.set_active(not paused)


static func is_scene_paused(tree: SceneTree) -> bool:
	return bool(_pause_state(tree).scene_paused)


func set_game_paused(paused: bool) -> void:
	set_pause_owner(self, paused)
	_sync_process_modes()


static func set_pause_owner(owner: Node, paused: bool) -> void:
	var tree := owner.get_tree()
	var state := _pause_state(tree)
	state.owners.erase(owner)
	if paused:
		state.owners.append(owner)
	tree.paused = bool(state.scene_paused) or not state.owners.is_empty()
	# Controlled actors still need collision queries while the rest of the game is paused.
	PhysicsServer2D.set_active(not bool(state.scene_paused))


func is_suspended() -> bool:
	return is_scene_paused(get_tree())


func _physics_process(delta: float) -> void:
	if not running:
		return
	_sync_process_modes()
	if is_suspended():
		return
	_elapsed += delta
	_update_platform_jobs(delta)
	advanced.emit(delta)


## Awaitable delay that follows event time and stops on cancellation.
func wait(seconds: float) -> void:
	var until := _elapsed + maxf(seconds, 0.0)
	while running and _elapsed < until:
		await advanced


func resolve(path: NodePath) -> Node:
	return trigger.get_node_or_null(path) if not path.is_empty() else null


func keep_processing(node: Node) -> void:
	if not _process_modes.has(node):
		_process_modes[node] = node.process_mode
	_sync_process_modes()


func _sync_process_modes() -> void:
	var mode := Node.PROCESS_MODE_PAUSABLE if is_suspended() else Node.PROCESS_MODE_ALWAYS
	for node in _process_modes:
		if is_instance_valid(node) and node.process_mode != mode:
			node.process_mode = mode


func add_cleanup(callback: Callable) -> void:
	_cleanup_callbacks.append(callback)


## Register a node created by a custom script for removal after the sequence.
func track_node(node: Node) -> void:
	add_cleanup(func() -> void:
		if is_instance_valid(node):
			node.queue_free()
	)


func execute(action: EventAction) -> bool:
	match action.type:
		EventAction.Type.GAME_PAUSE:
			set_game_paused(action.paused)
		EventAction.Type.PLAYER_INPUT:
			if not is_instance_valid(player):
				return _fail("Player Input requires a player.")
			player.set_event_input_locked(self, action.paused)
		EventAction.Type.BACKGROUND_PAUSE:
			if not is_instance_valid(camera):
				return _fail("Background Pause requires a CameraController.")
			camera.set_background_paused(self, action.paused)
		EventAction.Type.MOVE:
			return await _move(action)
		EventAction.Type.CAMERA:
			if not is_instance_valid(camera):
				return _fail("Camera action requires a CameraController.")
			keep_processing(camera)
			if action.camera_operation == EventAction.CameraOperation.RESTORE:
				camera.clear_event_override(self)
			else:
				var event := resolve(action.camera_event) as CameraEventTrigger
				if event == null:
					return _fail("Camera Event must reference a CameraEventTrigger.")
				camera.set_event_override(self, event)
		EventAction.Type.DIALOGUE:
			return await play_dialogue(action.dialogue)
		EventAction.Type.CUTSCENE:
			return await _play_cutscene(action.cutscene)
		EventAction.Type.CUSTOM:
			return await _custom(action)
		EventAction.Type.WAIT:
			await wait(action.duration)
		EventAction.Type.CALL_METHOD:
			return _call_method(action)
	return running


func _move(action: EventAction) -> bool:
	var body := resolve(action.target) as Node2D
	if action.target.is_empty():
		body = player if is_instance_valid(player) else activator
	var points: Array[Node2D] = []
	var paths := action.waypoints.duplicate()
	paths.append(action.destination)
	for path in paths:
		var point := resolve(path) as Node2D
		if point == null or not point.is_inside_tree():
			return _fail("Every movement destination must reference a Node2D in the scene.")
		points.append(point)
	if body is MovingPlatform:
		return await _move_platform(body, action, points)
	if not body is CharacterBody2D:
		return _fail("Move requires a supported character or MovingPlatform.")
	var character := body as CharacterBody2D
	var motion: EventActorMotion = _motions.get(character)
	if motion == null:
		motion = EventActorMotion.new()
		add_child(motion)
		if not motion.start(character, self):
			motion.queue_free()
			return _fail("Character is unavailable, already controlled, or lacks event movement support.")
		_motions[character] = motion
	motion.move(action, points)
	if action.wait_for_completion:
		while running and not motion.done:
			await advanced
	return running


func _move_platform(platform: MovingPlatform, action: EventAction, points: Array[Node2D]) -> bool:
	if platform.has_meta(PLATFORM_META) and platform.get_meta(PLATFORM_META) != self:
		return _fail("Platform is already controlled by another sequence.")
	if not _platform_states.has(platform):
		_platform_states[platform] = {"speed": platform.move_speed, "curve": platform.move_curve,
			"target": platform.get_target_anchor(), "processing": platform.is_physics_processing()}
		platform.set_meta(PLATFORM_META, self)
		keep_processing(platform)
	platform.stop_moving()
	if action.move_speed > 0.0:
		platform.move_speed = action.move_speed
	if action.move_curve != null:
		platform.move_curve = action.move_curve
	var job := {"points": points, "index": 0, "elapsed": 0.0, "action": action, "done": false}
	_platform_jobs[platform] = job
	platform.move_to_anchor(points[0])
	if action.wait_for_completion:
		while running and not job.done:
			await advanced
	return running


func _update_platform_jobs(delta: float) -> void:
	for platform in _platform_jobs:
		var job: Dictionary = _platform_jobs[platform]
		if job.done:
			continue
		if not is_instance_valid(platform) or platform.is_queued_for_deletion():
			abort("The moving platform was removed.")
			return
		job.elapsed += delta
		var action: EventAction = job.action
		if action.timeout > 0.0 and job.elapsed >= action.timeout:
			abort("Platform could not reach its destination before the timeout.")
			return
		var point := job.points[job.index] as Node2D
		if not is_instance_valid(point) or not point.is_inside_tree():
			abort("The platform's destination was removed.")
			return
		if platform.get_target_anchor() != null:
			continue
		job.index += 1
		job.done = job.index >= job.points.size()
		if not job.done:
			platform.move_to_anchor(job.points[job.index])


func wait_for_movements() -> bool:
	while running:
		var pending := false
		for motion in _motions.values():
			pending = pending or not motion.done
		for job in _platform_jobs.values():
			pending = pending or not job.done
		if not pending:
			return true
		await advanced
	return false


func play_dialogue(data: DialogueData) -> bool:
	if not is_instance_valid(dialogue_ui) or data == null:
		return _fail("Dialogue action requires a DialogueUI and DialogueData.")
	while running and is_instance_valid(dialogue_ui) and dialogue_ui.is_playing():
		await advanced
	if not running:
		return false
	if not is_instance_valid(dialogue_ui):
		return _fail("DialogueUI was removed.")
	keep_processing(dialogue_ui)
	_dialogue_done = false
	_dialogue_completed = false
	dialogue_ui.dialogue_finished.connect(_on_dialogue_finished)
	if not dialogue_ui.play_dialogue(data):
		dialogue_ui.dialogue_finished.disconnect(_on_dialogue_finished)
		return _fail("Dialogue contains no playable lines.")
	_dialogue_owned = true
	if is_instance_valid(player):
		player.set_event_input_locked(_dialogue_input_lock, true)
	while running and not _dialogue_done:
		if not is_instance_valid(dialogue_ui) or not dialogue_ui.is_inside_tree():
			return _fail("DialogueUI was removed while playing.")
		await advanced
	if is_instance_valid(dialogue_ui) and dialogue_ui.dialogue_finished.is_connected(_on_dialogue_finished):
		dialogue_ui.dialogue_finished.disconnect(_on_dialogue_finished)
	if is_instance_valid(player):
		player.set_event_input_locked(_dialogue_input_lock, false)
	if running and not _dialogue_completed:
		return _fail("Dialogue was interrupted.")
	if running:
		CurseQuest.mark_dialogue_finished(data)
	return running


func _on_dialogue_finished(completed: bool) -> void:
	_dialogue_owned = false
	_dialogue_done = true
	_dialogue_completed = completed


func _play_cutscene(data: CutsceneData) -> bool:
	var cutscene_player := get_tree().get_first_node_in_group(&"cutscene_player") as CutscenePlayer
	if cutscene_player == null:
		return _fail("Cutscene action requires a CutscenePlayer in the scene.")
	if not cutscene_player.play_cutscene(data, self):
		return _fail("Cutscene could not start. Check the video and current scene activity.")
	var cancel_playback := cutscene_player.cancel_cutscene.bind(self)
	cancelled.connect(cancel_playback)
	var completed: bool = await cutscene_player.cutscene_finished
	cancelled.disconnect(cancel_playback)
	if running and not completed:
		return _fail("Cutscene was interrupted.")
	return running


func _call_method(action: EventAction) -> bool:
	var target := resolve(action.method_target)
	if target == null or target.is_queued_for_deletion():
		return _fail("Call Method requires an existing target node.")
	if action.method_name.is_empty() or not target.has_method(action.method_name):
		return _fail("Call Method cannot find '%s' on %s." % [action.method_name, target.get_path()])
	for method in target.get_method_list():
		if method.name == action.method_name:
			if not EventAction.can_call_without_arguments(method):
				return _fail("'%s' on %s cannot be called without arguments." % [action.method_name, target.get_path()])
			target.call(action.method_name)
			return running
	return _fail("Call Method cannot resolve '%s' on %s." % [action.method_name, target.get_path()])


func _custom(action: EventAction) -> bool:
	if action.custom_script == null or not action.custom_script.can_instantiate():
		return _fail("Custom action requires an instantiable EventSequenceScript.")
	var instance: Object = action.custom_script.new()
	if not instance is EventSequenceScript:
		if not instance is RefCounted:
			instance.free()
		return _fail("Custom scripts must extend EventSequenceScript.")
	_custom_instances.append(instance)
	_custom_done = false
	_run_custom(instance)
	var started := _elapsed
	while running and not _custom_done:
		if action.timeout > 0.0 and _elapsed - started >= action.timeout:
			return _fail("Custom script exceeded its timeout.")
		await advanced
	return running


func _run_custom(instance: EventSequenceScript) -> void:
	await instance.run(self)
	_custom_done = true


func _fail(message: String) -> bool:
	abort(message)
	return false


func abort(message := "") -> void:
	if not running:
		return
	error = message
	running = false
	cancelled.emit()
	advanced.emit(0.0)


func finish() -> void:
	if _cleaned:
		return
	_cleaned = true
	running = false
	for motion in _motions.values():
		motion.release()
	for platform in _platform_states:
		if not is_instance_valid(platform):
			continue
		var state: Dictionary = _platform_states[platform]
		platform.stop_moving()
		platform.move_speed = state.speed
		platform.move_curve = state.curve
		platform.remove_meta(PLATFORM_META)
		if is_instance_valid(state.target):
			platform.move_to_anchor(state.target)
		else:
			platform.set_physics_process(state.processing)
	if is_instance_valid(camera):
		camera.clear_event_override(self)
		camera.set_background_paused(self, false)
	if is_instance_valid(dialogue_ui):
		if dialogue_ui.dialogue_finished.is_connected(_on_dialogue_finished):
			dialogue_ui.dialogue_finished.disconnect(_on_dialogue_finished)
		if _dialogue_owned:
			dialogue_ui.close_dialogue(false)
	if is_instance_valid(player):
		player.set_event_input_locked(self, false)
		player.set_event_input_locked(_dialogue_input_lock, false)
	for index in range(_cleanup_callbacks.size() - 1, -1, -1):
		var callback := _cleanup_callbacks[index]
		callback.call()
	for index in range(_custom_instances.size() - 1, -1, -1):
		var instance := _custom_instances[index]
		if instance != null:
			instance.cleanup(self)
	_custom_instances.clear()
	_cleanup_callbacks.clear()
	for node in _process_modes:
		if is_instance_valid(node):
			node.process_mode = _process_modes[node]
	_process_modes.clear()
	set_game_paused(false)
	advanced.emit(0.0)


func _exit_tree() -> void:
	if running:
		abort()
	finish()
