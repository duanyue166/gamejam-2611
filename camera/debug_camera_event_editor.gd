extends Node2D

signal close_requested
signal center_requested(world_position: Vector2)
signal preview_toggled(running: bool)

const SceneEdits := preload("res://camera/camera_event_scene_edits.gd")
const MIN_DRAG_DISTANCE := 5.0
const MODE_NAMES := ["固定机位", "自由区跟随", "直接跟随"]
const REGION_COLOR := Color(0.86, 0.32, 0.77)
const SELECTED_COLOR := Color(1.0, 0.65, 0.95)
const BOUNDARY_COLOR := Color(0.35, 0.73, 1.0)

enum Tool { SELECT, ADD, REDRAW, DRAW_BOUNDARY, FIXED_POINT }
enum EditTab { TRIGGERS, DEFAULT_PROFILE }
enum BoundaryChoice { INHERIT, UNRESTRICTED }

var _stage: StageTemplate
var _camera: CameraController
var _triggers: Array[CameraEventTrigger] = []
var _selected: CameraEventTrigger
var _editing_default := false
var _tool := Tool.SELECT
var _dragging := false
var _drag_start := Vector2.ZERO
var _drag_start_screen := Vector2.ZERO
var _drag_end := Vector2.ZERO
var _panel: PanelContainer
var _tabs: TabBar
var _trigger_controls: VBoxContainer
var _scroll: ScrollContainer
var _fields: VBoxContainer
var _list: OptionButton
var _status: Label
var _hint: Label
var _preview_button: CheckButton
var _selection_buttons: Array[Button] = []
var _folded_sections: Dictionary[String, bool] = {}


func _ready() -> void:
	_build_panel()
	get_viewport().size_changed.connect(_layout_panel)
	hide()
	set_process(false)


func open(stage: StageTemplate, camera: CameraController) -> void:
	_stage = stage
	_camera = camera
	_camera.draw_debug_overlay = true
	_layout_panel()
	_tabs.current_tab = EditTab.TRIGGERS
	_trigger_controls.show()
	_refresh_list()
	_set_tool(Tool.SELECT)
	_show_autosave_target()
	_preview_button.set_pressed_no_signal(false)
	show()
	set_process(true)


func close() -> void:
	if is_instance_valid(_camera) and is_instance_valid(_stage):
		_camera.draw_debug_overlay = _stage.camera_debug_overlay
	_stage = null
	_camera = null
	_triggers.clear()
	_selected = null
	_editing_default = false
	_dragging = false
	hide()
	set_process(false)


func _process(_delta: float) -> void:
	queue_redraw()
	_camera.queue_redraw()


func cancel_or_close() -> void:
	if _tool == Tool.SELECT:
		close_requested.emit()
	else:
		_set_tool(Tool.SELECT)


func cancel_drag() -> void:
	_dragging = false


func handle_shortcut(event: InputEventKey) -> bool:
	if not event.pressed or event.echo or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return false
	if _editing_default and event.keycode != KEY_F:
		return false
	match event.keycode:
		KEY_N: _set_tool(Tool.ADD)
		KEY_DELETE: _delete_selected()
		KEY_F: _center_selection()
		_: return false
	return true


func handle_world_click(event: InputEventMouseButton) -> bool:
	if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return false
	var world_position := _to_world(event.position)
	if _tool == Tool.FIXED_POINT and is_instance_valid(_selected):
		var point: Vector2 = _selected.to_local(world_position)
		var profile := _selected_profile().duplicate() as CameraProfile
		profile.follow_mode = CameraProfile.FollowMode.FIXED
		var changes := {
			&"point_position": point,
			&"profile": profile,
			&"overrides": _selected.overrides | CameraProfile.Override.MOVEMENT,
		}
		if _save(_stage.get_path_to(_selected), changes):
			_set_tool(Tool.SELECT)
		return true
	if _tool in [Tool.ADD, Tool.REDRAW, Tool.DRAW_BOUNDARY]:
		_dragging = true
		_drag_start_screen = event.position
		_drag_start = world_position
		_drag_end = world_position
		return true
	if _editing_default:
		return true
	# Pick the smallest region under the cursor when regions overlap. The list can select any region.
	var picked: CameraEventTrigger
	var smallest_area := INF
	for trigger in _triggers:
		if trigger.contains_point(world_position):
			var area := trigger.region.abs().get_area() * absf(trigger.global_transform.determinant())
			if area <= smallest_area:
				picked = trigger
				smallest_area = area
	_select(picked)
	return true


