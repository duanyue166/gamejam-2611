@tool
class_name CrumblePlatform
extends StaticBody2D

const PlatformSurface := preload("res://mechanisms/platform_surface.gd")
const SURFACE_COLOR := Color(0.47, 0.39, 0.33)
const EDGE_COLOR := Color(0.74, 0.62, 0.48)

## Seconds from the first player step until the platform disappears.
@export_range(0.0, 10.0, 0.05, "or_greater", "suffix:s") var collapse_delay := 0.5
## Seconds the platform stays collapsed. Zero makes the collapse permanent.
@export_range(0.0, 60.0, 0.05, "or_greater", "suffix:s") var restore_delay := 0.0

var _is_collapsed := false
var _collision_layer_before_collapse: int
var _collision_mask_before_collapse: int
var _was_visible: bool

@onready var _timer: Timer = $Timer


func _init() -> void:
	child_entered_tree.connect(_on_child_entered_tree)
	child_exiting_tree.connect(_on_child_exiting_tree)


func start_collapse() -> void:
	if _is_collapsed or not _timer.is_stopped():
		return
	if collapse_delay <= 0.0:
		_collapse()
	else:
		_timer.start(collapse_delay)


func _collapse() -> void:
	_is_collapsed = true
	_collision_layer_before_collapse = collision_layer
	_collision_mask_before_collapse = collision_mask
	_was_visible = visible
	collision_layer = 0
	collision_mask = 0
	hide()
	if restore_delay > 0.0:
		_timer.start(restore_delay)
	else:
		queue_free()


func _on_timer_timeout() -> void:
	if not _is_collapsed:
		_collapse()
		return
	collision_layer = _collision_layer_before_collapse
	collision_mask = _collision_mask_before_collapse
	visible = _was_visible
	_is_collapsed = false


func _on_child_entered_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		child.draw.connect(PlatformSurface.draw_collision.bind(child, SURFACE_COLOR, EDGE_COLOR))
		child.queue_redraw()


func _on_child_exiting_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		child.draw.disconnect(PlatformSurface.draw_collision.bind(child, SURFACE_COLOR, EDGE_COLOR))
		child.queue_redraw()
