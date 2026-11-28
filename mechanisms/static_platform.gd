@tool
extends StaticBody2D

const BASE_SCENE_PATH := "res://mechanisms/static_platform.tscn"
const PlatformSurface := preload("res://mechanisms/platform_surface.gd")

## Allow bodies to jump through from below and land on top.
@export var jump_through_from_below := false:
	set(value):
		jump_through_from_below = value
		for child in get_children():
			if child is CollisionShape2D or child is CollisionPolygon2D:
				child.one_way_collision = value

var _template_shape_owner := -1


func _init() -> void:
	child_entered_tree.connect(_on_child_entered_tree)
	child_exiting_tree.connect(_on_child_exiting_tree)


func _enter_tree() -> void:
	if Engine.is_editor_hint() and scene_file_path == BASE_SCENE_PATH:
		# Godot checks for shape owners. An empty owner suppresses the template's warning without adding geometry.
		_template_shape_owner = create_shape_owner(self)


func _exit_tree() -> void:
	if _template_shape_owner != -1:
		remove_shape_owner(_template_shape_owner)
		_template_shape_owner = -1


func _on_child_entered_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		child.one_way_collision = jump_through_from_below
		child.draw.connect(PlatformSurface.draw_collision.bind(child))
		child.queue_redraw()


func _on_child_exiting_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		child.draw.disconnect(PlatformSurface.draw_collision.bind(child))
