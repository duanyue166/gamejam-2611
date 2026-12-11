extends CanvasLayer

signal spawn_teleport_requested(spawn_id: StringName)
signal position_teleport_requested(viewport_position: Vector2)
signal ball_placement_requested(viewport_position: Vector2, collision_layer: int, collision_mask: int)
signal reload_stage_requested
signal respawn_requested

enum ItemGrant { RELICS, SWORD, KEY }

const CAMERA_ZOOM_STEP := 1.2
const CAMERA_ZOOM_MIN := 0.05
const CAMERA_ZOOM_MAX := 8.0
const CameraEventEditor := preload("res://camera/debug_camera_event_editor.gd")
const CameraEventSceneEdits := preload("res://camera/camera_event_scene_edits.gd")

@export var enabled: bool
@export var player: Node
@export var toggle_key: Key = KEY_F1

@onready var panels: VBoxContainer = $Panels
@onready var quick_actions: FoldableContainer = $Panels/QuickActions
@onready var movement_panel: FoldableContainer = $Panels/Panel
@onready var rows: VBoxContainer = %Rows
@onready var reset_button: Button = %ResetButton
@onready var save_button: Button = %SaveButton
@onready var status: Label = %Status
@onready var spawn_picker: OptionButton = %SpawnPicker
@onready var teleport_button: Button = %TeleportButton
@onready var reload_button: Button = %ReloadButton
@onready var respawn_button: Button = %RespawnButton
@onready var grant_items_button: MenuButton = %GrantItemsButton
@onready var move_button: Button = %MoveButton
@onready var collision_shapes: CheckBox = %CollisionShapes
@onready var camera_button: Button = %CameraButton
@onready var camera_tools: MenuButton = %CameraTools
@onready var place_objects: FoldableContainer = %PlaceObjects
@onready var ball_collision_grid: GridContainer = %BallCollisionGrid
@onready var place_ball_button: Button = %PlaceBallButton
@onready var _free_camera: Camera2D = $FreeCamera

var _data: Resource
var _defaults := {}
var _refreshers: Array[Callable] = []
var _follow_camera: Camera2D
var _camera_dragging := false
var _ball_layer_options: Dictionary[int, CheckBox] = {}
var _ball_mask_options: Dictionary[int, CheckBox] = {}
var _camera_event_editor: CameraEventEditor
var _editing_stage: StageTemplate
var _stage_camera: CameraController
var _camera_was_free := false

func _ready() -> void:
	if not enabled:
		queue_free()
		return
	quick_actions.folding_changed.connect(_on_quick_actions_folding_changed)
	teleport_button.pressed.connect(_on_teleport_pressed)
	reload_button.pressed.connect(reload_stage_requested.emit)
	respawn_button.pressed.connect(respawn_requested.emit)
	var item_menu := grant_items_button.get_popup()
	item_menu.add_item("三件遗物", ItemGrant.RELICS)
	item_menu.add_item(Player.INVENTORY_ITEMS[Player.SWORD_ITEM_ID].get_display_name(), ItemGrant.SWORD)
	item_menu.add_item(Player.INVENTORY_ITEMS["key_forest_02a"].get_display_name(), ItemGrant.KEY)
	item_menu.id_pressed.connect(_on_grant_items_pressed)
	move_button.toggled.connect(_set_picking_position)
	if OS.is_debug_build():
		collision_shapes.set_pressed_no_signal(get_tree().debug_collisions_hint)
		collision_shapes.toggled.connect(_set_collision_shapes_visible)
	else:
		collision_shapes.hide()
	camera_button.toggled.connect(_set_camera_debug)
	camera_tools.get_popup().add_item("CameraEvent 编辑", 0)
	camera_tools.get_popup().id_pressed.connect(func(_id: int): _open_camera_event_editor())
	_camera_event_editor = CameraEventEditor.new()
	add_child(_camera_event_editor)
	_camera_event_editor.close_requested.connect(_close_camera_event_editor)
	_camera_event_editor.center_requested.connect(_center_debug_camera)
	_camera_event_editor.preview_toggled.connect(_set_camera_event_preview)
	place_objects.folding_changed.connect(_on_place_objects_folding_changed)
	place_ball_button.toggled.connect(_set_placing_ball)
	_build_ball_collision_options()
	get_window().focus_exited.connect(_stop_camera_drag)
	get_window().focus_exited.connect(_camera_event_editor.cancel_drag)
	if player == null:
		player = _find_player()
	_data = player.get("movement_data") if player else null
	if _data == null:
		movement_panel.title = "No player with movement_data"
		reset_button.hide()
		save_button.hide()
		return
	reset_button.focus_mode = Control.FOCUS_NONE
	save_button.focus_mode = Control.FOCUS_NONE
	reset_button.pressed.connect(_reset)
	save_button.pressed.connect(_save)
	_build_rows()

