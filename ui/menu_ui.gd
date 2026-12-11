class_name MenuUI
extends CanvasLayer

signal start_requested
signal pause_toggled
signal restart_requested
signal revive_requested
signal quick_respawn_requested
signal main_menu_requested
signal text_speed_changed(speed: DialogueTypewriter.Speed)

const SETTINGS_PATH := "user://settings.cfg"
const TEXT_SPEED_PREVIEW := "这是一段对话。这里可以预览文字出现的速度。"
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720)]
const WINDOW_MODES: Array[Window.Mode] = [
	Window.MODE_EXCLUSIVE_FULLSCREEN, Window.MODE_FULLSCREEN, Window.MODE_WINDOWED,
]
const HOVER_SCALE := Vector2(1.07, 1.07)
const PARALLAX_FRACTION := Vector2(0.002, 0.0025)
const MOTION_RESPONSE := 16.0

@onready var _overlay: Control = $Overlay
@onready var _title_background: Control = %TitleBackground
@onready var _dimmer: ColorRect = %Dimmer
@onready var _main_menu: Control = %MainMenu
@onready var _modal: CenterContainer = %Modal
@onready var _pause_menu: PanelContainer = %PauseMenu
@onready var _death_menu: FailureUI = %DeathMenu
@onready var _settings_menu: Control = %SettingsMenu
@onready var _start: TextureButton = %Start
@onready var _settings_button: TextureButton = %Settings
@onready var _main_menu_buttons: Array[TextureButton] = [_start, _settings_button, %Quit]
@onready var _continue: Button = %Continue
@onready var _resolution_buttons: Array[CheckBox] = [%Resolution1080p, %Resolution720p]
@onready var _window_mode_buttons: Array[CheckBox] = [%Fullscreen, %Borderless, %Windowed]
@onready var _text_speed: OptionButton = %TextSpeed
@onready var _text_speed_preview: DialogueTypewriter = %TextSpeedPreview

var _settings := ConfigFile.new()
var _screen: Control
var _settings_return_screen: Control
var _resolution := 0
var _window_mode := Window.MODE_WINDOWED
var _button_art: Array[TextureRect] = []
var _parallax := Vector2.ZERO
var _pointer_position := Vector2.ZERO
var _pointer_in_window := false


func _ready() -> void:
	for button: BaseButton in [_start, _settings_button, _continue,
			%Restart, %MainMenuButton, %PauseSettings]:
		button.pressed.connect(AudioManager.sfx.play_event.bind(&"ui_confirm"))
	%SettingsBack.pressed.connect(AudioManager.sfx.play_event.bind(&"ui_cancel"))
	_start.pressed.connect(start_requested.emit)
	_settings_button.pressed.connect(_show_settings)
	%PauseSettings.pressed.connect(_show_settings)
	%Quit.pressed.connect(get_tree().quit)
	_continue.pressed.connect(pause_toggled.emit)
	%Restart.pressed.connect(restart_requested.emit)
	%MainMenuButton.pressed.connect(main_menu_requested.emit)
	_death_menu.restart_requested.connect(restart_requested.emit)
	_death_menu.main_menu_requested.connect(main_menu_requested.emit)
	%SettingsBack.pressed.connect(_close_settings)

	_settings.load(SETTINGS_PATH)
	var stored_speed := int(_settings.get_value("dialogue", "text_speed", DialogueTypewriter.Speed.NORMAL))
	_text_speed.select(clampi(stored_speed, DialogueTypewriter.Speed.SLOW, DialogueTypewriter.Speed.FAST))
	_text_speed.item_selected.connect(_on_text_speed_selected)
	%ReplayTextSpeed.pressed.connect(_preview_text_speed)
	_setup_volume(%Volume, %VolumeValue, &"Master", "master_volume")
	_setup_volume(%MusicVolume, %MusicVolumeValue, &"BGM", "bgm_volume")
	_setup_volume(%EffectsVolume, %EffectsVolumeValue, &"SFX", "sfx_volume")
	_setup_volume(%UIVolume, %UIVolumeValue, &"UI", "ui_volume")
	_setup_display_settings()
	_setup_main_menu_motion()


