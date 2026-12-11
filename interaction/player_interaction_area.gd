extends Area2D

const INTERACT_ACTION := &"interact"
const PROMPT_HEAD_OFFSET := 64.0
const FEEDBACK_DURATION := 2.0

@onready var _player: Player = get_parent() as Player
@onready var _prompt: Label = $InteractionPrompt
@onready var _prompt_color := _prompt.get_theme_color(&"font_color")

var _target: Interactable
var _interaction_enabled := true
var _tutorial_areas: Array[Area2D] = []
var _pressed_target: Interactable
var _hold_elapsed := 0.0
var _press_finished := false
var _feedback_tween: Tween


func set_interaction_enabled(enabled: bool) -> void:
	_interaction_enabled = enabled
	set_process_unhandled_input(enabled)
	_target = null
	if _feedback_tween == null:
		_prompt.hide()
	_release_press()


func track_tutorial_area(area: Area2D) -> void:
	if not _tutorial_areas.has(area):
		_tutorial_areas.append(area)


func show_feedback(message: String, color: Color) -> void:
	if _feedback_tween != null:
		_feedback_tween.kill()
	_prompt.add_theme_color_override(&"font_color", color)
	_show_prompt(message)
	_feedback_tween = create_tween()
	_feedback_tween.tween_interval(FEEDBACK_DURATION)
	_feedback_tween.tween_callback(clear_feedback)


func clear_feedback() -> void:
	if _feedback_tween == null:
		return
	_feedback_tween.kill()
	_feedback_tween = null
	_prompt.add_theme_color_override(&"font_color", _prompt_color)
	_prompt.hide()


func _physics_process(delta: float) -> void:
	if _interaction_enabled:
		_update_press(delta)
	if not can_process():
		return
	if _interaction_enabled:
		if is_instance_valid(_pressed_target) and not _press_finished:
			_target = _pressed_target
		else:
			_target = _find_nearest_interactable()

	var tutorial_text := _get_tutorial_prompt()
	if _feedback_tween != null:
		_position_prompt()
		return
	var prompt_text := _get_interaction_prompt()
	if prompt_text.is_empty():
		prompt_text = tutorial_text
	if prompt_text.is_empty():
		_prompt.hide()
	else:
		_show_prompt(prompt_text)


func _get_interaction_prompt() -> String:
	if _target == null:
		return ""

	var key_text := _get_interact_binding_text()
	if key_text.is_empty():
		return ""

	var prompt_text := "%s : %s" % [key_text, _target.get_interaction_text(_player)]
	var hold_duration := _target.get_hold_duration()
	if hold_duration > 0.0:
		prompt_text = "长按 " + prompt_text
		if _target == _pressed_target and not _press_finished:
			prompt_text += " (%d%%)" % floori(_hold_elapsed / hold_duration * 100.0)
	return prompt_text


func _get_tutorial_prompt() -> String:
	if _tutorial_areas.is_empty():
		return ""
	var active_body := _player.get_active_collision_body()
	var prompt_text := ""
	for index in range(_tutorial_areas.size() - 1, -1, -1):
		var area := _tutorial_areas[index]
		if not is_instance_valid(area) or not area.is_inside_tree():
			_tutorial_areas.remove_at(index)
		elif area.overlaps_body(active_body) or area.overlaps_body(_player):
			# Physics updates the two colliders separately when the player transforms.
			if prompt_text.is_empty():
				prompt_text = area.get_tutorial_text(_player)
		else:
			_tutorial_areas.remove_at(index)
	return prompt_text if _player.health > 0 and not _player.is_input_locked() else ""


func _show_prompt(message: String) -> void:
	if _prompt.text != message:
		_prompt.text = message
		_prompt.reset_size()
	_position_prompt()
	_prompt.show()


func _position_prompt() -> void:
	var prompt_y := -PROMPT_HEAD_OFFSET - _prompt.size.y
	if _player.up_direction == Vector2.DOWN:
		prompt_y = PROMPT_HEAD_OFFSET
	_prompt.position = Vector2(-_prompt.size.x / 2.0, prompt_y)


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
