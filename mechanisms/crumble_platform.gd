@tool
class_name CrumblePlatform
extends "res://mechanisms/floating_platform.gd"

const SURFACE_COLOR := Color(0.47, 0.39, 0.33)
const EDGE_COLOR := Color(0.74, 0.62, 0.48)

## Seconds from the first player step until the platform loses collision.
@export_range(0.0, 10.0, 0.05, "or_greater", "suffix:s") var collapse_delay := 0.5
## Seconds the platform stays collapsed. Zero makes the collapse permanent.
@export_range(0.0, 60.0, 0.05, "or_greater", "suffix:s") var restore_delay := 0.0

var _is_collapsed := false
var _collision_layer_before_collapse: int
var _collision_mask_before_collapse: int
var _was_visible: bool

@onready var _timer: Timer = $Timer
@onready var _visual: VisibilityTransition2D = $Visual


func _init() -> void:
	child_entered_tree.connect(_on_child_entered_tree)
	child_exiting_tree.connect(_on_child_exiting_tree)


func _ready() -> void:
	super._ready()
	_set_artwork_mode(AnimationMode.CRUMBLE)
	set_process(false)
	if not Engine.is_editor_hint():
		_visual.draw.connect(_draw_surface)
		_visual.queue_redraw()


func start_collapse() -> void:
	if _is_collapsed or not _timer.is_stopped():
		return
	if collapse_delay <= 0.0:
		_collapse()
	else:
		_artwork_material.set_shader_parameter(&"crumble_under_load", true)
		_timer.start(collapse_delay)
		set_process(true)


func _process(_delta: float) -> void:
	_set_artwork_progress(1.0 - _timer.time_left / _timer.wait_time)


func _collapse() -> void:
	_is_collapsed = true
	if not Engine.is_editor_hint():
		SFXController.play_event_at(&"platform_collapse", self)
	set_process(false)
	_collision_layer_before_collapse = collision_layer
	_collision_mask_before_collapse = collision_mask
	_was_visible = visible
	collision_layer = 0
	collision_mask = 0
	if restore_delay > 0.0:
		_timer.start(restore_delay)
	if _was_visible and _has_platform_artwork():
		# Keep the face open during the fall, even if its entrance was interrupted.
		_visual.set_revealed_immediately(true)
		_break_artwork(_visual.exit_duration).finished.connect(_finish_artwork_collapse)
	elif _was_visible:
		_visual.disappear()
	elif restore_delay <= 0.0:
		queue_free()


func _on_timer_timeout() -> void:
	if not _is_collapsed:
		_collapse()
		return
	collision_layer = _collision_layer_before_collapse
	collision_mask = _collision_mask_before_collapse
	visible = _was_visible
	_is_collapsed = false
	var was_breaking := _breakup != null
	_reset_artwork_animation()
	_artwork_material.set_shader_parameter(&"crumble_under_load", false)
	if _was_visible:
		if was_breaking:
			_visual.set_revealed_immediately(false)
		_visual.appear()


func _finish_artwork_collapse() -> void:
	_visual.set_revealed_immediately(false)
	_on_transition_finished(false)


func _on_transition_finished(revealed: bool) -> void:
	if not revealed and _is_collapsed:
		hide()
		if _timer.is_stopped():
			queue_free()


func _draw_surface() -> void:
	if _has_platform_artwork():
		return
	for child in get_children():
		if (child is CollisionShape2D or child is CollisionPolygon2D) and child.visible:
			PlatformSurface.draw_collision(child, SURFACE_COLOR, EDGE_COLOR, _visual)


func _on_child_entered_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		if Engine.is_editor_hint():
			child.draw.connect(_draw_legacy_collision.bind(child))
			child.queue_redraw()
		else:
			child.item_rect_changed.connect(_redraw_surface)
			child.visibility_changed.connect(_redraw_surface)
			_redraw_surface()


func _on_child_exiting_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		if Engine.is_editor_hint():
			child.draw.disconnect(_draw_legacy_collision.bind(child))
			child.queue_redraw()
		else:
			child.item_rect_changed.disconnect(_redraw_surface)
			child.visibility_changed.disconnect(_redraw_surface)
			_redraw_surface()


func _draw_legacy_collision(child: Node2D) -> void:
	if not _has_platform_artwork():
		PlatformSurface.draw_collision(child, SURFACE_COLOR, EDGE_COLOR)


func _on_platform_artwork_changed(enabled: bool) -> void:
	var legacy_crack := _visual.get_node_or_null(^"Crack") as Line2D
	if legacy_crack != null:
		var tint := Color.TRANSPARENT if enabled else legacy_crack.modulate
		RenderingServer.canvas_item_set_modulate(legacy_crack.get_canvas_item(), tint)
	_redraw_surface()


func _redraw_surface() -> void:
	if is_instance_valid(_visual):
		_visual.queue_redraw()
