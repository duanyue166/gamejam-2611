extends RoomPhase

const Hoist := preload("res://stages/stage_boss/hoist.gd")

@export_multiline var hint: String
@export var defeat_dialogue: DialogueData
@onready var knight: Knight = $Knight

func _ready() -> void:
	knight.defeated.connect(_on_knight_defeated, CONNECT_DEFERRED)
	var shuttle := get_node_or_null("Mechanisms/MovingPlatform") as MovingPlatform
	if shuttle != null:
		shuttle.arrived.connect(func():
			if shuttle.global_position.is_equal_approx(shuttle.anchor_b.global_position):
				shuttle.move_back()
			else:
				shuttle.move_on())
		shuttle.move_on()


func _on_knight_defeated() -> void:
	var hoist := get_node_or_null("Hoist") as Hoist
	if hoist != null:
		await hoist.wait_for_drop()

	var sequence := EventSequenceContext.new()
	sequence.player = get_tree().get_first_node_in_group(&"player") as Player
	sequence.dialogue_ui = get_tree().get_first_node_in_group(&"dialogue_ui") as DialogueUI
	add_child(sequence)
	if sequence.player != null:
		sequence.player.set_event_input_locked(sequence, true)
	_focus_defeated_knight(sequence)
	sequence.advanced.connect(knight.settle_after_defeat)
	while sequence.running and knight.sprite.is_playing():
		await sequence.advanced
	sequence.advanced.disconnect(knight.settle_after_defeat)

	var completed := sequence.running
	if completed and defeat_dialogue != null and sequence.dialogue_ui != null:
		completed = await sequence.play_dialogue(defeat_dialogue)
	sequence.finish()
	sequence.queue_free()
	if not completed or not is_inside_tree() or is_queued_for_deletion():
		return
	if knight.profile.phase == 3:
		$Mechanisms.queue_free()
		knight.queue_free()
	finished()


func _focus_defeated_knight(sequence: EventSequenceContext) -> void:
	var camera := get_viewport().get_camera_2d() as CameraController
	if camera == null:
		return
	var focus := CameraEventTrigger.new()
	focus.manual_only = true
	focus.overrides = CameraProfile.Override.FOLLOW_TARGET
	focus.follow_target = knight
	sequence.add_child(focus)
	sequence.camera = camera
	camera.set_event_override(sequence, focus)


func spike_entered(body: Node2D) -> void:
	if body is Knight:
		body.take_environment_damage(1, $Mechanisms/Spikes)


func plate_pressed(plate_path: NodePath, volley_paths: PackedStringArray) -> void:
	# Phase 3 inherits the plate connections and uses the hoist.
	if knight.profile.phase != 2:
		return
	var plate := get_node(plate_path) as PressurePlate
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
					for path in volley_paths:
						var volley := get_node(NodePath(path)) as ArrowTrap
						volley.blast()
					return
