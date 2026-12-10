class_name UITextureButton
extends TextureButton

@export var hover_color := Color(1.15, 1.15, 1.15, 1.0)
@export var pressed_color := Color(0.75, 0.75, 0.75, 1.0)
@export var alpha_hit_test := true

var _feedback: Tween


func _ready() -> void:
	resized.connect(_center_pivot)
	mouse_entered.connect(_update_feedback)
	mouse_exited.connect(_update_feedback)
	button_down.connect(_update_feedback)
	button_up.connect(_update_feedback)
	focus_entered.connect(_update_feedback)
	focus_exited.connect(_update_feedback)
	visibility_changed.connect(_update_feedback)
	_center_pivot()
	refresh_click_mask()


func refresh_click_mask() -> void:
	texture_click_mask = null
	if alpha_hit_test and texture_normal != null:
		var mask := BitMap.new()
		mask.create_from_image_alpha(texture_normal.get_image(), 0.1)
		texture_click_mask = mask
	_update_feedback()


func _center_pivot() -> void:
	pivot_offset = size * 0.5


func _update_feedback() -> void:
	if _feedback != null:
		_feedback.kill()
	var active := not disabled and (is_hovered() or has_focus())
	var tint := hover_color if active else Color.WHITE
	var target_scale := Vector2.ONE * (1.035 if active else 1.0)
	if not disabled and is_pressed():
		tint = pressed_color
		target_scale = Vector2.ONE * 0.96
	_feedback = create_tween().set_parallel(true)
	_feedback.tween_property(self, "self_modulate", tint, 0.08)
	_feedback.tween_property(self, "scale", target_scale, 0.08)