func handle_drag(event: InputEvent) -> bool:
	if not _dragging:
		return false
	if event is InputEventMouseMotion:
		_drag_end = _to_world(event.position)
		return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_dragging = false
		_drag_end = _to_world(event.position)
		var distance: Vector2 = (event.position - _drag_start_screen).abs()
		if distance.x >= MIN_DRAG_DISTANCE and distance.y >= MIN_DRAG_DISTANCE:
			_finish_drag()
		return true
	return false


func _finish_drag() -> void:
	if _tool == Tool.DRAW_BOUNDARY:
		var rect := Rect2(_drag_start, _drag_end - _drag_start).abs()
		# Store the drawn world-aligned rectangle relative to the trigger so it moves with the scene.
		var drawing := {
			&"transform": _selected.global_transform.affine_inverse() * Transform2D(0.0, rect.position),
			&"size": rect.size,
		}
		if _save(_stage.get_path_to(_selected), {
			&"drawn_boundary": drawing, &"overrides": _selected.overrides | CameraProfile.Override.BOUNDARY,
		}):
			_set_tool(Tool.SELECT)
		return
	if _tool == Tool.REDRAW:
		var rect := _drag_rect(_selected)
		if _save(_stage.get_path_to(_selected), {&"region": rect}):
			_set_tool(Tool.SELECT)
		return
	var index := 1
	var path_pattern := String(SceneEdits.LAYER_PATH) + "/CameraEvent%d"
	while _stage.has_node(NodePath(path_pattern % index)):
		index += 1
	var path := NodePath(path_pattern % index)
	var profile := _base_profile().duplicate() as CameraProfile
	var changes := {&"add": true, &"region": _drag_rect(_add_parent()), &"profile": profile, &"overrides": 0}
	if _save(path, changes):
		_set_tool(Tool.SELECT)
		_scroll.set_deferred("scroll_vertical", 0)


func _add_parent() -> Node2D:
	var layer := _stage.get_node_or_null(SceneEdits.LAYER_PATH) as Node2D
	return layer if layer != null else _stage


func _drag_rect(node: Node2D) -> Rect2:
	var start := node.to_local(_drag_start)
	return Rect2(start, node.to_local(_drag_end) - start).abs()