func _setup_main_menu_motion() -> void:
	for button in _main_menu_buttons:
		var art := button.get_node("Lettering") as TextureRect
		art.pivot_offset_ratio = Vector2(0.5, 0.5)
		_button_art.append(art)
	get_window().mouse_exited.connect(_clear_main_menu_pointer)
	get_window().focus_exited.connect(_clear_main_menu_pointer)
	_main_menu.visibility_changed.connect(_reset_main_menu_motion)
	_reset_main_menu_motion()


func _clear_main_menu_pointer() -> void:
	_pointer_in_window = false


func _reset_main_menu_motion() -> void:
	set_process(_main_menu.is_visible_in_tree())
	_parallax = Vector2.ZERO
	for art in _button_art:
		art.set_begin(Vector2.ZERO)
		art.set_end(Vector2.ZERO)
		art.scale = Vector2.ONE


func _process(delta: float) -> void:
	var menu_pointer := _main_menu.make_canvas_position_local(_pointer_position)
	var pointer_in_menu := _pointer_in_window and Rect2(Vector2.ZERO, _main_menu.size).has_point(menu_pointer)
	var parallax_target := Vector2.ZERO
	if pointer_in_menu:
		parallax_target = (menu_pointer * 2.0 - _main_menu.size) * PARALLAX_FRACTION
	var weight := 1.0 - exp(-MOTION_RESPONSE * delta)
	_parallax = _parallax.lerp(parallax_target, weight)
	for index in _main_menu_buttons.size():
		var button := _main_menu_buttons[index]
		var art := _button_art[index]
		var hovered := pointer_in_menu and button.is_hovered() and not button.disabled
		var target_scale := HOVER_SCALE if hovered else Vector2.ONE
		art.set_begin(_parallax)
		art.set_end(_parallax)
		art.scale = art.scale.lerp(target_scale, weight)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer_position = event.position
		_pointer_in_window = true
	if not (event is InputEventKey and event.is_action_pressed(&"ui_cancel")):
		return
	get_viewport().set_input_as_handled()
	if _screen == _settings_menu:
		AudioManager.sfx.play_event(&"ui_cancel")
		_close_settings()
	elif _screen == null or _screen == _pause_menu:
		AudioManager.sfx.play_event(&"ui_cancel")
		pause_toggled.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"quick_respawn", false, true):
		quick_respawn_requested.emit()


func show_main_menu() -> void:
	_show_screen(_main_menu)


func show_pause_menu() -> void:
	_show_screen(_pause_menu)


func show_death_menu() -> void:
	_show_screen(_death_menu)
	_death_menu.play_intro()


func hide_menu() -> void:
	_text_speed_preview.finish_reveal()
	_death_menu.reset_intro()
	_overlay.hide()
	_screen = null


func set_input_enabled(enabled: bool) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS if enabled else Node.PROCESS_MODE_DISABLED


func _show_settings() -> void:
	_settings_return_screen = _screen
	_show_screen(_settings_menu)
	_text_speed_preview.text = TEXT_SPEED_PREVIEW


func _close_settings() -> void:
	_show_screen(_settings_return_screen)


func _show_screen(screen: Control) -> void:
	if _screen == _death_menu and screen != _death_menu:
		_death_menu.reset_intro()
	if screen != _settings_menu:
		_text_speed_preview.finish_reveal()
	_screen = screen
	var title_background := screen == _main_menu or (screen == _settings_menu and _settings_return_screen == _main_menu)
	_title_background.visible = title_background
	_dimmer.visible = screen == _settings_menu or screen == _pause_menu
	_main_menu.visible = screen == _main_menu
	_modal.visible = screen == _pause_menu
	_settings_menu.visible = screen == _settings_menu
	_pause_menu.visible = screen == _pause_menu
	_death_menu.visible = screen == _death_menu
	_overlay.show()


func get_text_speed() -> DialogueTypewriter.Speed:
	return _text_speed.selected as DialogueTypewriter.Speed


func _on_text_speed_selected(_index: int) -> void:
	var speed := get_text_speed()
	_settings.set_value("dialogue", "text_speed", speed)
	_save_settings()
	text_speed_changed.emit(speed)
	_preview_text_speed()


func _preview_text_speed() -> void:
	_text_speed_preview.speed = get_text_speed()
	_text_speed_preview.reveal(TEXT_SPEED_PREVIEW)


