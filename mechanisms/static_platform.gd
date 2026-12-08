@tool
extends "res://mechanisms/floating_platform.gd"

## Allow bodies to jump through from below and land on top.
@export var jump_through_from_below := false:
	set(value):
		jump_through_from_below = value
		for child in get_children(true):
			if child is CollisionShape2D or child is CollisionPolygon2D:
				child.one_way_collision = value

var _default_collision: CollisionShape2D


func _init() -> void:
	child_entered_tree.connect(_on_child_entered_tree)
	child_exiting_tree.connect(_on_child_exiting_tree)


func _enter_tree() -> void:
	_sync_default_collision.call_deferred()


func _ready() -> void:
	_sync_default_collision()
	super._ready()


func _sync_default_collision() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	# A custom collider controls the platform even if it is deliberately disabled.
	for child in get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			if is_instance_valid(_default_collision):
				var collider := _default_collision
				remove_child(collider)
				_default_collision = null
				collider.queue_free()
			return
	if is_instance_valid(_default_collision):
		return
	var shape := RectangleShape2D.new()
	shape.size = DEFAULT_ART_BOUNDS.size
	_default_collision = CollisionShape2D.new()
	_default_collision.name = &"DefaultPlatformCollision"
	_default_collision.position = DEFAULT_ART_BOUNDS.get_center()
	_default_collision.shape = shape
	add_child(_default_collision, false, Node.INTERNAL_MODE_FRONT)


func _on_child_entered_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		child.one_way_collision = jump_through_from_below
		child.draw.connect(_draw_legacy_collision.bind(child))
		child.queue_redraw()
		if child != _default_collision:
			_sync_default_collision.call_deferred()


func _on_child_exiting_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		child.draw.disconnect(_draw_legacy_collision.bind(child))
		if child != _default_collision:
			_sync_default_collision.call_deferred()


func _draw_legacy_collision(child: Node2D) -> void:
	if not _has_platform_artwork():
		PlatformSurface.draw_collision(child)