func _to_world(viewport_position: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * viewport_position


func _draw() -> void:
	if not is_instance_valid(_stage):
		return
	var world_to_overlay := get_global_transform_with_canvas().affine_inverse() * get_viewport().get_canvas_transform()
	if not _editing_default:
		for trigger in _triggers:
			if trigger != _selected:
				_draw_region(world_to_overlay * trigger.global_transform, trigger.region, REGION_COLOR, 1.5)
		if is_instance_valid(_selected):
			_draw_region(world_to_overlay * _selected.global_transform, _selected.region, SELECTED_COLOR, 2.5)
			if _overrides(CameraProfile.Override.BOUNDARY) and is_instance_valid(_selected.boundary):
				_draw_region(world_to_overlay, _selected.boundary.get_world_bounds(), BOUNDARY_COLOR, 2.5, 0.0)
			if _overrides(CameraProfile.Override.MOVEMENT) and is_instance_valid(_selected.fixed_point):
				var point := world_to_overlay * _selected.fixed_point.global_position
				draw_circle(point, 5, SELECTED_COLOR)
	if _dragging:
		if _tool == Tool.DRAW_BOUNDARY:
			_draw_region(world_to_overlay, Rect2(_drag_start, _drag_end - _drag_start), BOUNDARY_COLOR, 2.5, 0.12)
		else:
			var node: Node2D = _selected if _tool == Tool.REDRAW else _add_parent()
			_draw_region(world_to_overlay * node.global_transform, _drag_rect(node), SELECTED_COLOR, 2.0)


func _draw_region(transform_to_overlay: Transform2D, region: Rect2, color: Color, width: float, fill := 0.09) -> void:
	var rect := region.abs()
	if not rect.has_area():
		return
	var corners := PackedVector2Array([
		transform_to_overlay * rect.position,
		transform_to_overlay * Vector2(rect.end.x, rect.position.y),
		transform_to_overlay * rect.end,
		transform_to_overlay * Vector2(rect.position.x, rect.end.y),
	])
	if fill > 0.0:
		draw_colored_polygon(corners, Color(color, fill))
	corners.append(corners[0])
	draw_polyline(corners, color, width, true)


func _save(path: NodePath, changes: Dictionary, rebuild_fields := true) -> bool:
	var error := SceneEdits.save_edit(_stage, path, changes)
	if error != OK:
		_status.text = "保存失败 · " + error_string(error)
		_status.modulate = Color.SALMON
		if not rebuild_fields:
			_rebuild_fields.call_deferred()
		return false
	_status.text = "已保存 · " + _stage.scene_file_path.get_file()
	_status.modulate = Color.WHITE
	_selected = SceneEdits.apply_live_edit(_stage, path, changes)
	_triggers = _stage.get_camera_event_triggers()
	_camera.refresh_stage_triggers(_triggers)
	if rebuild_fields:
		# A property signal can arrive from a control still handling mouse or keyboard input.
		_refresh_list.call_deferred()
	return true


func _delete_selected() -> void:
	if not is_instance_valid(_selected):
		return
	_set_tool(Tool.SELECT)
	_save(_stage.get_path_to(_selected), {&"deleted": true})


func _center_selection() -> void:
	var point := _camera.get_view_bounds().get_center()
	if not _editing_default and is_instance_valid(_selected):
		point = _selected.to_global(_selected.region.abs().get_center())
	center_requested.emit(point)


func _commit_focused_field() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and _fields.is_ancestor_of(focused):
		focused.release_focus()


func _select_tab(tab: int) -> void:
	if not is_instance_valid(_stage):
		return
	_commit_focused_field()
	_editing_default = tab == EditTab.DEFAULT_PROFILE
	_trigger_controls.visible = not _editing_default
	_show_autosave_target()
	_set_tool(Tool.SELECT)
	_rebuild_fields()
	_scroll.set_deferred("scroll_vertical", 0)


func _select(trigger: CameraEventTrigger) -> void:
	_commit_focused_field()
	_selected = trigger
	_set_tool(Tool.SELECT)
	_refresh_list()
	_scroll.set_deferred("scroll_vertical", 0)


func _show_autosave_target() -> void:
	var path := CameraController.DEFAULT_PROFILE.resource_path if _editing_default else _stage.scene_file_path
	_status.text = path.get_file() + " · 自动保存"
	_status.modulate = Color.WHITE


func _set_tool(tool: Tool) -> void:
	_tool = tool
	cancel_drag()
	match tool:
		Tool.ADD, Tool.REDRAW: _hint.text = "拖左键画触发范围 · Esc 取消"
		Tool.DRAW_BOUNDARY: _hint.text = "拖左键画蓝色相机边界 · Esc 取消"
		Tool.FIXED_POINT: _hint.text = "左键放置固定机位 · Esc 取消"
		_: _hint.text = "中键平移 · 滚轮缩放" if _editing_default else "左键选区 · 中键平移 · 滚轮缩放"
	_hint.modulate = BOUNDARY_COLOR if tool == Tool.DRAW_BOUNDARY else Color("#b8c6da")


func _base_profile() -> CameraProfile:
	return _stage.camera_profile if _stage.camera_profile != null else CameraController.DEFAULT_PROFILE


func _selected_profile() -> CameraProfile:
	if _editing_default:
		return CameraController.DEFAULT_PROFILE
	return _selected.profile if _selected.profile != null else _base_profile()


func _set_property(property: StringName, value: Variant) -> void:
	if is_instance_valid(_selected):
		_save(_stage.get_path_to(_selected), {property: value}, false)


func _set_profile_property(property: StringName, value: Variant, flag: int) -> void:
	if _editing_default:
		var error := SceneEdits.save_default_profile_property(property, value)
		if error != OK:
			_status.text = "保存失败 · " + error_string(error)
			_status.modulate = Color.SALMON
			_rebuild_fields.call_deferred()
			return
		_status.text = "已保存 · " + CameraController.DEFAULT_PROFILE.resource_path.get_file()
		_status.modulate = Color.WHITE
		if property == &"follow_mode":
			_rebuild_fields.call_deferred()
		return
	if not is_instance_valid(_selected):
		return
	var profile := _selected_profile().duplicate() as CameraProfile
	profile.set(property, value)
	var flags := _selected.overrides | flag
	var rebuild := flags != _selected.overrides or property == &"follow_mode"
	_save(_stage.get_path_to(_selected), {&"profile": profile, &"overrides": flags}, rebuild)


func _layout_panel() -> void:
	var viewport_size := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect().end
	var width := minf(364, viewport_size.x - 16)
	_panel.position = Vector2(viewport_size.x - width - 8, 12)
	_panel.size = Vector2(width, maxf(160, viewport_size.y - 24))


func _build_panel() -> void:
	_panel = PanelContainer.new()
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#171c26")
	background.border_color = Color("#394356")
	background.set_border_width_all(1)
	background.set_corner_radius_all(6)
	_panel.add_theme_stylebox_override("panel", background)
	add_child(_panel)
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	_panel.add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	margin.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var title := _label(header, "相机编辑")
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(header, "退出", close_requested.emit)
	_preview_button = CheckButton.new()
	_preview_button.focus_mode = Control.FOCUS_NONE
	_preview_button.text = "运行玩法预览"
	_preview_button.tooltip_text = "恢复玩家控制，在地图上测试触发效果。"
	_preview_button.toggled.connect(preview_toggled.emit)
	body.add_child(_preview_button)
	_tabs = TabBar.new()
	_tabs.focus_mode = Control.FOCUS_NONE
	_tabs.add_tab("CameraEvent")
	_tabs.add_tab("全局默认镜头")
	_tabs.tab_changed.connect(_select_tab)
	body.add_child(_tabs)
	_trigger_controls = VBoxContainer.new()
	body.add_child(_trigger_controls)
	_list = OptionButton.new()
	_list.focus_mode = Control.FOCUS_NONE
	_list.fit_to_longest_item = false
	_list.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_list.item_selected.connect(func(index: int):
		var trigger := _triggers[index - 1] if index > 0 else null
		_select(trigger)
		if trigger != null:
			_center_selection()
	)
	_trigger_controls.add_child(_list)
	var actions := HBoxContainer.new()
	_trigger_controls.add_child(actions)
	_button(actions, "新增触发区 N", _set_tool.bind(Tool.ADD))
	_selection_buttons.append(_button(actions, "定位 F", _center_selection))
	_selection_buttons.append(_button(actions, "删除 Del", _delete_selected))
	_hint = _label(body, "")
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_scroll)
	_fields = VBoxContainer.new()
	_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fields.add_theme_constant_override("separation", 6)
	_scroll.add_child(_fields)
	var legend := HBoxContainer.new()
	body.add_child(legend)
	_add_legend(legend, "触发区", SELECTED_COLOR)
	_add_legend(legend, "相机边界", BOUNDARY_COLOR)
	_add_legend(legend, "玩家画面", Color("#72eea9"))
	_add_legend(legend, "跟随区", Color("#fde870"))
	_status = _label(body, "")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _add_legend(legend: HBoxContainer, title: String, color: Color) -> void:
	var label := _label(legend, "■ " + title)
	label.modulate = color
	label.add_theme_font_size_override("font_size", 13)


