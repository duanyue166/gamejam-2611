extends Area2D

const INTERACT_ACTION := &"interact"
const PROMPT_HEAD_OFFSET := 64.0

@onready var _player: CharacterBody2D = get_parent() as CharacterBody2D
@onready var _prompt: Label = $InteractionPrompt

var _target: Interactable
var _pressed_target: Interactable
var _hold_elapsed := 0.0
var _press_finished := false


func set_interaction_enabled(enabled: bool) -> void:
	set_process_unhandled_input(enabled)
	set_physics_process(enabled)
	_target = null
	_prompt.hide()
	_release_press()


func _physics_process(delta: float) -> void:
	_update_press(delta)
	if not is_physics_processing() or not can_process():
		return

	if is_instance_valid(_pressed_target) and not _press_finished:
		_target = _pressed_target
	else:
		_target = _find_nearest_interactable()
	if _target == null:
		_prompt.hide()
		return

	var key_text := _get_interact_binding_text()
	if key_text.is_empty():
		_prompt.hide()
		return

	var prompt_text := "%s : %s" % [key_text, _target.get_interaction_text(_player)]
	var hold_duration := _target.get_hold_duration()
	if hold_duration > 0.0:
		prompt_text = "长按 " + prompt_text
		if _target == _pressed_target and not _press_finished:
			prompt_text += " (%d%%)" % floori(_hold_elapsed / hold_duration * 100.0)
	if _prompt.text != prompt_text:
		_prompt.text = prompt_text
		_prompt.reset_size()

	var prompt_y := -PROMPT_HEAD_OFFSET - _prompt.size.y
	if _player.up_direction == Vector2.DOWN:
		prompt_y = PROMPT_HEAD_OFFSET
	_prompt.position = Vector2(-_prompt.size.x / 2.0, prompt_y)
	_prompt.show()


func _input(event: InputEvent) -> void:
	if is_instance_valid(_pressed_target) and event.is_action_released(INTERACT_ACTION):
		_release_press()


func _unhandled_input(event: InputEvent) -> void:
	var interact_pressed := event.is_action_pressed(INTERACT_ACTION)
	var target := _target
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var world_position: Vector2 = get_canvas_transform().affine_inverse() * event.position
		target = _find_nearest_interactable(world_position)
	elif not interact_pressed:
		return

	if not _can_interact_with(target):
		return
	if not interact_pressed:
		if target.get_hold_duration() <= 0.0:
			get_viewport().set_input_as_handled()
			target.interact(_player)
		return
	if is_instance_valid(_pressed_target):
		return

	get_viewport().set_input_as_handled()
	_pressed_target = target
	_hold_elapsed = 0.0
	_press_finished = false
	target.on_interaction_pressed()
	if _pressed_target == target and _can_interact_with(target) and target.get_hold_duration() <= 0.0:
		_finish_press()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_press()


func _update_press(delta: float) -> void:
	var target := _pressed_target
	if not is_instance_valid(target):
		return
	if (
		not Input.is_action_pressed(INTERACT_ACTION)
		or target.is_queued_for_deletion()
		or not overlaps_area(target)
		or not target.can_interact
		or (not _press_finished and not target.is_interactable())
	):
		_release_press()
		return
	if _press_finished:
		return

	_hold_elapsed += delta
	var duration := target.get_hold_duration()
	if _hold_elapsed >= duration or is_equal_approx(_hold_elapsed, duration):
		_finish_press()
	else:
		target.on_interaction_progress(_hold_elapsed / duration)


func _finish_press() -> void:
	_press_finished = true
	_pressed_target.interact(_player)


func _release_press() -> void:
	var target := _pressed_target
	_pressed_target = null
	_hold_elapsed = 0.0
	_press_finished = false
	if is_instance_valid(target):
		target.on_interaction_released()


func _can_interact_with(target: Interactable) -> bool:
	return (
		is_instance_valid(target)
		and not target.is_queued_for_deletion()
		and target.is_interactable()
		and overlaps_area(target)
	)


func _find_nearest_interactable(pointer_position := Vector2.INF) -> Interactable:
	var nearest: Interactable
	var nearest_distance := INF
	for area in get_overlapping_areas():
		var candidate := area as Interactable
		if candidate == null or candidate.is_queued_for_deletion() or not candidate.is_interactable():
			continue
		if pointer_position.is_finite() and not candidate.accepts_pointer_at(pointer_position):
			continue
		var distance := global_position.distance_squared_to(candidate.global_position)
		if distance < nearest_distance:
			nearest = candidate
			nearest_distance = distance
	return nearest


func _get_interact_binding_text() -> String:
	var bindings := InputMap.action_get_events(INTERACT_ACTION)
	if bindings.is_empty():
		return ""

	var binding := bindings[0]
	if binding is InputEventKey and binding.physical_keycode != KEY_NONE:
		if OS.has_feature("pc") and DisplayServer.get_name() != "headless":
			var key_label := DisplayServer.keyboard_get_label_from_physical(binding.physical_keycode)
			if key_label != KEY_NONE:
				return OS.get_keycode_string(key_label | binding.get_modifiers_mask())
		return binding.as_text_physical_keycode()

	return binding.as_text()
