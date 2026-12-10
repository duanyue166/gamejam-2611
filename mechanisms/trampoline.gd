@tool
class_name Trampoline
extends StaticBody2D

## Base launch strength in pixels of vertical rise for an upward-facing bed.
@export_range(1.0, 2048.0, 1.0, "or_greater", "suffix:px") var bounce_height: float = 320.0

@onready var _bed: CollisionShape2D = $CollisionShape2D
@onready var _mushroom: AnimatedSprite2D = $CollisionShape2D/Mushroom


func _ready() -> void:
	_fit_mushroom()
	if Engine.is_editor_hint():
		_bed.draw.connect(_fit_mushroom)


static func get_bounce_velocity(body: CharacterBody2D, incoming_velocity: Vector2, gravity: Vector2, delta: float, fall_height: float) -> Vector2:
	for index in body.get_slide_collision_count():
		var collision := body.get_slide_collision(index)
		var trampoline := collision.get_collider() as Trampoline
		if trampoline == null:
			continue
		var normal := trampoline._get_active_normal(collision)
		if normal == Vector2.ZERO:
			continue
		var approach_speed := incoming_velocity.dot(normal)
		# Floor snap can land on a bed while the body is moving parallel to it.
		var landed := body.is_on_floor() and normal.dot(body.up_direction) >= cos(body.floor_max_angle)
		if approach_speed >= -0.01 and (not landed or approach_speed > 0.01):
			continue
		var opposing_gravity := maxf(-gravity.dot(normal), 0.0)
		return trampoline._bounce(normal, gravity.length(), opposing_gravity, delta, fall_height)
	return Vector2.ZERO


static func get_side_bounce_velocity(body: CharacterBody2D, incoming_velocity: Vector2, gravity: Vector2, delta: float) -> Vector2:
	# A piston can touch a stone with no horizontal movement of its own.
	for direction in [Vector2.LEFT, Vector2.RIGHT]:
		if incoming_velocity.dot(direction) < -0.01:
			continue
		var contact := body.move_and_collide(direction * body.safe_margin * 2.0, true, body.safe_margin)
		if contact == null:
			continue
		var trampoline := contact.get_collider() as Trampoline
		if trampoline == null:
			continue
		var normal := trampoline._get_active_normal(contact)
		if normal.dot(-direction) >= 0.9999:
			return trampoline._bounce(normal, gravity.length(), 0.0, delta, 0.0)
	return Vector2.ZERO


func _fit_mushroom() -> void:
	if _bed.shape == null:
		return
	var bounds := _bed.shape.get_rect()
	var frame_width := _mushroom.sprite_frames.get_frame_texture(&"idle", 0).get_width()
	_mushroom.position = Vector2(bounds.get_center().x, bounds.position.y)
	_mushroom.scale = Vector2.ONE * (bounds.size.x / frame_width)


func _bounce(normal: Vector2, gravity: float, opposing_gravity: float, delta: float, fall_height: float) -> Vector2:
	var speed := _get_launch_speed(gravity, opposing_gravity, delta, fall_height)
	if speed > 0.0:
		_mushroom.play(&"bounce")
		_mushroom.set_frame_and_progress(0, 0.0)
		$BounceSound.play_event()
	return normal * speed


func _on_bounce_animation_finished() -> void:
	_mushroom.animation = &"idle"


func _get_active_normal(contact: KinematicCollision2D) -> Vector2:
	var normal := global_transform.x.orthogonal().normalized()
	# Contact normals can vary slightly near the edge of the collision shape.
	return normal if contact.get_normal().dot(normal) >= 0.9999 else Vector2.ZERO


func _get_launch_speed(gravity: float, opposing_gravity: float, delta: float, fall_height: float) -> float:
	if gravity <= 0.0:
		return 0.0
	var height := maxf(bounce_height, fall_height * opposing_gravity / gravity)
	if height <= 0.0:
		return 0.0
	# Use the launch speed that reaches this apex when the bed faces directly against gravity.
	var ascent_steps := maxi(1, ceili(sqrt(2.0 * height / (gravity * delta * delta) + 0.25) - 0.5))
	return height / (ascent_steps * delta) + 0.5 * (ascent_steps - 1) * gravity * delta
