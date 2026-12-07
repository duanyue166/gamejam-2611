class_name RigidBodySupport
extends RayCast2D

const PLAYER_PUSHABLE_LAYER := 8

@export var rider_shape: CollisionShape2D
## Relative weight on scripted seesaws.
@export_range(0.0, 4.0, 0.05) var seesaw_weight := 1.0

var supporting_raft: WoodenRaft

@onready var _rider := get_parent() as CharacterBody2D


func apply_load(weight: Vector2, fall_speed: float) -> void:
	supporting_raft = null
	if not _rider.is_on_floor():
		return
	var capsule := rider_shape.shape as CapsuleShape2D
	if capsule == null:
		return

	# On a slope the capsule contacts the floor off-center.
	var up := _rider.up_direction
	var cap_center := rider_shape.global_position - up * (capsule.height * 0.5 - capsule.radius)
	var foot := cap_center - _rider.get_floor_normal() * capsule.radius
	global_position = foot + up * capsule.radius
	target_position = to_local(foot - up * 2.0)
	collision_mask = _rider.collision_mask
	# Sample the support after the rider's move_and_slide().
	force_raycast_update()
	if not is_colliding():
		return
	if get_collision_normal().dot(up) < cos(_rider.floor_max_angle):
		return

	var collider := get_collider()
	if collider is WoodenRaft:
		supporting_raft = collider
		if not supporting_raft.freeze:
			supporting_raft.apply_rider_load(weight, fall_speed, up, _rider is PlayerStone)
		return
	if collider is CrumblePlatform and _rider.is_in_group(&"player"):
		collider.start_collapse()
		return
	if collider is AnimatableBody2D and collider.get_parent() is Seesaw:
		var seesaw := collider.get_parent() as Seesaw
		seesaw.add_rider_load(get_collision_point(), weight, seesaw_weight, fall_speed)
		return

	var body := collider as RigidBody2D
	if body == null or body.freeze or not body.get_collision_layer_value(PLAYER_PUSHABLE_LAYER):
		return
	var offset := get_collision_point() - body.global_position
	body.apply_force(weight, offset)
	if fall_speed > 0.0:
		body.apply_impulse(-up * fall_speed, offset)
