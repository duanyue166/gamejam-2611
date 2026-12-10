class_name FailureUI
extends Control

signal restart_requested
signal main_menu_requested

const DESIGN_SIZE := Vector2(1920, 1080)

@onready var _content: Control = $Content
@onready var _animation: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	resized.connect(_fit_layout)
	$Content/Buttons/Restart.pressed.connect(restart_requested.emit)
	$Content/Buttons/MainMenu.pressed.connect(main_menu_requested.emit)
	for button: TextureButton in [$Content/Buttons/Restart, $Content/Buttons/MainMenu]:
		button.pressed.connect(AudioManager.sfx.play_event.bind(&"ui_confirm"))
	_fit_layout()
	if visible:
		play_intro()


func play_intro() -> void:
	_animation.play(&"RESET")
	_animation.advance(0.0)
	_animation.play(&"intro")
	_animation.advance(0.0)


func reset_intro() -> void:
	_animation.play(&"RESET")
	_animation.advance(0.0)
	_animation.stop()


func _fit_layout() -> void:
	var ratio := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	_content.scale = Vector2.ONE * ratio
	_content.position = (size - DESIGN_SIZE * ratio) * 0.5
