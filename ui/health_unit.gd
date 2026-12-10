@tool
class_name HealthUnit
extends TextureRect

@export var full_texture: Texture2D
@export var bitten_texture: Texture2D
@export var empty_texture: Texture2D

# AnimationPlayer drives this index so replacement textures use the same timeline.
var damage_frame := 0:
	set(value):
		damage_frame = clampi(value, 0, 2)
		texture = [full_texture, bitten_texture, empty_texture][damage_frame]

var _filled := true

@onready var _animation: AnimationPlayer = $AnimationPlayer


func set_filled(filled: bool, animate := true) -> void:
	if filled == _filled and animate:
		return
	_filled = filled
	_animation.stop()
	if not filled and animate:
		_animation.play(&"damage")
		_animation.advance(0.0)
	else:
		damage_frame = 0 if filled else 2
