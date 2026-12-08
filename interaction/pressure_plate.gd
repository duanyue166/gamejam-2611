@tool
class_name PressurePlate
extends Area2D
## Add CollisionShape2D or CollisionPolygon2D children to define the trigger area.

const PlatformSurface := preload("res://mechanisms/platform_surface.gd")
const WOOD_IDLE := preload("res://assets/场景物件/木压力板常态.png")
const WOOD_PRESSED := preload("res://assets/场景物件/木压力板压缩.png")
const STONE_IDLE := preload("res://assets/场景物件/石压力板常态.png")
const STONE_PRESSED := preload("res://assets/场景物件/石压力板压缩.png")

enum TextureVariant { WOOD, STONE }

## Emitted when the first body steps onto the plate.
signal pressed
## Emitted when the last body leaves the plate.
signal released

## Appearance of the plate. Set its collision mask separately.
@export var texture_variant: TextureVariant = TextureVariant.WOOD:
	set(value):
		texture_variant = value
		_redraw_plate()

## Fit the resting texture to the trigger bounds while keeping the pressed texture shorter.
@export var stretch_texture_to_shape := false:
	set(value):
		stretch_texture_to_shape = value
		_redraw_plate()
## Only this body can press the plate when assigned. It must still match the collision mask.
@export var trigger_body: PhysicsBody2D

var _pressed := false


func _init() -> void:
	child_entered_tree.connect(_on_child_entered_tree)
	child_exiting_tree.connect(_on_child_exiting_tree)


func _on_body_overlap_changed(_body: Node2D) -> void:
	# Evaluate after all overlap changes from this physics step, including petrification.
	_update_pressed_state.call_deferred()


func _update_pressed_state() -> void:
	var plate_occupied := false
	if monitoring:
		if trigger_body != null:
			plate_occupied = overlaps_body(trigger_body)
		else:
			# The overlap list can still contain bodies that have just left the scene tree.
			plate_occupied = get_overlapping_bodies().any(overlaps_body)
	if plate_occupied == _pressed:
		return
	_pressed = plate_occupied
	_redraw_plate()
	if _pressed:
		pressed.emit()
	else:
		released.emit()


func _on_child_entered_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		child.draw.connect(_draw_plate.bind(child))
		child.queue_redraw()


func _on_child_exiting_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		child.draw.disconnect(_draw_plate.bind(child))
		child.queue_redraw()


func _redraw_plate() -> void:
	for child in get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.queue_redraw()


func _draw_plate(collider: Node2D) -> void:
	var bounds := PlatformSurface.get_collision_rect(collider)
	if not bounds.has_area():
		return
	var is_stone := texture_variant == TextureVariant.STONE
	var idle_texture := STONE_IDLE if is_stone else WOOD_IDLE
	var pressed_texture := STONE_PRESSED if is_stone else WOOD_PRESSED
	var texture := pressed_texture if _pressed else idle_texture
	var height := bounds.size.x * texture.get_height() / texture.get_width()
	if stretch_texture_to_shape:
		height = bounds.size.y * texture.get_height() / idle_texture.get_height()
	var plate_rect := Rect2(bounds.position.x, bounds.end.y - height, bounds.size.x, height)
	collider.draw_texture_rect(texture, plate_rect, false)