func _setup_volume(slider: HSlider, label: Label, bus: StringName, setting: String) -> void:
	# Keep the existing percentage format in settings.cfg.
	slider.set_value_no_signal(float(_settings.get_value("audio", setting, 100.0)) / 100.0)
	_apply_volume(slider.value, label, bus)
	slider.value_changed.connect(_on_volume_changed.bind(label, bus, setting))


func _on_volume_changed(value: float, label: Label, bus: StringName, setting: String) -> void:
	_apply_volume(value, label, bus)
	_settings.set_value("audio", setting, roundi(value * 100.0))
	_save_settings()


func _apply_volume(value: float, label: Label, bus: StringName) -> void:
	label.text = str(roundi(value * 100.0))
	AudioManager.set_bus_volume(bus, value)


func _setup_display_settings() -> void:
	var window := get_window()
	var default_mode := window.mode if window.mode in WINDOW_MODES else Window.MODE_WINDOWED
	if _settings.has_section_key("display", "fullscreen"):
		default_mode = Window.MODE_FULLSCREEN if _settings.get_value("display", "fullscreen") else Window.MODE_WINDOWED
	var saved_mode := int(_settings.get_value("display", "window_mode", default_mode))
	_window_mode = saved_mode as Window.Mode if saved_mode in WINDOW_MODES else default_mode
	var saved_height := int(_settings.get_value("display", "resolution", 1080))
	_resolution = 1 if saved_height == 720 else 0

	_resolution_buttons[_resolution].set_pressed_no_signal(true)
	_window_mode_buttons[WINDOW_MODES.find(_window_mode)].set_pressed_no_signal(true)
	for index in _resolution_buttons.size():
		_resolution_buttons[index].pressed.connect(_on_resolution_selected.bind(index))
	for index in _window_mode_buttons.size():
		var button := _window_mode_buttons[index]
		button.disabled = Engine.is_embedded_in_editor()
		if button.disabled:
			button.self_modulate.a = 0.55
			button.tooltip_text = "可在独立游戏窗口中切换窗口大小"
		button.pressed.connect(_on_window_mode_selected.bind(WINDOW_MODES[index]))

	window.size_changed.connect(_resize_render_viewport)
	_apply_display_settings()


func _on_resolution_selected(index: int) -> void:
	if index == _resolution:
		return
	_resolution = index
	AudioManager.sfx.play_event(&"ui_confirm")
	_apply_display_settings()
	_settings.set_value("display", "resolution", RESOLUTIONS[index].y)
	_save_settings()


func _on_window_mode_selected(mode: Window.Mode) -> void:
	if mode == _window_mode:
		return
	_window_mode = mode
	AudioManager.sfx.play_event(&"ui_confirm")
	_apply_display_settings()
	_settings.set_value("display", "window_mode", mode)
	_save_settings()


func _apply_display_settings() -> void:
	var window := get_window()
	if not Engine.is_embedded_in_editor() and DisplayServer.get_name() != "headless":
		window.mode = _window_mode
		if _window_mode == Window.MODE_WINDOWED:
			var resolution := RESOLUTIONS[_resolution]
			var work_area := DisplayServer.screen_get_usable_rect(window.current_screen)
			var decorations := window.get_size_with_decorations() - window.size
			var available := work_area.size - decorations
			var fit := minf(1.0, minf(float(available.x) / resolution.x, float(available.y) / resolution.y))
			window.size = Vector2i(Vector2(resolution) * fit)
			window.move_to_center()
	_resize_render_viewport()


func _resize_render_viewport() -> void:
	var viewport := get_viewport() as SubViewport
	if viewport == null or not viewport.get_parent() is SubViewportContainer:
		return
	var container := viewport.get_parent() as SubViewportContainer
	var canvas_size := get_window().get_visible_rect().size
	# Keep the world and UI coordinates while changing the render target size.
	var render_scale := float(RESOLUTIONS[_resolution].y) / RESOLUTIONS[0].y
	var render_size := (canvas_size * render_scale).round()
	viewport.size_2d_override = Vector2i(canvas_size)
	viewport.size = Vector2i(render_size)
	container.size = render_size
	container.scale = canvas_size / render_size


func _save_settings() -> void:
	var error := _settings.save(SETTINGS_PATH)
	if error != OK:
		push_warning("Could not save menu settings: %s" % error_string(error))