func _refresh_list() -> void:
	if not is_instance_valid(_stage):
		return
	_triggers = _stage.get_camera_event_triggers()
	_list.clear()
	_list.add_item("选择触发区域")
	for trigger in _triggers:
		_list.add_item(String(_stage.get_path_to(trigger)).trim_prefix(String(SceneEdits.LAYER_PATH) + "/"))
	var selected_index := _triggers.find(_selected)
	_list.select(selected_index + 1)
	for button in _selection_buttons:
		button.disabled = not is_instance_valid(_selected)
	_rebuild_fields()


func _rebuild_fields() -> void:
	for child in _fields.get_children():
		_fields.remove_child(child)
		child.queue_free()
	if _editing_default:
		var description := "这里修改所有使用默认镜头的关卡。"
		if _base_profile() != CameraController.DEFAULT_PROFILE:
			description = "当前关卡使用独立镜头。这里保存的是其他关卡也可共用的默认配置。"
		_note(_fields, description)
	elif not is_instance_valid(_selected):
		_note(_fields, "点击地图上的粉框或从列表选择。也可以按 N 新建触发区。")
		return
	else:
		_add_trigger_fields()
		_add_boundary_fields()
	_add_movement_fields()
	_add_framing_fields()
	_add_zoom_fields()
	_add_transition_fields()
	if not _editing_default:
		var target := _profile_section("跟随目标", CameraProfile.Override.FOLLOW_TARGET, false)
		_reference_option(target, "目标节点", &"follow_target", CameraProfile.Override.FOLLOW_TARGET, "跟随玩家")


