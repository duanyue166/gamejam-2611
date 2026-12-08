extends RoomPhase

@export_multiline var hint: String
@export var transition_delay := 0.85
@onready var knight: Knight = $Knight

func _ready() -> void:
	knight.defeated.connect(_on_knight_defeated)
	var shuttle := get_node_or_null("Mechanisms/MovingPlatform") as MovingPlatform
	if shuttle != null:
		shuttle.arrived.connect(func():
			if shuttle.global_position.is_equal_approx(shuttle.anchor_b.global_position):
				shuttle.move_back()
			else:
				shuttle.move_on())
		shuttle.move_on()


func _on_knight_defeated() -> void:
	await get_tree().create_timer(transition_delay, false, true).timeout
	if is_inside_tree():
		if knight.profile.phase == 3:
			$Mechanisms.queue_free()
			knight.queue_free()
		finished()


func spike_entered(body: Node2D) -> void:
	if body is Knight:
		body.take_environment_damage(1, $Mechanisms/Spikes)


func plate_pressed() -> void:
	var plate: PressurePlate = $Mechanisms/Plate
	var trigger: CollisionShape2D = plate.get_node("CollisionShape2D")
	# On phase changes or rewinds the overlap list can still contain the body
	# at its old position. Fire only for a shape still touching the switch.
	for body in plate.get_overlapping_bodies():
		for id in body.get_shape_owners():
			if body.is_shape_owner_disabled(id):
				continue
			var pose: Transform2D = body.global_transform * body.shape_owner_get_transform(id)
			for i in body.shape_owner_get_shape_count(id):
				if trigger.shape.collide(trigger.global_transform, body.shape_owner_get_shape(id, i), pose):
					$Mechanisms/Volley.blast()
					return
