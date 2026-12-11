class_name PlayerStone
extends CharacterBody2D

const DIRT_ATTACK_SCENE: PackedScene = preload("res://combat/dirt_attack_area.tscn")
const CONTROLLED_COLLISION_LAYER := 10
const PLAYER_AIR_WALL_LAYER := 14
const TRANSFORM_FLOOR_SNAP := 2.0

@onready var platform: AnimatableBody2D = $Platform
@onready var _platform_shape: CollisionShape2D = $Platform/PlatformShape
@onready var _platform_timer: Timer = $PlatformTimer
@onready var _animation_player: AnimationPlayer = $AnimationPlayer
@onready var _impact: AnimatedSprite2D = $VFX
@onready var _falling_attack: EnemyAttackArea = $FallingAttackArea
@onready var _fragments: CPUParticles2D = $ShatterFragments
@onready var collision_shape: CollisionShape2D = $CollisionShape
@onready var _rigid_body_support: RigidBodySupport = $RigidBodySupport

var _was_on_floor := false
var _transform_floor_snap := 0.0
var _gravity_scale := 1.0
var airborne_peak := 0.0
var just_launched := false
var controlling_player: Player:
	set(value):
		controlling_player = value
		set_collision_layer_value(CONTROLLED_COLLISION_LAYER, value != null)
		set_collision_mask_value(PLAYER_AIR_WALL_LAYER, value != null)
		var stone_sprite := $PlayerStone as Sprite2D
		stone_sprite.material = value.sprite.material if value != null else null
		stone_sprite.light_mask = value.sprite.light_mask if value != null else 1


func _ready() -> void:
	add_collision_exception_with(platform)
	airborne_peak = global_position.dot(up_direction)
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	move_as_stone(delta)


func begin(
	player_up: Vector2, player_velocity: Vector2, grounded: bool,
	player_peak := -INF, gravity_scale := 1.0, player_floor_snap := TRANSFORM_FLOOR_SNAP
) -> void:
	up_direction = player_up
	velocity = -up_direction * maxf(player_velocity.dot(-up_direction), 0.0)
	_was_on_floor = grounded
	_transform_floor_snap = maxf(player_floor_snap, TRANSFORM_FLOOR_SNAP) if grounded else 0.0
	_gravity_scale = gravity_scale
	var elevation := global_position.dot(up_direction)
	airborne_peak = elevation if grounded else maxf(player_peak, elevation)
	if up_direction == Vector2.DOWN:
		var mirror_y := 2.0 * collision_shape.position.y
		_impact.position.y = mirror_y - _impact.position.y
		_impact.flip_v = true
		_falling_attack.position.y = mirror_y - _falling_attack.position.y
		_falling_attack.scale.y = -1.0
	if grounded:
		# The stone and player colliders have slightly different heights.
		var previous_snap := floor_snap_length
		floor_snap_length = maxf(previous_snap, _transform_floor_snap)
		apply_floor_snap()
		floor_snap_length = previous_snap