func _input(event: InputEvent) -> void:
	if is_instance_valid(_camera_event_editor) and _camera_event_editor.visible:
		if _camera_event_editor.handle_drag(event) or (event is InputEventKey and _camera_event_editor.handle_shortcut(event)):
			get_viewport().set_input_as_handled()
			return
	if not _camera_dragging:
		return
	# Keep the drag active across UI controls and catch the release there too.
	if event is InputEventMouseMotion:
		_free_camera.position -= event.relative / _free_camera.zoom
		_free_camera.force_update_scroll()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and not event.pressed:
		_stop_camera_drag()
	else:
		return
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	# clicking the game world drops focus from a text field so A/D/Space stop typing into it
	if event is InputEventMouseButton and event.pressed:
		var focused := get_viewport().gui_get_focus_owner()
		if focused:
			focused.release_focus()
		if _free_camera.enabled and _handle_camera_mouse_button(event):
			get_viewport().set_input_as_handled()
			return
		if _camera_event_editor.visible and _camera_event_editor.handle_world_click(event):
			get_viewport().set_input_as_handled()
			return
		if place_ball_button.button_pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if get_viewport().gui_get_hovered_control() != null:
				return
			get_viewport().set_input_as_handled()
			_set_placing_ball(false)
			if event.button_index == MOUSE_BUTTON_LEFT:
				ball_placement_requested.emit(
					event.position,
					_selected_collision_bits(_ball_layer_options),
					_selected_collision_bits(_ball_mask_options)
				)
			return
		if move_button.button_pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			get_viewport().set_input_as_handled()
			_set_picking_position(false)
			if event.button_index == MOUSE_BUTTON_LEFT:
				position_teleport_requested.emit(event.position)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == toggle_key:
		if _camera_event_editor.visible:
			_close_camera_event_editor()
		else:
			panels.visible = not panels.visible
		_cancel_pending_scene_click()
		get_viewport().set_input_as_handled()

func set_spawn_points(spawn_ids: Array[StringName]) -> void:
	_set_placing_ball(false)
	spawn_picker.clear()
	for spawn_id in spawn_ids:
		spawn_picker.add_item(spawn_id)
	if not spawn_ids.is_empty():
		spawn_picker.select(0)

func set_stage_actions(can_control_scene: bool, can_restart: bool) -> void:
	visible = can_restart
	quick_actions.visible = can_restart
	spawn_picker.disabled = not can_control_scene or spawn_picker.item_count == 0
	teleport_button.disabled = spawn_picker.disabled
	grant_items_button.disabled = not can_control_scene or not player is Player
	move_button.disabled = not can_control_scene
	camera_button.disabled = not can_control_scene
	camera_tools.disabled = not can_control_scene or not CameraEventSceneEdits.can_save(_editing_stage)
	place_ball_button.disabled = not can_control_scene
	reload_button.disabled = not can_restart
	respawn_button.disabled = not can_restart
	if not can_control_scene:
		_close_camera_event_editor()
		_cancel_pending_scene_click()
		camera_button.button_pressed = false

func _on_grant_items_pressed(id: int) -> void:
	var target := player as Player
	if grant_items_button.disabled or not is_instance_valid(target):
		return
	match id:
		ItemGrant.RELICS:
			for item_id in CurseQuest.INGREDIENTS_BY_ID:
				target.add_item(Player.INVENTORY_ITEMS[item_id])
		ItemGrant.SWORD:
			target.add_item(Player.INVENTORY_ITEMS[Player.SWORD_ITEM_ID])
		ItemGrant.KEY:
			target.add_item(Player.INVENTORY_ITEMS["key_forest_02a"])

func set_camera_event_stage(stage: StageTemplate, camera: CameraController) -> void:
	_close_camera_event_editor()
	_editing_stage = stage
	_stage_camera = camera
	camera_tools.disabled = camera_button.disabled or not CameraEventSceneEdits.can_save(stage)

