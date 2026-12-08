extends CanvasLayer

signal scene_requested(scene: PackedScene)
signal picker_requested
signal picker_closed

@export var scenes: Array[PackedScene] = []

@onready var _launcher: Button = $LoadScene
@onready var _picker: ColorRect = $Overlay
@onready var _scene_list: ItemList = %SceneList
@onready var _status: Label = %Status
@onready var _enter: Button = %Enter
@onready var _back: Button = %Back


func _ready() -> void:
	_launcher.pressed.connect(picker_requested.emit)
	_scene_list.item_activated.connect(_request_scene)
	_scene_list.item_selected.connect(func(_index: int) -> void: _status.hide())
	_enter.pressed.connect(_request_selected_scene)
	_back.pressed.connect(_cancel)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	if event.keycode == KEY_F1:
		get_viewport().set_input_as_handled()
		if not event.echo:
			if visible:
				hide()
				if _picker.visible:
					_close_picker()
			else:
				show()
	elif is_picker_open() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel()


func set_available(available: bool) -> void:
	if available and OS.is_debug_build():
		process_mode = Node.PROCESS_MODE_ALWAYS
	else:
		process_mode = Node.PROCESS_MODE_DISABLED
		hide()
		_picker.hide()
		_launcher.show()


func is_picker_open() -> bool:
	return visible and _picker.visible


func show_picker() -> void:
	_scene_list.clear()
	for scene in scenes:
		if scene == null or not scene.can_instantiate():
			continue
		var path := scene.resource_path
		var title := path.get_file().get_basename()
		if title.is_empty():
			title = String(scene.get_state().get_node_name(0))
		var index := _scene_list.add_item(title)
		_scene_list.set_item_metadata(index, scene)
		_scene_list.set_item_tooltip(index, path)

	var has_scenes := _scene_list.item_count > 0
	_scene_list.visible = has_scenes
	_status.text = "没有配置可进入的场景"
	_status.visible = not has_scenes
	_enter.disabled = not has_scenes
	_launcher.hide()
	_picker.show()
	if has_scenes:
		_scene_list.select(0)
		_scene_list.ensure_current_is_visible()


func show_load_error() -> void:
	_status.text = "无法进入此场景，请检查关卡和出生点配置。"
	_status.show()


func _request_selected_scene() -> void:
	var selection := _scene_list.get_selected_items()
	if not selection.is_empty():
		_request_scene(selection[0])


func _request_scene(index: int) -> void:
	AudioManager.sfx.play_event(&"ui_confirm")
	scene_requested.emit(_scene_list.get_item_metadata(index) as PackedScene)


func _cancel() -> void:
	AudioManager.sfx.play_event(&"ui_cancel")
	_close_picker()


func _close_picker() -> void:
	_picker.hide()
	_launcher.show()
	picker_closed.emit()
