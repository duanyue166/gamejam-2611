@tool
class_name BreakablePlank
extends StaticBody2D

const PlatformSurface := preload("res://mechanisms/platform_surface.gd")
const INTACT_TEXTURE := preload("res://assets/场景物件/易碎木板常态.png")
const LEFT_FRAGMENT := preload("res://assets/场景物件/易碎木板断裂-左.png")
const RIGHT_FRAGMENT := preload("res://assets/场景物件/易碎木板断裂-右.png")
const SHATTER_DURATION := 0.32

## Fraction of the stone's vertical speed retained after breaking this plank.
@export_range(0.0, 1.0, 0.01) var stone_speed_retention := 0.55


var _shattered := false
var _intact_collision_layer: int
var _intact_collision_mask: int
var _intact_visible: bool
var _debris: Node2D


func _init() -> void:
	child_entered_tree.connect(_on_child_entered_tree)
	child_exiting_tree.connect(_on_child_exiting_tree)


func is_shattered() -> bool:
	return _shattered


func shatter() -> void:
	if is_shattered() or is_queued_for_deletion():
		return
	_shattered = true
	_intact_collision_layer = collision_layer
	_intact_collision_mask = collision_mask
	_intact_visible = visible
	if not Engine.is_editor_hint():
		SFXController.play_event_at(&"plank_break", self)
	collision_layer = 0
	collision_mask = 0
	if is_visible_in_tree():
		_debris = _spawn_fragments()
	hide()


## Restores the plank to its state before it shattered.
func reset() -> void:
	if not is_shattered():
		return
	_shattered = false
	collision_layer = _intact_collision_layer
	collision_mask = _intact_collision_mask
	if is_instance_valid(_debris):
		_debris.hide()
		_debris.queue_free()
	_debris = null
	visible = _intact_visible


func _on_child_entered_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		if not Engine.is_editor_hint():
			# A stone carried by a rising platform needs a collision with the underside.
			child.one_way_collision = false
		child.draw.connect(_draw_plank.bind(child))
		child.queue_redraw()


func _on_child_exiting_tree(child: Node) -> void:
	if child is CollisionShape2D or child is CollisionPolygon2D:
		child.draw.disconnect(_draw_plank.bind(child))
		child.queue_redraw()


func _draw_plank(collider: Node2D) -> void:
	var bounds := PlatformSurface.get_collision_rect(collider)
	if bounds.has_area():
		collider.draw_texture_rect(INTACT_TEXTURE, bounds, false)


func _spawn_fragments() -> Node2D:
	# The stone can pass through as soon as the plank breaks. Only the debris stays in the scene.
	var debris := Node2D.new()
	debris.transform = transform
	debris.modulate = modulate
	debris.z_index = z_index
	get_parent().add_child(debris)
	var tween := debris.create_tween().set_parallel()
	for child in get_children():
		var bounds := PlatformSurface.get_collision_rect(child)
		if not bounds.has_area():
			continue
		var fragment_pair := Node2D.new()
		fragment_pair.transform = (child as Node2D).transform
		debris.add_child(fragment_pair)
		var center_y := bounds.get_center().y
		var fragment_scale := bounds.size / Vector2(LEFT_FRAGMENT.get_width() + RIGHT_FRAGMENT.get_width(), INTACT_TEXTURE.get_height())
		_animate_fragment(fragment_pair, tween, LEFT_FRAGMENT, Vector2(0, -41), Vector2(bounds.position.x, center_y), fragment_scale, -1.0)
		_animate_fragment(fragment_pair, tween, RIGHT_FRAGMENT, Vector2(-RIGHT_FRAGMENT.get_width(), -40), Vector2(bounds.end.x, center_y), fragment_scale, 1.0)
	tween.tween_property(debris, ^"modulate:a", 0.0, SHATTER_DURATION * 0.65).set_delay(SHATTER_DURATION * 0.35)
	tween.chain().tween_callback(debris.queue_free)
	return debris


func _animate_fragment(pair: Node2D, tween: Tween, texture: Texture2D, offset: Vector2, anchor: Vector2, fragment_scale: Vector2, side: float) -> void:
	var fragment := Sprite2D.new()
	fragment.texture = texture
	fragment.centered = false
	fragment.offset = offset
	fragment.position = anchor
	fragment.scale = fragment_scale
	pair.add_child(fragment)
	var separation := pair.global_transform.x * side * 24.0 * fragment_scale.x
	var fall := Vector2.DOWN * (36.0 + 32.0 * fragment_scale.y)
	tween.tween_property(fragment, ^"global_position", fragment.global_position + separation + fall, SHATTER_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(fragment, ^"rotation", -side * 0.55, SHATTER_DURATION)
