@tool
class_name VisibilityTransition2D
extends Node2D

signal transition_finished(revealed: bool)

## Place artwork under this node. Keep colliders and gameplay nodes beside it.
@export var effect: VisibilityTransitionEffect
@export var starts_revealed := true
@export_range(0.0, 5.0, 0.01, "or_greater", "suffix:s") var enter_duration := 0.36
@export_range(0.0, 5.0, 0.01, "or_greater", "suffix:s") var exit_duration := 0.26
@export var enter_ease := Tween.EASE_OUT
@export var exit_ease := Tween.EASE_IN
@export var transition_type := Tween.TRANS_SINE

var _rest_transform: Transform2D
var _rest_modulate: Color
var _progress := 1.0
var _target_revealed := true
var _tween: Tween


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_rest_transform = transform
	_rest_modulate = modulate
	set_revealed_immediately(starts_revealed)


func appear() -> void:
	_play(true, enter_duration, enter_ease)


func disappear() -> void:
	_play(false, exit_duration, exit_ease)


func set_revealed_immediately(revealed: bool) -> void:
	_cancel_tween()
	_target_revealed = revealed
	_apply_progress(1.0 if revealed else 0.0)
	visible = revealed


func _play(revealed: bool, duration: float, easing: Tween.EaseType) -> void:
	if _target_revealed == revealed:
		return
	_cancel_tween()
	_target_revealed = revealed
	var target := 1.0 if revealed else 0.0
	var remaining := duration * absf(target - _progress)
	if effect == null or is_zero_approx(remaining):
		_finish(revealed)
		return
	_apply_progress(_progress)
	show()
	_tween = create_tween()
	_tween.tween_method(_apply_progress, _progress, target, remaining).set_trans(transition_type).set_ease(easing)
	_tween.finished.connect(_finish.bind(revealed))


func _cancel_tween() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null


func _finish(revealed: bool) -> void:
	_tween = null
	set_revealed_immediately(revealed)
	transition_finished.emit(revealed)


func _apply_progress(progress: float) -> void:
	_progress = clampf(progress, 0.0, 1.0)
	if effect == null or _progress >= 1.0:
		transform = _rest_transform
		modulate = _rest_modulate
		return
	transform = _rest_transform * effect.sample_transform(_progress)
	var light := effect.sample_light(_progress)
	modulate = _rest_modulate * Color(light, light, light, 1.0)