func handle_camera_event_cancel() -> bool:
	if not is_instance_valid(_camera_event_editor) or not _camera_event_editor.visible:
		return false
	_camera_event_editor.cancel_or_close()
	return true

func _open_camera_event_editor() -> void:
	if camera_tools.disabled or _camera_event_editor.visible:
		return
	_cancel_pending_scene_click()
	_camera_was_free = _free_camera.enabled
	if not _camera_was_free:
		camera_button.button_pressed = true
	if not _free_camera.enabled:
		return
	panels.hide()
	_camera_event_editor.open(_editing_stage, _stage_camera)
	_set_camera_event_preview(false)

func _close_camera_event_editor() -> void:
	if not is_instance_valid(_camera_event_editor) or not _camera_event_editor.visible:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and _camera_event_editor.is_ancestor_of(focused):
		focused.release_focus()
	_camera_event_editor.close()
	_set_camera_event_preview(true)
	_stop_camera_drag()
	if not _camera_was_free:
		camera_button.button_pressed = false
	panels.show()

func _set_camera_event_preview(running: bool) -> void:
	get_tree().paused = not running

func _center_debug_camera(world_position: Vector2) -> void:
	_free_camera.position = world_position
	_free_camera.force_update_scroll()

func _set_collision_shapes_visible(show_shapes: bool) -> void:
	var tree := get_tree()
	tree.debug_collisions_hint = show_shapes
	_refresh_collision_debug_draw(tree.root)

func _refresh_collision_debug_draw(node: Node) -> void:
	if node is CollisionShape2D or node is CollisionPolygon2D or node is RayCast2D or node is ShapeCast2D:
		node.queue_redraw()
	elif node is TileMapLayer and node.collision_visibility_mode == TileMapLayer.DEBUG_VISIBILITY_MODE_DEFAULT:
		# Changing the hint alone does not invalidate existing tile debug drawing.
		node.collision_visibility_mode = TileMapLayer.DEBUG_VISIBILITY_MODE_FORCE_SHOW
		node.collision_visibility_mode = TileMapLayer.DEBUG_VISIBILITY_MODE_DEFAULT
	for child in node.get_children(true):
		_refresh_collision_debug_draw(child)

func _set_camera_debug(active: bool) -> void:
	if active:
		_follow_camera = get_viewport().get_camera_2d()
		if _follow_camera == null:
			camera_button.set_pressed_no_signal(false)
			return
		_free_camera.position = _follow_camera.get_screen_center_position()
		_free_camera.zoom = _follow_camera.zoom
		_free_camera.enabled = true
		_free_camera.make_current()
		_free_camera.force_update_scroll()
	else:
		_stop_camera_drag()
		if is_instance_valid(_follow_camera):
			_follow_camera.make_current()
			_follow_camera.reset_smoothing()
			_follow_camera.force_update_scroll()
		_follow_camera = null
		_free_camera.enabled = false
	camera_button.text = "Resume Camera Follow" if active else "Debug Camera"

func _handle_camera_mouse_button(event: InputEventMouseButton) -> bool:
	if get_viewport().gui_get_hovered_control() != null:
		return false
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		_camera_dragging = true
		return true
	if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		var steps := event.factor if event.button_index == MOUSE_BUTTON_WHEEL_UP else -event.factor
		_zoom_camera_at(event.position, steps)
		return true
	return false

func _stop_camera_drag() -> void:
	_camera_dragging = false