func move_as_stone(delta: float, sink_speed := INF) -> void:
	var gravity := get_gravity() * Vector2(1.0, -up_direction.y) * _gravity_scale
	if sink_speed < INF:
		gravity.y = absf(gravity.y)
	if not just_launched:
		velocity += gravity * delta
	velocity.y = minf(velocity.y, sink_speed)
	just_launched = false
	var incoming_velocity := velocity
	var fall_speed := 0.0 if _was_on_floor else -incoming_velocity.dot(up_direction)
	var previous_position := global_position
	_move_with_transform_snap()
	_rigid_body_support.apply_load(gravity, fall_speed)
	var motion := global_position - previous_position
	var on_floor := is_on_floor()
	if on_floor and fall_speed > 0.0:
		on_floor = not _break_through_planks(up_direction, fall_speed)
	if is_on_ceiling():
		_break_through_planks(-up_direction, incoming_velocity.dot(up_direction))
	var elevation := global_position.dot(up_direction)
	var fall_height := airborne_peak - elevation
	airborne_peak = elevation if on_floor else maxf(airborne_peak, elevation)
	# Use the actual fall motion, including the last segment before hitting the floor.
	if not _was_on_floor and motion.dot(up_direction) < 0.0:
		_falling_attack.hit_along_motion(motion)
	if on_floor and not _was_on_floor:
		_spawn_dirt_attack()
		_falling_attack.reset_hits()
		_impact.show()
		_impact.play(&"pound")
		_impact.set_frame_and_progress(0, 0.0)
		$LandingSound.play_event()
	_was_on_floor = on_floor
	var launch_velocity := Trampoline.get_bounce_velocity(self, incoming_velocity, gravity, delta, fall_height)
	if launch_velocity == Vector2.ZERO and not _platform_timer.is_stopped():
		launch_velocity = Trampoline.get_side_bounce_velocity(self, incoming_velocity, gravity, delta)
	if launch_velocity != Vector2.ZERO:
		launch(launch_velocity)


func _move_with_transform_snap() -> void:
	if _transform_floor_snap == 0.0:
		move_and_slide()
		return
	var previous_snap := floor_snap_length
	var previous_leave := platform_on_leave
	floor_snap_length = maxf(previous_snap, _transform_floor_snap)
	# A brief loss of contact while changing colliders is not a departure from the platform.
	platform_on_leave = PLATFORM_ON_LEAVE_DO_NOTHING
	move_and_slide()
	platform_on_leave = previous_leave
	floor_snap_length = previous_snap
	_transform_floor_snap = 0.0


func _break_through_planks(surface_normal: Vector2, impact_speed: float) -> bool:
	var broke_plank := false
	var has_solid_surface := false
	var speed_retention := 1.0
	var normal_min := cos(floor_max_angle)
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		if collision.get_normal().dot(surface_normal) < normal_min:
			continue
		# A rising platform can carry the stone into a ceiling even when its own velocity is downward.
		var attempted_motion := collision.get_travel() + collision.get_remainder()
		if impact_speed <= 0.0 and attempted_motion.dot(surface_normal) >= 0.0:
			continue
		var plank := collision.get_collider() as BreakablePlank
		if plank == null:
			has_solid_surface = true
		elif not plank.is_shattered() and not plank.is_queued_for_deletion():
			speed_retention *= plank.stone_speed_retention
			broke_plank = true
			plank.shatter()
	if not broke_plank or has_solid_surface:
		return false
	if impact_speed > 0.0:
		# move_and_slide stops the impact at contact. Carry the remaining speed through the broken plank.
		velocity = velocity.slide(surface_normal) - surface_normal * impact_speed * speed_retention
	return true


func launch(launch_velocity: Vector2) -> void:
	velocity = launch_velocity
	just_launched = true


func _spawn_dirt_attack() -> void:
	var dirt_attack := DIRT_ATTACK_SCENE.instantiate() as EnemyAttackArea
	dirt_attack.exclude_hits_from(_falling_attack)
	get_parent().add_child(dirt_attack)
	dirt_attack.global_position = global_position
	if up_direction == Vector2.DOWN:
		dirt_attack.global_position.y += 2.0 * collision_shape.position.y


func leave_as_platform() -> void:
	platform_on_leave = PLATFORM_ON_LEAVE_DO_NOTHING
	set_physics_process(true)
	_platform_timer.start()


func fade_out() -> void:
	_disable_collisions()
	_animation_player.play(&"fade_out")


func shatter() -> void:
	_disable_collisions()
	$PlayerStone.hide()
	_impact.hide()
	_fragments.restart()


func _disable_collisions() -> void:
	set_physics_process(false)
	platform.collision_layer = 0
	_platform_shape.set_deferred(&"disabled", true)
	collision_mask = 0


func _on_animation_finished(animation: StringName) -> void:
	if animation == &"fade_out":
		queue_free()
