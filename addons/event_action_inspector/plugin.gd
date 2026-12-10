@tool
extends EditorPlugin

var _inspector := ActionInspector.new()


func _enter_tree() -> void:
	add_inspector_plugin(_inspector)


func _exit_tree() -> void:
	remove_inspector_plugin(_inspector)


class ActionInspector extends EditorInspectorPlugin:
	func _can_handle(object: Object) -> bool:
		return object is EventAction

	func _parse_property(_object: Object, _type: Variant.Type, property: String, _hint_type: PropertyHint, _hint_string: String, _usage_flags: int, _wide: bool) -> bool:
		if property == "method_target":
			add_property_editor_for_multiple_properties("Target Method", ["method_target", "method_name"], TargetMethodEditor.new())
		return property in ["method_target", "method_name"]


class TargetMethodEditor extends EditorProperty:
	var _target_button := Button.new()
	var _method_button := Button.new()
	var _read_only := false

	func _init() -> void:
		var fields := VBoxContainer.new()
		add_child(fields)
		set_bottom_editor(fields)
		for button in [_target_button, _method_button]:
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			fields.add_child(button)
			add_focusable(button)
		_target_button.pressed.connect(_pick_target)
		_method_button.pressed.connect(_pick_method)

	func _update_property() -> void:
		var action := get_edited_object() as EventAction
		if action == null:
			return
		var trigger := _get_trigger()
		var target := _get_target(trigger)
		_target_button.text = "Choose Target Node"
		if target != null:
			_target_button.text = String(target.name)
		elif not action.method_target.is_empty():
			_target_button.text = "Missing Node (%s)" % action.method_target
		_target_button.tooltip_text = String(action.method_target) if trigger != null else "Open this action from its EventTrigger."
		_target_button.disabled = _read_only or trigger == null
		_method_button.text = "Choose Method" if action.method_name.is_empty() else String(action.method_name)
		_method_button.tooltip_text = String(action.method_name)
		_method_button.disabled = _read_only or target == null

	func _set_read_only(read_only: bool) -> void:
		_read_only = read_only
		_update_property()

	func _get_trigger() -> EventTrigger:
		var action := get_edited_object() as EventAction
		var scene := EditorInterface.get_edited_scene_root()
		if scene == null or action == null:
			return null
		var parent := get_parent()
		while parent != null:
			if parent is EditorInspector:
				var inspected := parent.get_edited_object() as EventTrigger
				if inspected != null and action in inspected.actions:
					if inspected == scene or scene.is_ancestor_of(inspected):
						return inspected
			parent = parent.get_parent()
		# The inspector can open a resource on its own, without the trigger inspector above it.
		var owner_trigger: EventTrigger
		var candidates := scene.find_children("*", "Area2D")
		candidates.push_front(scene)
		for candidate in candidates:
			if candidate is EventTrigger and action in candidate.actions:
				if owner_trigger != null:
					return null
				owner_trigger = candidate
		return owner_trigger

	func _get_target(trigger: EventTrigger) -> Node:
		var action := get_edited_object() as EventAction
		if trigger == null or action.method_target.is_empty():
			return null
		return trigger.get_node_or_null(action.method_target)

	func _pick_target() -> void:
		var trigger := _get_trigger()
		if trigger != null:
			EditorInterface.popup_node_selector(_on_target_selected, [], _get_target(trigger))

	func _on_target_selected(path: NodePath) -> void:
		var scene := EditorInterface.get_edited_scene_root()
		var trigger := _get_trigger()
		if path.is_empty() or scene == null or trigger == null or _read_only:
			return
		var target := scene.get_node_or_null(path)
		if target == null:
			return
		var action := get_edited_object() as EventAction
		var relative_path := trigger.get_path_to(target)
		if relative_path != action.method_target:
			multiple_properties_changed.emit(["method_target", "method_name"], [relative_path, &""], false)

	func _pick_method() -> void:
		var target := _get_target(_get_trigger())
		if target == null:
			_update_property()
			return
		var methods := {}
		# Scripts without @tool expose their methods through Script in the editor.
		var script := target.get_script() as Script
		while script != null:
			for method in script.get_script_method_list():
				if not methods.has(method.name):
					methods[method.name] = EventAction.can_call_without_arguments(method)
			script = script.get_base_script()
		for method in target.get_method_list():
			if not methods.has(method.name):
				methods[method.name] = EventAction.can_call_without_arguments(method)
		var names := PackedStringArray()
		for method_name in methods:
			if methods[method_name]:
				names.append(method_name)
		names.sort()
		var picker := MethodPicker.new()
		add_child(picker)
		picker.method_selected.connect(_on_method_selected.bind(target))
		picker.open(names, get_edited_object().method_name)

	func _on_method_selected(method_name: StringName, target: Node) -> void:
		if is_instance_valid(target) and target == _get_target(_get_trigger()) and not _read_only:
			multiple_properties_changed.emit(["method_name"], [method_name], false)


class MethodPicker extends ConfirmationDialog:
	signal method_selected(method_name: StringName)

	var _filter := LineEdit.new()
	var _list := ItemList.new()
	var _names: PackedStringArray
	var _current: StringName

	func _init() -> void:
		title = "Choose Method"
		var fields := VBoxContainer.new()
		add_child(fields)
		_filter.placeholder_text = "Filter methods"
		_filter.clear_button_enabled = true
		fields.add_child(_filter)
		fields.add_child(_list)
		_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_filter.text_changed.connect(_refresh)
		_filter.text_submitted.connect(func(_text: String) -> void: _select())
		_list.item_activated.connect(func(_index: int) -> void: _select())
		confirmed.connect(_select)
		canceled.connect(queue_free)

	func open(names: PackedStringArray, current: StringName) -> void:
		_names = names
		_current = current
		_refresh("")
		popup_centered(Vector2i(380, 420) * EditorInterface.get_editor_scale())
		_filter.grab_focus()

	func _refresh(query: String) -> void:
		_list.clear()
		var selected := 0
		for method_name in _names:
			if query.is_empty() or method_name.containsn(query):
				var index := _list.add_item(method_name)
				if method_name == _current:
					selected = index
		if _list.item_count > 0:
			_list.select(selected)
			_list.ensure_current_is_visible()
		get_ok_button().disabled = _list.item_count == 0

	func _select() -> void:
		var selected := _list.get_selected_items()
		if not selected.is_empty():
			method_selected.emit(StringName(_list.get_item_text(selected[0])))
			queue_free()