func _add_trigger_fields() -> void:
	var section := _section("触发范围", "触发范围", true)
	_note(section, "玩家进入粉框时应用这个事件的设置。")
	_button(section, "重画触发范围", _set_tool.bind(Tool.REDRAW))
	var rect := _selected.region.abs()
	_vector_row(section, "位置 X / Y", rect.position, -1000000, 1000000, 0.01, func(value: Vector2):
		_set_property(&"region", Rect2(value, _selected.region.abs().size)))
	_vector_row(section, "宽度 / 高度", rect.size, 0.01, 1000000, 0.01, func(value: Vector2):
		_set_property(&"region", Rect2(_selected.region.abs().position, value)))
	var priority := _number(_row(section, "重叠优先级"), _selected.priority, -10000, 10000, 1.0,
		func(value: float): _set_property(&"priority", int(value)))
	priority.tooltip_text = "触发区重叠时，同一项由优先级较高的事件决定。"


func _add_boundary_fields() -> void:
	var uses_boundary := _overrides(CameraProfile.Override.BOUNDARY)
	var state := "沿用关卡"
	if uses_boundary:
		state = "使用边界" if is_instance_valid(_selected.boundary) else "不限制"
	var section := _section("相机边界", "相机边界 · " + state, true)
	_note(section, "蓝框限制整个镜头能看到的范围。")
	var draw_label := "重画矩形边界" if uses_boundary and is_instance_valid(_selected.boundary) else "绘制矩形边界"
	_button(section, draw_label, _set_tool.bind(Tool.DRAW_BOUNDARY))
	var option := _new_reference_picker()
	option.add_item("沿用关卡边界")
	option.add_item("不限制相机")
	for node in _stage.find_children("*", "Node2D", true, true):
		if node is CameraBoundary:
			var drawn_by_another_event := node.name == SceneEdits.DRAWN_BOUNDARY_NAME and node.get_parent() != _selected
			if not drawn_by_another_event or node == _selected.boundary:
				_add_reference_item(option, node, _selected.boundary if uses_boundary else null)
	if uses_boundary and not is_instance_valid(_selected.boundary):
		option.select(BoundaryChoice.UNRESTRICTED)
	option.item_selected.connect(func(index: int):
		var flags := _selected.overrides
		var changes := {}
		if index == BoundaryChoice.INHERIT:
			flags &= ~CameraProfile.Override.BOUNDARY
		else:
			flags |= CameraProfile.Override.BOUNDARY
			changes[&"boundary"] = NodePath() if index == BoundaryChoice.UNRESTRICTED else option.get_item_metadata(index)
		changes[&"overrides"] = flags
		_save(_stage.get_path_to(_selected), changes)
	)
	_row(section, "边界设置").add_child(option)


