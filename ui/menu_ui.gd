class_name MenuUI
extends CanvasLayer

signal start_requested
signal debug_load_requested
signal pause_toggled
signal restart_requested
signal checkpoint_return_requested
signal revive_requested
signal quick_respawn_requested
signal main_menu_requested
signal text_speed_changed(speed: DialogueTypewriter.Speed)

const SETTINGS_PATH := "user://settings.cfg"
const TEXT_SPEED_PREVIEW := "这是一段对话。这里可以预览文字出现的速度。"

@onready var _overlay: Control = $Overlay
@onready var _background: Control = %Background
@onready var _dimmer: ColorRect = %Dimmer
@onready var _main_menu: MarginContainer = %MainMenu
@onready var _modal: CenterContainer = %Modal
@onready var _pause_menu: PanelContainer = %PauseMenu
@onready var _death_menu: VBoxContainer = %DeathMenu
@onready var _settings_menu: VBoxContainer = %SettingsMenu
@onready var _start: Button = %Start
@onready var _load_scene: Button = %LoadScene
@onready var _settings_button: Button = %Settings
@onready var _continue: Button = %Continue
@onready var _revive: Button = %Revive
@onready var _fullscreen: CheckButton = %Fullscreen
@onready var _text_speed: OptionButton = %TextSpeed
@onready var _text_speed_preview: DialogueTypewriter = %TextSpeedPreview

var _settings := ConfigFile.new()
var _screen: Control
var _settings_return_screen: Control


func _ready() -> void:
	for button: BaseButton in [_start, _load_scene, _settings_button, _continue,
			%ReturnToCheckpoint, %Restart, %MainMenuButton, %PauseSettings, _revive]:
		button.pressed.connect(AudioManager.sfx.play_event.bind(&"ui_confirm"))
	%SettingsBack.pressed.connect(AudioManager.sfx.play_event.bind(&"ui_cancel"))
	_start.pressed.connect(start_requested.emit)
	_load_scene.visible = OS.is_debug_build()
	_load_scene.pressed.connect(debug_load_requested.emit)
	_settings_button.pressed.connect(_show_settings)
	%PauseSettings.pressed.connect(_show_settings)
	%Quit.pressed.connect(get_tree().quit)
	_continue.pressed.connect(pause_toggled.emit)
	%ReturnToCheckpoint.pressed.connect(checkpoint_return_requested.emit)
	%Restart.pressed.connect(restart_requested.emit)
	%MainMenuButton.pressed.connect(main_menu_requested.emit)
	_revive.pressed.connect(revive_requested.emit)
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
	_fullscreen.disabled = Engine.is_embedded_in_editor()
	var window_mode := get_tree().root.mode
	var is_fullscreen := window_mode == Window.MODE_FULLSCREEN or window_mode == Window.MODE_EXCLUSIVE_FULLSCREEN
	_fullscreen.set_pressed_no_signal(bool(_settings.get_value("display", "fullscreen", is_fullscreen)))
	if _fullscreen.button_pressed != is_fullscreen:
		_apply_fullscreen(_fullscreen.button_pressed)
	_fullscreen.toggled.connect(_on_fullscreen_toggled)


func _input(event: InputEvent) -> void:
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


func hide_menu() -> void:
	_text_speed_preview.finish_reveal()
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
	if screen != _settings_menu:
		_text_speed_preview.finish_reveal()
	_screen = screen
	var title_background := screen == _main_menu or (screen == _settings_menu and _settings_return_screen == _main_menu)
	_background.visible = title_background
	_dimmer.visible = not title_background
	_main_menu.visible = screen == _main_menu
	_modal.visible = screen != _main_menu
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
	label.text = "%d%%" % roundi(value * 100.0)
	AudioManager.set_bus_volume(bus, value)


func _on_fullscreen_toggled(enabled: bool) -> void:
	AudioManager.sfx.play_event(&"ui_confirm")
	_apply_fullscreen(enabled)
	_settings.set_value("display", "fullscreen", enabled)
	_save_settings()


func _apply_fullscreen(enabled: bool) -> void:
	if not _fullscreen.disabled:
		get_tree().root.mode = Window.MODE_FULLSCREEN if enabled else Window.MODE_WINDOWED


func _save_settings() -> void:
	var error := _settings.save(SETTINGS_PATH)
	if error != OK:
		push_warning("Could not save menu settings: %s" % error_string(error))