func _zoom_camera_at(viewport_position: Vector2, steps: float) -> void:
	var old_zoom := _free_camera.zoom.x
	var new_zoom := clampf(old_zoom * pow(CAMERA_ZOOM_STEP, steps), CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
	if is_equal_approx(old_zoom, new_zoom):
		return
	var cursor_world := get_viewport().get_canvas_transform().affine_inverse() * viewport_position
	_free_camera.position = cursor_world + (_free_camera.position - cursor_world) * (old_zoom / new_zoom)
	_free_camera.zoom = Vector2.ONE * new_zoom
	_free_camera.force_update_scroll()

func _on_quick_actions_folding_changed(folded: bool) -> void:
	if folded:
		_cancel_pending_scene_click()

func _on_place_objects_folding_changed(folded: bool) -> void:
	if folded:
		_set_placing_ball(false)

func _cancel_pending_scene_click() -> void:
	spawn_picker.get_popup().hide()
	_set_picking_position(false)
	_set_placing_ball(false)

func _on_teleport_pressed() -> void:
	_cancel_pending_scene_click()
	spawn_teleport_requested.emit(StringName(spawn_picker.get_item_text(spawn_picker.selected)))

func _set_picking_position(picking: bool) -> void:
	if picking:
		_set_placing_ball(false)
	move_button.set_pressed_no_signal(picking)
	move_button.text = "Click Scene to Move" if picking else "Move Player"

func _set_placing_ball(placing: bool) -> void:
	if placing:
		_set_picking_position(false)
	place_ball_button.set_pressed_no_signal(placing)
	place_ball_button.text = "Click Scene to Place" if placing else "Place Ball"

func _build_ball_collision_options() -> void:
	for layer in range(1, 33):
		var layer_name: String = ProjectSettings.get_setting("layer_names/2d_physics/layer_%d" % layer, "")
		if layer_name.is_empty():
			continue
		var label := Label.new()
		label.text = "%d  %s" % [layer, layer_name]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ball_collision_grid.add_child(label)
		var bit := 1 << (layer - 1)
		_ball_layer_options[bit] = _add_ball_collision_checkbox(layer == 1)
		_ball_mask_options[bit] = _add_ball_collision_checkbox(layer == 1)

func _add_ball_collision_checkbox(selected: bool) -> CheckBox:
	var checkbox := CheckBox.new()
	checkbox.focus_mode = Control.FOCUS_NONE
	checkbox.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	checkbox.button_pressed = selected
	ball_collision_grid.add_child(checkbox)
	return checkbox

func _selected_collision_bits(options: Dictionary[int, CheckBox]) -> int:
	var bits := 0
	for bit in options:
		if options[bit].button_pressed:
			bits |= bit
	return bits

func _find_player() -> Node:
	for node in get_parent().get_children():
		if "movement_data" in node:
			return node
	return null

func _build_rows() -> void:
	for p in _data.get_property_list():
		if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_EDITOR):
			continue
		var prop: StringName = p.name
		_defaults[prop] = _data.get(prop)
		match p.type:
			TYPE_BOOL:
				_add_bool_row(prop)
			TYPE_FLOAT, TYPE_INT:
				_add_number_row(prop, p.type == TYPE_INT)

func _make_row(prop: StringName) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = String(prop)
	label.custom_minimum_size.x = 150
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	rows.add_child(row)
	return row

func _add_bool_row(prop: StringName) -> void:
	var row := _make_row(prop)
	var box := CheckBox.new()
	box.focus_mode = Control.FOCUS_NONE
	box.button_pressed = _data.get(prop)
	box.toggled.connect(func(on: bool): _data.set(prop, on))
	row.add_child(box)
	_refreshers.append(func(): box.set_pressed_no_signal(_data.get(prop)))

func _add_number_row(prop: StringName, is_int: bool) -> void:
	var row := _make_row(prop)
	var spin := SpinBox.new()
	spin.custom_minimum_size.x = 110
	spin.allow_greater = true
	spin.allow_lesser = true
	spin.step = 1.0 if is_int else 0.05
	spin.min_value = -10000
	spin.max_value = 10000
	spin.set_value_no_signal(_data.get(prop))
	spin.value_changed.connect(func(v: float): _data.set(prop, int(v) if is_int else v))
	spin.get_line_edit().text_submitted.connect(func(_t: String): spin.get_line_edit().release_focus())
	row.add_child(spin)
	_refreshers.append(func(): spin.set_value_no_signal(_data.get(prop)))

func _reset() -> void:
	for prop in _defaults:
		_data.set(prop, _defaults[prop])
	for refresh in _refreshers:
		refresh.call()
	status.text = "Reverted to last saved values"

func _save() -> void:
	var path := _data.resource_path
	if path.is_empty() or path.contains("::"):
		status.text = "Resource is not a standalone file, cannot save"
		return
	if not OS.has_feature("editor"):
		status.text = "Saving only works when run from the editor"
		return
	var err := ResourceSaver.save(_data, path)
	if err != OK:
		status.text = "Save failed: %s" % error_string(err)
		return
	for prop in _defaults:
		_defaults[prop] = _data.get(prop)
	status.text = "Saved to %s" % path