func _add_movement_fields() -> void:
	var section := _profile_section("镜头跟随", CameraProfile.Override.MOVEMENT, true)
	var profile := _selected_profile()
	var mode := OptionButton.new()
	mode.focus_mode = Control.FOCUS_NONE
	for label in MODE_NAMES:
		mode.add_item(label)
	mode.select(profile.follow_mode)
	mode.item_selected.connect(func(value: int):
		_set_profile_property(&"follow_mode", value, CameraProfile.Override.MOVEMENT)
	)
	_row(section, "跟随模式").add_child(mode)
	if profile.follow_mode != CameraProfile.FollowMode.FIXED:
		_profile_number(section, "跟随速度", &"follow_speed", CameraProfile.Override.MOVEMENT, 30.0, 0.1)
	elif not _editing_default:
		_reference_option(section, "固定机位", &"fixed_point", CameraProfile.Override.MOVEMENT, "保持当前机位")
		_button(section, "在地图上放置机位", _set_tool.bind(Tool.FIXED_POINT))


func _add_framing_fields() -> void:
	var section := _profile_section("画面构图", CameraProfile.Override.FRAMING, false)
	var profile := _selected_profile()
	_vector_row(section, "屏幕锚点 X / Y", profile.anchor, 0, 1, 0.01,
		_set_vector_profile.bind(&"anchor", CameraProfile.Override.FRAMING))
	_vector_row(section, "目标偏移 X / Y", profile.target_offset, -100000, 100000, 1,
		_set_vector_profile.bind(&"target_offset", CameraProfile.Override.FRAMING))
	_profile_number(section, "自由区左边距", &"margin_left", CameraProfile.Override.FRAMING, 1.0, 0.01)
	_profile_number(section, "自由区右边距", &"margin_right", CameraProfile.Override.FRAMING, 1.0, 0.01)
	_profile_number(section, "自由区上边距", &"margin_top", CameraProfile.Override.FRAMING, 1.0, 0.01)
	_profile_number(section, "自由区下边距", &"margin_bottom", CameraProfile.Override.FRAMING, 1.0, 0.01)


func _add_zoom_fields() -> void:
	var section := _profile_section("缩放", CameraProfile.Override.ZOOM, true)
	_vector_row(section, "缩放 X / Y", _selected_profile().zoom, 0.001, 100, 0.01,
		_set_vector_profile.bind(&"zoom", CameraProfile.Override.ZOOM))


func _add_transition_fields() -> void:
	var section := _profile_section("进入 / 离开过渡", CameraProfile.Override.TRANSITION, false)
	_profile_number(section, "位置时间（秒）", &"position_duration", CameraProfile.Override.TRANSITION, 30.0, 0.05)
	_profile_number(section, "缩放时间（秒）", &"zoom_duration", CameraProfile.Override.TRANSITION, 30.0, 0.05)


func _overrides(flag: int) -> bool:
	return (_selected.overrides & flag) != 0


