extends StageTemplate

@onready var _before_altar: DialogueTrigger = $BeforeAltar
@onready var _before_altar_collision: CollisionShape2D = $BeforeAltar/StaticBody2D/CollisionShape2D


func _ready() -> void:
	super._ready()
	CurseQuest.objective_changed.connect(_update_before_altar.unbind(1))
	_update_before_altar()


func _update_before_altar() -> void:
	var blocked := not CurseQuest.has_all_ingredients()
	_before_altar.visible = blocked
	_before_altar.set_trigger_active(blocked)
	_before_altar_collision.set_deferred(&"disabled", not blocked)


func _enter_tree() -> void:
	var seesaw: Node2D = $LowerForest/Seesaw
	var beam: RigidBody2D = seesaw.get_node("Beam")
	beam.add_to_group(Player.VERTICAL_PLATFORM_LAUNCH)
	var seesaw_scale := seesaw.scale
	var beam_scale := seesaw_scale * beam.scale
	if seesaw_scale.is_equal_approx(Vector2.ONE) and beam_scale.is_equal_approx(Vector2.ONE):
		return

	# Bake the authored scale before the bodies and pin joint enter the physics world.
	seesaw.scale = Vector2.ONE
	for child in seesaw.get_children():
		if child is Node2D:
			child.position *= seesaw_scale
	beam.scale = Vector2.ONE

	var log_sprite: Sprite2D = beam.get_node("Log")
	log_sprite.position *= beam_scale
	log_sprite.scale *= beam_scale
	# The beam capsule is horizontal. The two support capsules are vertical.
	_resize_seesaw_capsule(beam.get_node("CollisionShape2D"), beam_scale, beam_scale.x, beam_scale.y)
	_resize_seesaw_capsule(seesaw.get_node("Right/CollisionShape2D"), seesaw_scale, seesaw_scale.y, seesaw_scale.x)
	_resize_seesaw_capsule(seesaw.get_node("Middle/CollisionShape2D"), seesaw_scale, seesaw_scale.y, seesaw_scale.x)


func _resize_seesaw_capsule(collision: CollisionShape2D, offset_scale: Vector2, length_scale: float, radius_scale: float) -> void:
	var source := collision.shape as CapsuleShape2D
	var resized := CapsuleShape2D.new()
	resized.radius = source.radius * absf(radius_scale)
	resized.height = maxf(resized.radius * 2.0, source.height * absf(length_scale))
	collision.shape = resized
	collision.position *= offset_scale


func _on_stone_press_plate_body_entered(_body: Node2D) -> void:
	var mushroom_seal := get_node_or_null(^"WestMushroomGrove/MushroomSeal")
	if mushroom_seal != null:
		mushroom_seal.queue_free()
