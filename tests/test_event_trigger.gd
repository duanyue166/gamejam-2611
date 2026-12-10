extends Node
## Run with --headless --fixed-fps 60 res://tests/test_event_trigger.tscn.

var _checks := 0
var _failures := 0
var _fixture: Node2D
var _stage: StageTemplate
var _player: Player
var _camera: CameraController
var _dialogue: DialogueUI
var _trigger: EventTrigger
var _finished := false
var _completed := false
var _actions_seen: Array[int] = []

class MethodTarget extends Timer:
	var calls := 0

	func _on_event(amount := 2) -> void:
		calls += amount


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_fixture = Node2D.new()
	add_child(_fixture)
	_stage = (load("res://tests/test_stage_events.tscn") as PackedScene).instantiate()
	_fixture.add_child(_stage)
	_player = (load("res://player.tscn") as PackedScene).instantiate()
	_player.position = Vector2(0, -90)
	_fixture.add_child(_player)
	_camera = CameraController.new()
	_camera.follow_target = _player
	_fixture.add_child(_camera)
	_camera.configure_stage(_player, _stage.get_camera_event_triggers(), _stage.camera_profile, Rect2(), null)
	_camera.snap_to_target()
	_dialogue = (load("res://ui/dialogue_ui.tscn") as PackedScene).instantiate()
	_fixture.add_child(_dialogue)
	_trigger = _stage.get_node("EventTrigger")
	_trigger.player = _player
	_trigger.camera_controller = _camera
	_trigger.dialogue_ui = _dialogue
	_trigger.sequence_finished.connect(func(completed: bool) -> void:
		_finished = true
		_completed = completed
	)
	_trigger.action_started.connect(func(index: int, _action: EventAction) -> void: _actions_seen.append(index))
	await _frames(10)
	_check(not _trigger.is_running(), "Player begins outside the trigger")
	_check_inspector_fields()
	await _check_demo()
	await _check_call_method()
	await _check_cancellation()
	await _check_overlap_and_menu_pause()
	await _check_area_mask()
	await _check_navigation()
	await _check_removal()
	_fixture.queue_free()
	await _frames(3)
	print("Event trigger checks: %d, failures: %d" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _check_demo() -> void:
	Input.action_press(&"move_right")
	for _frame in 120:
		await get_tree().physics_frame
		if _trigger.is_running():
			break
	Input.action_release(&"move_right")
	_check(_trigger.is_running(), "Collision mask starts the sequence when the player enters")
	_check(not _trigger.trigger(_player), "A running sequence rejects duplicate starts")
	var saw_dialogue := false
	for _frame in 1200:
		await get_tree().physics_frame
		if _dialogue.is_playing():
			if not saw_dialogue:
				_check(get_tree().paused, "Dialogue is reached while the game is paused")
				_check(_player.is_input_locked(), "Dialogue keeps player input locked")
				_check(_camera._target == _stage.get_node("Actors/Knight"), "CameraEvent follows the configured knight")
				saw_dialogue = true
			var advance := InputEventAction.new()
			advance.action = &"dialogue_advance"
			advance.pressed = true
			_dialogue._input(advance)
		if _finished:
			break
	_check(saw_dialogue, "The demo reaches DialogueUI")
	_check(_finished and _completed, "The full sequence finishes successfully")
	_check(_actions_seen.size() == _trigger.actions.size(), "Every configured action executes")
	_check(absf(_player.position.x - 720.0) < 14.0, "Player navigates to the marker")
	_check(absf(_stage.get_node("Actors/Knight").position.x - 940.0) < 14.0, "Knight navigates to the marker")
	_check(absf(_stage.get_node("Actors/Slime").position.x - 1300.0) < 14.0, "Slime hops to the marker")
	var platform: MovingPlatform = _stage.get_node("MovingPlatform")
	_check(platform.position.is_equal_approx(_stage.get_node("LiftEnd").position), "Platform follows its anchor and curve")
	_check(is_equal_approx(platform.move_speed, 160.0), "Platform speed is restored")
	_check(not get_tree().paused and not _player.is_input_locked(), "Completion restores pause and player input")
	_check(_camera._event_overrides.is_empty() and _camera._target == _player, "Completion returns camera control to the scene")
	_check(_player.is_physics_processing(), "Player physics resumes")
	_check(_stage.get_node("Actors/Knight").is_physics_processing(), "Knight AI processing resumes")
	_check(_stage.get_node("Beacon").color == Color(0.25, 0.4, 0.5, 1), "Custom script cleanup restores temporary visuals")
	_check(_trigger.has_played and not _trigger.trigger(_player), "Successful one-shot triggers stay consumed")
	_trigger.enabled = false


func _check_call_method() -> void:
	var target := MethodTarget.new()
	target.name = "MethodTarget"
	target.wait_time = 60.0
	_stage.add_child(target)
	var script_call := _action(EventAction.Type.CALL_METHOD)
	script_call.method_target = ^"../MethodTarget"
	script_call.method_name = &"_on_event"
	var native_call := _action(EventAction.Type.CALL_METHOD)
	native_call.method_target = script_call.method_target
	native_call.method_name = &"start"
	var trigger := _make_trigger([script_call, native_call])
	trigger.trigger(_player)
	await _frames(2)
	_check(trigger.has_played and target.calls == 2 and not target.is_stopped(),
		"Call Method executes script and native methods with their defaults on a sibling node")
	trigger.reset()
	native_call.method_name = &"set_wait_time"
	trigger.actions = [native_call, script_call]
	trigger.trigger(_player)
	await _frames(2)
	_check(not trigger.has_played and not trigger.is_running() and target.calls == 2,
		"Call Method aborts the sequence when a method requires arguments")
	trigger.queue_free()
	target.queue_free()
	await _frames(2)


func _check_cancellation() -> void:
	var trigger := _make_trigger([_action(EventAction.Type.GAME_PAUSE), _action(EventAction.Type.PLAYER_INPUT),
		_camera_action(), _custom_action(), _wait_action(30.0)])
	trigger.trigger(_player)
	await _frames(10)
	_check(get_tree().paused and _player.is_input_locked(), "Temporary state is acquired during a sequence")
	_check(_stage.get_node("Beacon").color == Color(1.0, 0.8, 0.25), "Custom scripts execute while gameplay is paused")
	trigger.cancel()
	await _frames(2)
	_check(not get_tree().paused and not _player.is_input_locked(), "Cancellation releases pause and input locks")
	_check(_camera._event_overrides.is_empty(), "Cancellation releases camera overrides")
	_check(_stage.get_node("Beacon").color == Color(0.25, 0.4, 0.5, 1), "Cancellation invokes custom cleanup")
	_check(not trigger.has_played and trigger.trigger(_player), "Cancelled sequences can be retried")
	trigger.cancel()
	trigger.queue_free()
	await _frames(2)


func _check_overlap_and_menu_pause() -> void:
	var first := _make_trigger([_action(EventAction.Type.GAME_PAUSE), _action(EventAction.Type.PLAYER_INPUT), _wait_action(30.0)])
	var second := _make_trigger([_action(EventAction.Type.GAME_PAUSE), _action(EventAction.Type.PLAYER_INPUT), _wait_action(30.0)])
	first.trigger(_player)
	second.trigger(_player)
	await _frames(3)
	first.cancel()
	_check(get_tree().paused and _player.is_input_locked(), "Another sequence retains its pause and input locks")
	var time_before: float = second._context._elapsed
	EventSequenceContext.set_scene_paused(get_tree(), true)
	await _frames(8)
	_check(second._context._elapsed == time_before, "Menu pause suspends event time")
	second.cancel()
	_check(get_tree().paused, "Cancelling an event preserves the menu's pause")
	EventSequenceContext.set_scene_paused(get_tree(), false)
	_check(not get_tree().paused and not _player.is_input_locked(), "Independent pause owners all release cleanly")
	first.queue_free()
	second.queue_free()
	await _frames(2)


func _check_area_mask() -> void:
	var trigger := (load("res://events/event_trigger.tscn") as PackedScene).instantiate() as EventTrigger
	trigger.position = Vector2(-500, 0)
	trigger.collision_mask = 4
	trigger.actions = [_wait_action(0.05)]
	_stage.add_child(trigger)
	var area := Area2D.new()
	area.position = Vector2(-500, -100)
	area.collision_layer = 2
	area.collision_mask = 0
	var shape := CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	area.add_child(shape)
	_stage.add_child(area)
	await _frames(5)
	_check(not trigger.has_played and not trigger.is_running(), "An area outside the mask cannot trigger")
	area.collision_layer = 4
	await _frames(12)
	_check(trigger.has_played, "An Area2D on a selected mask layer triggers the sequence")
	area.queue_free()
	trigger.queue_free()
	await _frames(2)


func _check_navigation() -> void:
	_player.respawn(Vector2(-600, -90))
	var ledge := StaticBody2D.new()
	ledge.position = Vector2(-340, -40)
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(160, 80)
	shape.shape = rectangle
	ledge.add_child(shape)
	_stage.add_child(ledge)
	var waypoint := Marker2D.new()
	waypoint.name = "JumpWaypoint"
	waypoint.position = Vector2(-340, -169)
	_stage.add_child(waypoint)
	var destination := Marker2D.new()
	destination.name = "JumpDestination"
	destination.position = Vector2(-80, -89)
	_stage.add_child(destination)
	await _frames(5)
	var move := _action(EventAction.Type.MOVE)
	move.destination = ^"../JumpDestination"
	move.waypoints = [^"../JumpWaypoint"]
	move.move_speed = 300.0
	move.timeout = 12.0
	var trigger := _make_trigger([_action(EventAction.Type.GAME_PAUSE), move])
	trigger.trigger(_player)
	var highest := _player.position.y
	for _frame in 900:
		await get_tree().physics_frame
		highest = minf(highest, _player.position.y)
		if not trigger.is_running():
			break
	_check(trigger.has_played, "Navigation visits intermediate markers across an obstacle")
	_check(highest < -200.0, "Navigation jumps using player physics while gameplay is paused")
	_check(absf(_player.position.x - destination.position.x) <= 14.0, "Navigation reaches the final marker without teleporting")
	trigger.cancel()
	trigger.queue_free()
	ledge.queue_free()
	waypoint.queue_free()
	destination.queue_free()
	await _frames(3)


func _check_removal() -> void:
	var trigger := _make_trigger([_action(EventAction.Type.GAME_PAUSE), _action(EventAction.Type.PLAYER_INPUT),
		_camera_action(), _wait_action(30.0)])
	trigger.trigger(_player)
	await _frames(3)
	trigger.queue_free()
	await _frames(3)
	_check(not get_tree().paused and not _player.is_input_locked(), "Removing a running trigger releases all locks")
	_check(_camera._event_overrides.is_empty(), "Removing a running trigger releases the camera")


func _check_inspector_fields() -> void:
	var action := EventAction.new()
	action.type = EventAction.Type.DIALOGUE
	var visible: Array[StringName] = []
	for property in action.get_property_list():
		if property.usage & PROPERTY_USAGE_EDITOR:
			visible.append(property.name)
	_check(visible.has(&"dialogue") and not visible.has(&"destination"), "Inspector shows fields for the selected action type")
	action.type = EventAction.Type.CAMERA
	action.camera_operation = EventAction.CameraOperation.RESTORE
	for property in action.get_property_list():
		if property.name == &"camera_event":
			_check(not property.usage & PROPERTY_USAGE_EDITOR, "Restore camera hides the unused camera event field")


func _action(type: EventAction.Type) -> EventAction:
	var action := EventAction.new()
	action.type = type
	return action


func _wait_action(duration: float) -> EventAction:
	var action := _action(EventAction.Type.WAIT)
	action.duration = duration
	return action


func _camera_action() -> EventAction:
	var action := _action(EventAction.Type.CAMERA)
	action.camera_event = ^"../WideCameraEvent"
	return action


func _custom_action() -> EventAction:
	var action := _action(EventAction.Type.CUSTOM)
	action.custom_script = load("res://tests/event_trigger_custom.gd")
	return action


func _make_trigger(actions: Array[EventAction]) -> EventTrigger:
	var trigger := EventTrigger.new()
	trigger.collision_mask = 0
	trigger.actions = actions
	trigger.player = _player
	trigger.camera_controller = _camera
	trigger.dialogue_ui = _dialogue
	_stage.add_child(trigger)
	return trigger


func _frames(count: int) -> void:
	for _frame in count:
		await get_tree().physics_frame
	await get_tree().process_frame


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)