func _profile_section(title: String, flag: int, opened: bool) -> VBoxContainer:
	var heading := title
	if not _editing_default:
		heading += " · " + ("事件覆盖" if _overrides(flag) else "沿用关卡")
	var section := _section(title, heading, opened)
	if not _editing_default:
		var override_box := CheckBox.new()
		override_box.focus_mode = Control.FOCUS_NONE
		override_box.text = "覆盖关卡设置"
		override_box.set_pressed_no_signal(_overrides(flag))
		override_box.toggled.connect(func(enabled: bool):
			var flags := _selected.overrides | flag if enabled else _selected.overrides & ~flag
			var changes := {&"overrides": flags}
			if enabled and _selected.profile == null and flag != CameraProfile.Override.FOLLOW_TARGET:
				changes[&"profile"] = _base_profile().duplicate()
			_save(_stage.get_path_to(_selected), changes)
		)
		section.add_child(override_box)
		if not _overrides(flag):
			_note(section, "调整下方设置会启用覆盖。")
	return section


func _section(key: String, title: String, opened: bool) -> VBoxContainer:
	var fold := FoldableContainer.new()
	fold.title = title
	fold.focus_mode = Control.FOCUS_NONE
	var section := VBoxContainer.new()
	fold.add_child(section)
	_fields.add_child(fold)
	var section_key := ("profile/" if _editing_default else "trigger/") + key
	fold.folded = _folded_sections.get(section_key, not opened)
	fold.folding_changed.connect(func(folded: bool): _folded_sections[section_key] = folded)
	return section


func _new_reference_picker() -> OptionButton:
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.fit_to_longest_item = false
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return option


func _add_reference_item(option: OptionButton, node: Node2D, current: Node2D) -> void:
	var path := _stage.get_path_to(node)
	var item := option.item_count
	var title := "本事件绘制的边界" if node.name == SceneEdits.DRAWN_BOUNDARY_NAME and node.get_parent() == _selected else String(path)
	option.add_item(title)
	option.set_item_metadata(item, path)
	if node == current:
		option.select(item)


func _reference_option(section: Control, title: String, property: StringName, flag: int, empty_label: String) -> void:
	var option := _new_reference_picker()
	option.add_item(empty_label)
	option.set_item_metadata(0, NodePath())
	var current: Node2D = _selected.get(property)
	for node in _stage.find_children("*", "Node2D", true, true):
		if property == &"fixed_point" and not (node is Marker2D or node == current):
			continue
		_add_reference_item(option, node, current)
	option.item_selected.connect(func(index: int):
		var changes := {property: option.get_item_metadata(index), &"overrides": _selected.overrides | flag}
		_save(_stage.get_path_to(_selected), changes)
	)
	_row(section, title).add_child(option)


func _profile_number(section: Control, title: String, property: StringName, flag: int, max_value: float, step: float) -> void:
	_number(_row(section, title), _selected_profile().get(property), 0.0, max_value, step,
		func(value: float): _set_profile_property(property, value, flag))


func _set_vector_profile(value: Vector2, property: StringName, flag: int) -> void:
	_set_profile_property(property, value, flag)


func _vector_row(section: Control, title: String, value: Vector2, min_value: float, max_value: float, step: float, change: Callable) -> void:
	var row := _row(section, title)
	var x := _number(row, value.x, min_value, max_value, step)
	var y := _number(row, value.y, min_value, max_value, step)
	x.value_changed.connect(func(_value: float): change.call(Vector2(x.value, y.value)))
	y.value_changed.connect(func(_value: float): change.call(Vector2(x.value, y.value)))


func _number(row: Control, value: float, min_value: float, max_value: float, step: float, change := Callable()) -> SpinBox:
	var spin := SpinBox.new()
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.min_value = minf(min_value, value)
	spin.max_value = maxf(max_value, value)
	spin.step = step
	spin.set_value_no_signal(value)
	if change.is_valid():
		spin.value_changed.connect(change)
	row.add_child(spin)
	return spin


func _row(section: Control, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := _label(row, title)
	label.custom_minimum_size.x = 104
	section.add_child(row)
	return row


func _label(parent: Control, title: String) -> Label:
	var label := Label.new()
	label.text = title
	parent.add_child(label)
	return label


func _note(parent: Control, message: String) -> void:
	var label := _label(parent, message)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate = Color("#b8c6da")


func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button
