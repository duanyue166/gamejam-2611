class_name Player
extends CharacterBody2D

signal health_changed(current_health: int, maximum_health: int)
signal inventory_changed
signal item_added
signal attack_started
signal died
signal rewound(from_position: Vector2)
signal checkpoint_return_requested(damage: int)

enum AnimationState { IDLE, WALK, RUN, JUMP, FALL, FALL_LOOP, ATTACK, ATTACK_END, HURT, LANDING_BUFFER }
enum StoneExit { FADE, PLATFORM, SHATTER }

const ANIMATIONS: Dictionary[AnimationState, StringName] = {
	AnimationState.IDLE: &"idle",
	AnimationState.WALK: &"walk",
	AnimationState.RUN: &"run",
	AnimationState.JUMP: &"jump",
	AnimationState.FALL: &"fall",
	AnimationState.FALL_LOOP: &"fall_loop",
	AnimationState.ATTACK: &"attack",
	AnimationState.ATTACK_END: &"attack_end",
	AnimationState.HURT: &"hurt",
	AnimationState.LANDING_BUFFER: &"landing_buffer",
}
const SWORD_ITEM_ID := "sword"
# Saved inventories use item IDs, so item resources can move independently.
const INVENTORY_ITEMS: Dictionary[String, InventoryItem] = {
	"key_forest_02a": preload("res://resources/items/key_forest_02a.tres"),
	"necromancy_stone": preload("res://resources/items/necromancy_stone.tres"),
	"ghost_face_flower": preload("res://resources/items/ghost_face_flower.tres"),
	"dragon_fang": preload("res://resources/items/dragon_fang.tres"),
	SWORD_ITEM_ID: preload("res://resources/items/sword.tres"),
}
const MOVE_MIN_SPEED := 5.0
const RUN_SPEED_RATIO := 0.7
const RUN_EXIT_RATIO := 0.75
const COYOTE_TIME := 0.1
const SPAWN_FLOOR_SEARCH_DISTANCE := 1024.0
const INVULNERABILITY_DURATION := 1.0
const BLINK_INTERVAL := 0.1
const KNOCKBACK_DURATION := 0.2
const HURT_BOUNCE_SPEED := 320.0
const STONE_BREAKER_MASK := 1 << 8
const FOOTSTEP_DISTANCE := 245.0
const FOOTSTEP_START_DISTANCE := 65.0
const FOOTSTEP_SURFACE := &"footstep_surface"
const VERTICAL_PLATFORM_LAUNCH := &"vertical_platform_launch"
const REWIND_SHADOW_SCENE: PackedScene = preload("res://rewind_shadow.tscn")
const PLAYER_STONE_SCENE: PackedScene = preload("res://player_stone.tscn")

@export var movement_data : PlayerMovementData
@export var enable_walk := false
@export var rewind_effect_layer: Node2D
@export_range(1, 99, 1, "or_greater") var max_health: int = 5
## Damage protection after returning to human form.
@export_range(0.0, 1.0, 0.01, "or_greater", "suffix:s") var stone_exit_invulnerability_duration := 0.1

var stage_actors: Node2D
var checkpoint_position: Vector2
var checkpoint_trigger: CheckpointTrigger

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var health: int = max_health
@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _rigid_body_support: RigidBodySupport = $RigidBodySupport
@onready var _hazard_detector: Area2D = $HazardDetector
@onready var _attack_area: EnemyAttackArea = $AttackArea
@onready var _attack_polygon: CollisionPolygon2D = $AttackArea/CollisionPolygon2D
@onready var _sword_slash: Polygon2D = $AttackArea/SwordSlash
@onready var _attack_animation_player: AnimationPlayer = $AnimationPlayer
@onready var _default_floor_snap_length := floor_snap_length
@onready var _sfx: SFXController = get_node("/root/AudioManager/SFXController")

var could_air_jump := false
var could_air_dash := true
var coyote_time_left := 0.0
var dash_time_left := 0.0
var dash_cooldown_left := 0.0
var dash_direction := 1.0
var gravity_sign := 1.0
var gravity_flip_cooldown_left := 0.0
var jumped_this_frame := false
var _animation_state := AnimationState.IDLE
var _landing_next_state := AnimationState.IDLE
var _rewind_shadow: RewindShadow
var _stone: PlayerStone
var _dialogue_active := false
var _event_input_locks: Dictionary[Node, bool] = {}
var _invulnerability_left := 0.0
var _stone_exit_invulnerability_left := 0.0
var _knockback_time_left := 0.0
var _knockback_velocity := 0.0
var _airborne_peak := 0.0
var _can_cut_jump := false
var _jump_cut_speed := 0.0
var _just_launched := false
var _ascending_from_trampoline := false
var _water: WaterVolume
var _water_query := PhysicsShapeQueryParameters2D.new()
var _stone_breaker_query := PhysicsShapeQueryParameters2D.new()
var _stone_shape_offset: Transform2D
var _shatter_sources: Array[int] = []
var _inventory: Dictionary[StringName, InventoryItem] = {}
var _footstep_distance_left := FOOTSTEP_START_DISTANCE

func _ready() -> void:
	_airborne_peak = global_position.dot(up_direction)
	_water_query.collision_mask = WaterVolume.COLLISION_LAYER
	_water_query.collide_with_bodies = false
	_water_query.collide_with_areas = true
	_stone_breaker_query.collision_mask = STONE_BREAKER_MASK
	_stone_breaker_query.collide_with_areas = true
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_on_sprite_frame_changed)
	_change_animation_state(AnimationState.IDLE, true)


func _exit_tree() -> void:
	_clear_rewind_anchor()


func _physics_process(delta: float) -> void:
	if _collision_shape.disabled and not is_petrified():
		_collision_shape.disabled = false
	_update_invulnerability(delta)
	if health > 0 and _update_water():
		return
	if health > 0 and _control_just_pressed(&"ability_2"):
		if is_petrified():
			_leave_stone(StoneExit.FADE)
			_update_water()
			return
		_petrify()
		_update_water()

	if is_petrified():
		if health == 0:
			return
		if _control_just_pressed(&"ability_1") and _has_rewind_anchor():
			_use_rewind()
		else:
			_stone.move_as_stone(delta, _water.sink_speed if _water != null else INF)
			var moved_up := _stone.global_position.y < global_position.y
			global_position = _stone.global_position
			if not _dialogue_active:
				var contacts := _get_stone_breakers()
				if not contacts.is_empty():
					_shatter_sources = contacts
					_leave_stone(StoneExit.SHATTER)
			_update_water(moved_up and is_petrified())
		return

	_check_hazards()
	gravity_flip_cooldown_left = maxf(gravity_flip_cooldown_left - delta, 0.0)
	update_dash_timers(delta)
	if health == 0 or _animation_state == AnimationState.HURT or _knockback_time_left > 0.0:
		_footstep_distance_left = FOOTSTEP_START_DISTANCE
		_move_while_hurt(delta)
		return

	if _control_just_pressed(&"ability_1") and _use_rewind():
		_footstep_distance_left = FOOTSTEP_START_DISTANCE
		return

	var input_axis := 0.0 if is_input_locked() else Input.get_axis(&"move_left", &"move_right")
	coyote_time_left = maxf(coyote_time_left - delta, 0.0)
	var flipped := handle_gravity_flip()
	handle_dash(input_axis)
	if dash_time_left > 0.0:
		velocity = Vector2(dash_direction * movement_data.dash_speed, 0.0)
	else:
		apply_gravity(delta)
		var wall_jumped = handle_wall_jump()
		if not wall_jumped:
			handle_jump()
		if not _just_launched:
			# planted feet while attacking on the ground: no input acceleration, friction slows to a stop
			var move_axis := 0.0 if (is_attacking() and is_on_floor()) else input_axis
			apply_acceleration(move_axis, delta)
			apply_friction(move_axis, delta)
			apply_air_resistance(move_axis, delta)
	var attack_requested := can_start_attack()
	var was_on_floor := is_on_floor() and not _just_launched
	# Moving platforms can add upward velocity when the player steps off.
	var was_ascending := velocity.dot(up_direction) > 0.0
	if not _move_with_trampoline(delta):
		return
	if dash_time_left > 0.0 and is_on_wall():
		end_dash()
	var just_left_ledge := not flipped and was_on_floor and not is_on_floor() and not was_ascending
	if just_left_ledge and _water == null:
		coyote_time_left = COYOTE_TIME
	var just_landed := not was_on_floor and is_on_floor() and not _just_launched
	update_animation(input_axis, attack_requested, just_landed)
	_update_footsteps(delta, input_axis, was_on_floor)


func _move_with_trampoline(delta: float) -> bool:
	var was_on_floor := is_on_floor() or _just_launched
	_just_launched = false
	if _water != null:
		var move_speed := _get_move_speed()
		velocity.x = clampf(velocity.x, -move_speed, move_speed)
		velocity.y = minf(velocity.y, _water.sink_speed)
	var incoming_velocity := velocity
	var fall_speed := 0.0 if is_on_floor() else -incoming_velocity.dot(up_direction)
	var previous_y := global_position.y
	_move_with_platform_launch()
	var on_floor := is_on_floor()
	if on_floor and not was_on_floor and health > 0:
		_sfx.play_event(&"jump_land")
	floor_snap_length = 5.0 if _is_on_no_snap_platform() else _default_floor_snap_length
	var elevation := global_position.dot(up_direction)
	var fall_height := _airborne_peak - elevation
	_airborne_peak = elevation if on_floor else maxf(_airborne_peak, elevation)
	if health <= 0 or _update_water(global_position.y < previous_y):
		return false
	var gravity: Vector2 = get_gravity() * Vector2(1.0, gravity_sign) * movement_data.gravity_scale
	_rigid_body_support.apply_load(gravity, fall_speed)
	var launch_velocity := Trampoline.get_bounce_velocity(self, incoming_velocity, gravity, delta, fall_height)
	if launch_velocity == Vector2.ZERO:
		_ascending_from_trampoline = (
			_ascending_from_trampoline and not is_on_ceiling() and velocity.dot(up_direction) > 0.0
		)
		return true
	if dash_time_left > 0.0:
		end_dash()
	velocity = launch_velocity
	_just_launched = true
	coyote_time_left = 0.0
	jumped_this_frame = velocity.dot(up_direction) > 0.01
	_ascending_from_trampoline = jumped_this_frame
	_can_cut_jump = false
	return true


func _move_with_platform_launch() -> void:
	var leave_mode := platform_on_leave
	var platform := _get_floor_platform() if leave_mode != PLATFORM_ON_LEAVE_DO_NOTHING else null
	if platform == null or not platform.is_in_group(VERTICAL_PLATFORM_LAUNCH) \
			or (platform.collision_layer & platform_floor_layers) == 0:
		move_and_slide()
		return

	# Read the current velocity at the rider, including the beam's rotation.
	var state := PhysicsServer2D.body_get_direct_state(platform.get_rid())
	var platform_velocity := get_platform_velocity()
	if state != null:
		platform_velocity = state.get_velocity_at_local_position(global_position - state.transform.origin)
	var launch_speed := maxf(platform_velocity.dot(up_direction), 0.0)
	platform_on_leave = PLATFORM_ON_LEAVE_DO_NOTHING
	move_and_slide()
	platform_on_leave = leave_mode
	if not is_on_floor() and not is_on_wall():
		velocity += up_direction * launch_speed


func _get_floor_platform() -> PhysicsBody2D:
	if not is_on_floor():
		return null
	for index in range(get_slide_collision_count() - 1, -1, -1):
		var contact := get_slide_collision(index)
		if contact.get_angle(up_direction) <= floor_max_angle:
			return contact.get_collider() as PhysicsBody2D
	var contact := _probe_floor()
	return contact.get_collider() as PhysicsBody2D if contact != null else null


func _is_on_no_snap_platform() -> bool:
	var contact := _probe_floor()
	if contact == null:
		return false
	var platform := contact.get_collider() as Node
	return platform != null and platform.is_in_group(&"no_snap")


func _probe_floor() -> KinematicCollision2D:
	if not is_on_floor():
		return null
	# Floor snap can find support without adding a slide collision.
	var probe_distance := maxf(_default_floor_snap_length, safe_margin)
	var contact := move_and_collide(-up_direction * probe_distance, true, safe_margin, true)
	if contact == null or contact.get_angle(up_direction) > floor_max_angle:
		return null
	return contact


func _update_footsteps(delta: float, input_axis: float, was_on_floor: bool) -> void:
	var walking := _animation_state in [AnimationState.WALK, AnimationState.RUN]
	if not walking or input_axis == 0.0 or not was_on_floor or not is_on_floor() \
			or _just_launched or dash_time_left > 0.0 or _water != null:
		_footstep_distance_left = FOOTSTEP_START_DISTANCE
		return
	var ground_velocity := get_real_velocity() - get_platform_velocity()
	var speed := ground_velocity.x * signf(input_axis)
	if speed <= MOVE_MIN_SPEED:
		return
	_footstep_distance_left -= speed * delta
	if _footstep_distance_left > 0.0:
		return
	var floor_contact := _probe_floor()
	if floor_contact == null:
		for index in get_slide_collision_count():
			var contact := get_slide_collision(index)
			if contact.get_angle(up_direction) <= floor_max_angle:
				floor_contact = contact
				break
	var surface := _get_footstep_surface(floor_contact)
	_sfx.play_event(&"footstep_forest" if surface == &"forest" else &"footstep_normal")
	_footstep_distance_left += FOOTSTEP_DISTANCE


func _get_footstep_surface(contact: KinematicCollision2D) -> StringName:
	if contact == null:
		return &"normal"
	var collider := contact.get_collider() as Node
	if collider is TileMapLayer and collider.tile_set != null:
		var layer: TileMapLayer = collider
		var data_layer := layer.tile_set.get_custom_data_layer_by_name(FOOTSTEP_SURFACE)
		if data_layer >= 0:
			var coords := layer.get_coords_for_body_rid(contact.get_collider_rid())
			if layer.physics_quadrant_size != 1:
				coords = layer.local_to_map(layer.to_local(contact.get_position() - up_direction))
			var cell := layer.get_cell_tile_data(coords)
			if cell != null:
				var surface := StringName(cell.get_custom_data_by_layer_id(data_layer))
				if not surface.is_empty():
					return surface
	return StringName(collider.get_meta(FOOTSTEP_SURFACE, &"normal")) if collider != null else &"normal"


func set_dialogue_active(active: bool) -> void:
	_dialogue_active = active
	_refresh_interaction_state()


func set_event_input_locked(source: Node, locked: bool) -> void:
	if locked:
		_event_input_locks[source] = true
	else:
		_event_input_locks.erase(source)
	_refresh_interaction_state()


func is_input_locked() -> bool:
	return _dialogue_active or not _event_input_locks.is_empty()


func _refresh_interaction_state() -> void:
	$InteractionArea.set_interaction_enabled(not is_input_locked() and health > 0 and not is_petrified())


func begin_event_control() -> bool:
	if health <= 0 or is_petrified():
		return false
	end_dash()
	_knockback_time_left = 0.0
	_change_animation_state(AnimationState.IDLE, true)
	return true


func step_event_movement(destination: Vector2, speed: float, allow_jump: bool, delta: float) -> bool:
	if health <= 0 or is_petrified():
		return false
	var move_speed := _get_move_speed() if speed <= 0.0 else speed
	var axis := signf(destination.x - global_position.x)
	var was_on_floor := is_on_floor()
	var gravity := absf(get_gravity().y * movement_data.gravity_scale)
	if allow_jump and EventActorMotion.wants_jump(self, destination, movement_data.jump_velocity, gravity, move_speed):
		jump_impulse()
	apply_gravity(delta)
	var acceleration: float = movement_data.acceleration if is_on_floor() else movement_data.air_acceleration
	var desired_speed := clampf((destination.x - global_position.x) / delta, -move_speed, move_speed)
	velocity.x = move_toward(velocity.x, desired_speed, acceleration * delta)
	_move_with_trampoline(delta)
	update_animation(axis if absf(velocity.x) > MOVE_MIN_SPEED else 0.0, false, not was_on_floor and is_on_floor())
	_update_footsteps(delta, axis, was_on_floor)
	return true


func _control_just_pressed(action: StringName) -> bool:
	return not is_input_locked() and Input.is_action_just_pressed(action)


func is_petrified() -> bool:
	return is_instance_valid(_stone)


func get_active_collision_body() -> PhysicsBody2D:
	return _stone if is_petrified() else self


func get_petrified_platform() -> PhysicsBody2D:
	return _stone.platform if is_petrified() else null


## Consume one stone-breaking hit using the normal shell exit and protection.
func shatter_petrification() -> bool:
	if _dialogue_active or not is_petrified():
		return false
	_leave_stone(StoneExit.SHATTER)
	return true


func get_projectile_target_position() -> Vector2:
	var body_shape := _stone.collision_shape if is_petrified() else _collision_shape
	return body_shape.global_position


static func from_body(body: Node2D) -> Player:
	if body is PlayerStone:
		return body.controlling_player
	return body as Player



func _petrify() -> void:
	_footstep_distance_left = FOOTSTEP_START_DISTANCE
	_stone = PLAYER_STONE_SCENE.instantiate() as PlayerStone
	_stone.controlling_player = self
	var stone_parent: Node = stage_actors if is_instance_valid(stage_actors) else get_parent()
	stone_parent.add_child(_stone)
	_stone.global_position = global_position
	var grounded := is_on_floor() and not _just_launched
	if grounded:
		# Align the two colliders at the floor before snapping the stone into contact.
		var player_bounds := _collision_shape.global_transform * _collision_shape.shape.get_rect()
		var stone_bounds := _stone.collision_shape.global_transform * _stone.collision_shape.shape.get_rect()
		var floor_offset := player_bounds.end.y - stone_bounds.end.y if up_direction == Vector2.UP \
			else player_bounds.position.y - stone_bounds.position.y
		_stone.global_position.y += floor_offset + up_direction.y * _stone.safe_margin
	_stone.reset_physics_interpolation()
	_stone.begin(
		up_direction, velocity, grounded,
		_airborne_peak, movement_data.gravity_scale, floor_snap_length
	)
	_stone_breaker_query.shape = _stone.collision_shape.shape
	_stone_breaker_query.margin = _stone.safe_margin + 0.1
	_stone_shape_offset = _stone.global_transform.affine_inverse() * _stone.collision_shape.global_transform
	if _just_launched:
		_stone.launch(velocity)
	elif _ascending_from_trampoline:
		_stone.velocity = up_direction * maxf(velocity.dot(up_direction), 0.0)
	velocity = Vector2.ZERO
	_just_launched = false
	_ascending_from_trampoline = false
	dash_time_left = 0.0
	coyote_time_left = 0.0
	jumped_this_frame = false
	_can_cut_jump = false
	_knockback_time_left = 0.0
	_collision_shape.disabled = true
	$InteractionArea.set_interaction_enabled(false)
	if is_attacking():
		_change_animation_state(AnimationState.IDLE)
	sprite.hide()
	_sfx.play_event(&"stone_transform")


func _leave_stone(exit: StoneExit) -> void:
	var stone := _stone
	_stone = null
	stone.controlling_player = null
	velocity = stone.velocity
	_just_launched = stone.just_launched
	_airborne_peak = stone.airborne_peak
	match exit:
		StoneExit.FADE:
			stone.fade_out()
		StoneExit.PLATFORM:
			stone.leave_as_platform()
		StoneExit.SHATTER:
			stone.shatter()
	# After a rewind, keep the collider off until physics has moved it to the anchor.
	_collision_shape.disabled = exit == StoneExit.PLATFORM
	_refresh_interaction_state()
	_stone_exit_invulnerability_left = stone_exit_invulnerability_duration
	sprite.show()
	_change_animation_state(AnimationState.IDLE, true)


func _get_stone_breakers() -> Array[int]:
	_stone_breaker_query.transform = global_transform * _stone_shape_offset
	var contacts: Array[int] = []
	for hit in get_world_2d().direct_space_state.intersect_shape(_stone_breaker_query):
		contacts.append(hit.collider_id)
	return contacts


func _has_rewind_anchor() -> bool:
	return is_instance_valid(_rewind_shadow) and not _rewind_shadow.is_queued_for_deletion()


func _use_rewind() -> bool:
	if _has_rewind_anchor():
		var anchor_position := _rewind_shadow.global_position
		var from_position := global_position
		_clear_rewind_anchor()
		global_position = anchor_position
		reset_physics_interpolation()
		if is_petrified():
			_leave_stone(StoneExit.PLATFORM)
		velocity = Vector2.ZERO
		dash_time_left = 0.0
		coyote_time_left = 0.0
		_airborne_peak = global_position.dot(up_direction)
		_can_cut_jump = false
		_just_launched = false
		_ascending_from_trampoline = false
		_sfx.play_event(&"rewind_finish")
		rewound.emit(from_position)
		_update_water()
		return true

	if is_instance_valid(rewind_effect_layer):
		var shadow := REWIND_SHADOW_SCENE.instantiate() as RewindShadow
		rewind_effect_layer.add_child(shadow)
		shadow.global_position = global_position
		shadow.capture_frame(sprite)
		shadow.expired.connect(_on_rewind_shadow_expired)
		_rewind_shadow = shadow
		shadow.start_hold_sound()
	return false


func _clear_rewind_anchor() -> void:
	if _has_rewind_anchor():
		_rewind_shadow.consume()
	_rewind_shadow = null


func _on_rewind_shadow_expired(shadow: RewindShadow) -> void:
	if _rewind_shadow == shadow:
		_rewind_shadow = null

func set_gravity_inverted(inverted: bool) -> void:
	_can_cut_jump = false
	_just_launched = false
	_ascending_from_trampoline = false
	gravity_sign = -1.0 if inverted else 1.0
	up_direction = Vector2.DOWN if inverted else Vector2.UP
	_airborne_peak = global_position.dot(up_direction)
	sprite.flip_v = inverted
	if is_attacking():
		_update_attack_area_direction()

func handle_gravity_flip() -> bool:
	if not movement_data.enable_gravity_flip:
		return false
	if gravity_flip_cooldown_left > 0.0:
		return false
	if not _control_just_pressed(&"flip_gravity"):
		return false
	set_gravity_inverted(gravity_sign > 0.0)
	gravity_flip_cooldown_left = movement_data.gravity_flip_cooldown
	coyote_time_left = 0.0
	# keep momentum already heading toward the new gravity, otherwise snap to a small push
	var toward_new := velocity.y * gravity_sign
	velocity.y = gravity_sign * maxf(toward_new, movement_data.gravity_flip_speed)
	return true

func update_dash_timers(delta: float) -> void:
	dash_cooldown_left = maxf(dash_cooldown_left - delta, 0.0)
	if dash_time_left > 0.0:
		dash_time_left -= delta
		if dash_time_left <= 0.0:
			end_dash()

func end_dash() -> void:
	dash_time_left = 0.0
	velocity.x = clampf(velocity.x, -movement_data.speed, movement_data.speed)

func handle_dash(input_axis: float) -> void:
	if is_on_floor():
		could_air_dash = true
	if not movement_data.enable_dash or _just_launched or _water != null:
		return
	if dash_time_left > 0.0 or dash_cooldown_left > 0.0:
		return
	if not _control_just_pressed(&"dash"):
		return
	if not is_on_floor():
		if not could_air_dash:
			return
		could_air_dash = false
	if input_axis != 0:
		dash_direction = signf(input_axis)
	else:
		dash_direction = -1.0 if sprite.flip_h else 1.0
	dash_time_left = movement_data.dash_duration
	dash_cooldown_left = movement_data.dash_duration + movement_data.dash_cooldown

func apply_gravity(delta: float) -> void:
	if _just_launched or (is_on_floor() and (_water == null or gravity_sign > 0.0)):
		return
	var gravity := get_gravity()
	gravity.y = gravity.y * gravity_sign if _water == null else absf(gravity.y)
	velocity += gravity * delta * movement_data.gravity_scale

func jump_impulse(strength := 1.0) -> void:
	var jump_speed: float = movement_data.jump_velocity
	if _water != null:
		jump_speed *= _water.jump_speed_multiplier
	velocity.y = jump_speed * strength * gravity_sign
	_jump_cut_speed = jump_speed * 0.5
	coyote_time_left = 0.0
	jumped_this_frame = true
	_ascending_from_trampoline = false
	_can_cut_jump = true

func handle_wall_jump() -> bool:
	if not movement_data.enable_wall_jump or _just_launched or _water != null:
		return false
	if not is_on_wall():
		return false
	could_air_jump = true
	if is_on_floor():
		return false
	if not _jump_just_pressed():
		return false
	var wall_normal = get_wall_normal()
	if wall_normal == Vector2.LEFT:
		velocity.x = movement_data.speed * wall_normal.x
		jump_impulse()
		print_debug('wall jump left')
		return true
	if wall_normal == Vector2.RIGHT:
		velocity.x = movement_data.speed * wall_normal.x
		jump_impulse()
		print_debug('wall jump right')
		return true
	print_debug('bug')
	return false
		
func handle_jump():
	if is_on_floor():
		could_air_jump = true
		if not _just_launched and velocity.dot(up_direction) <= 0.0 and _jump_just_pressed():
			jump_impulse()
			return
	else:
		if _water == null and _jump_just_pressed():
			if coyote_time_left > 0.0:
				jump_impulse()
				print_debug('coyote jump')
				return
			if movement_data.enable_air_jump and could_air_jump:
				jump_impulse(0.8)
				print_debug('air jump')
				could_air_jump = false
				return
		if _can_cut_jump and _jump_just_released():
			if velocity.y * gravity_sign < _jump_cut_speed:
				velocity.y = _jump_cut_speed * gravity_sign
				return

func _jump_just_pressed() -> bool:
	return _control_just_pressed(&"jump") or _control_just_pressed(&"jump_space")

func _jump_just_released() -> bool:
	return not is_input_locked() and (
		Input.is_action_just_released(&"jump") or Input.is_action_just_released(&"jump_space")
	)

func _get_move_speed() -> float:
	return movement_data.speed if _water == null else movement_data.speed * _water.move_speed_multiplier

func apply_acceleration(input_axis, delta):
	if input_axis:
		if is_on_floor():
			velocity.x = move_toward(velocity.x , _get_move_speed() * input_axis, movement_data.acceleration * delta)
		else:
			velocity.x = move_toward(velocity.x , _get_move_speed() * input_axis, movement_data.air_acceleration * delta)
		
func apply_friction(input_axis, delta):
	if input_axis == 0 and is_on_floor():
		velocity.x = move_toward(velocity.x, 0, movement_data.friction * delta)

func apply_air_resistance(input_axis, delta):
	if input_axis == 0 and not is_on_floor():
		velocity.x = move_toward(velocity.x, 0, movement_data.air_resistance * delta)

func update_animation(input_axis: float, attack_requested: bool, just_landed := false) -> void:
	var restart_jump := jumped_this_frame
	jumped_this_frame = false
	var on_floor := is_on_floor()
	var dashing := dash_time_left > 0.0
	var attacking := is_attacking()
	var recovering := _animation_state == AnimationState.ATTACK_END
	if not restart_jump and not dashing:
		if attacking:
			return
		if recovering and on_floor and not attack_requested and input_axis == 0.0:
			return
	if dashing:
		sprite.flip_h = dash_direction < 0.0
	elif input_axis != 0.0:
		sprite.flip_h = input_axis < 0.0

	if attack_requested:
		_change_animation_state(AnimationState.ATTACK)
		return
	if just_landed and not restart_jump:
		_landing_next_state = AnimationState.IDLE
		_change_animation_state(AnimationState.LANDING_BUFFER, true)

	var in_landing_buffer := _animation_state == AnimationState.LANDING_BUFFER
	var next_state := _animation_state
	if on_floor and not restart_jump:
		next_state = pick_ground_anim_state()
	elif restart_jump:
		next_state = AnimationState.JUMP
	elif not dashing or attacking or recovering or in_landing_buffer:
		# An air dash keeps its current pose unless it has to leave an attack or landing.
		next_state = pick_air_anim_state()
	if in_landing_buffer:
		_landing_next_state = next_state
	else:
		_change_animation_state(next_state, restart_jump)

func _change_animation_state(next_state: AnimationState, restart := false) -> void:
	if _animation_state == next_state and not restart:
		return
	if is_attacking():
		_attack_animation_player.stop()
		_attack_polygon.disabled = true
		_attack_polygon.hide()
		_sword_slash.hide()
	_animation_state = next_state
	sprite.play(ANIMATIONS[next_state])
	if restart:
		sprite.set_frame_and_progress(0, 0.0)
	if is_attacking():
		_attack_area.reset_hits()
		_update_attack_area_direction()
		_attack_animation_player.play(ANIMATIONS[next_state])
		_attack_animation_player.advance(0.0)
		attack_started.emit()

func _update_attack_area_direction() -> void:
	var direction := Vector2(-1.0 if sprite.flip_h else 1.0, gravity_sign)
	var offset := sprite.position * (Vector2.ONE - direction)
	_attack_area.transform = Transform2D(0.0, direction, 0.0, offset)

func _on_sprite_frame_changed() -> void:
	# With no movement to resume, play both landing frames before returning to idle.
	if _animation_state == AnimationState.LANDING_BUFFER and _landing_next_state != AnimationState.IDLE:
		_change_animation_state(_landing_next_state)

func _on_animation_finished() -> void:
	match _animation_state:
		AnimationState.FALL:
			_change_animation_state(AnimationState.FALL_LOOP)
		AnimationState.LANDING_BUFFER:
			_change_animation_state(_landing_next_state)
		AnimationState.ATTACK:
			if is_on_floor():
				_change_animation_state(AnimationState.ATTACK_END)
			else:
				_change_animation_state(pick_air_anim_state())
		AnimationState.ATTACK_END:
			_change_animation_state(AnimationState.IDLE)
		AnimationState.HURT:
			if health > 0:
				_change_animation_state(pick_ground_anim_state() if is_on_floor() else pick_air_anim_state())

func is_attacking() -> bool:
	return _animation_state == AnimationState.ATTACK

func can_start_attack() -> bool:
	return (
		has_item(SWORD_ITEM_ID)
		and _control_just_pressed(&"attack")
		and dash_time_left <= 0.0
		and not is_attacking()
	)

func pick_ground_anim_state() -> AnimationState:
	var speed_x := absf(velocity.x)
	if speed_x < MOVE_MIN_SPEED:
		return AnimationState.IDLE
	if not enable_walk:
		return AnimationState.RUN
	var run_speed: float = movement_data.speed * RUN_SPEED_RATIO
	if _animation_state == AnimationState.RUN:
		run_speed *= RUN_EXIT_RATIO
	return AnimationState.RUN if speed_x >= run_speed else AnimationState.WALK


func pick_air_anim_state() -> AnimationState:
	if velocity.y * gravity_sign < 0.0:
		return AnimationState.JUMP
	if _animation_state == AnimationState.FALL_LOOP:
		return AnimationState.FALL_LOOP
	return AnimationState.FALL


func take_damage(amount: int, source_position: Vector2) -> void:
	if amount <= 0 or health <= 0 or _dialogue_active or _is_invulnerable() or is_petrified():
		return

	health = maxi(health - amount, 0)
	$HurtSound.play_event()
	_invulnerability_left = INVULNERABILITY_DURATION
	sprite.show()
	dash_time_left = 0.0
	coyote_time_left = 0.0
	jumped_this_frame = false
	_can_cut_jump = false
	_just_launched = false
	_ascending_from_trampoline = false

	var direction := signf(global_position.x - source_position.x)
	if direction == 0.0:
		direction = 1.0 if sprite.flip_h else -1.0
	var distance := maxf(movement_data.knockback_distance, 0.0)
	_knockback_velocity = direction * distance / KNOCKBACK_DURATION
	_knockback_time_left = KNOCKBACK_DURATION if distance > 0.0 else 0.0
	velocity = up_direction * HURT_BOUNCE_SPEED if distance > 0.0 else Vector2.ZERO
	_change_animation_state(AnimationState.HURT, true)
	_notify_health_changed()


func _notify_health_changed() -> void:
	var is_fatal := health == 0
	if is_fatal:
		$InteractionArea.clear_feedback()
		$InteractionArea.set_interaction_enabled(false)
	health_changed.emit(health, max_health)
	if is_fatal:
		died.emit()


func add_item(item: InventoryItem) -> bool:
	if item == null or item.id.is_empty() or has_item(item.id):
		return false
	_inventory[item.id] = item
	inventory_changed.emit()
	item_added.emit()
	return true


func remove_item(item_id: StringName) -> void:
	if _inventory.erase(item_id):
		inventory_changed.emit()


func has_item(item_id: StringName) -> bool:
	return _inventory.has(item_id)


func get_inventory_items() -> Array[InventoryItem]:
	var items: Array[InventoryItem] = []
	items.assign(_inventory.values())
	return items


func capture_inventory() -> Array[String]:
	var item_ids: Array[String] = []
	item_ids.assign(_inventory.keys())
	return item_ids


func restore_inventory(item_ids: Array) -> void:
	var restored: Dictionary[StringName, InventoryItem] = {}
	for item_id in item_ids:
		var item := INVENTORY_ITEMS.get(item_id) as InventoryItem
		if item != null:
			restored[item.id] = item
	_inventory = restored
	inventory_changed.emit()


func clear_inventory() -> void:
	if not _inventory.is_empty():
		_inventory.clear()
		inventory_changed.emit()


func on_checkpoint_reached(body: Player, world_position: Vector2, trigger: CheckpointTrigger) -> void:
	if body == self and health > 0:
		var activated := checkpoint_trigger != trigger
		set_checkpoint(world_position, trigger)
		if activated:
			_sfx.play_event(&"checkpoint_reached")
			$InteractionArea.show_feedback("已设置重生点", Color("80e899"))


func set_checkpoint(world_position: Vector2, trigger: CheckpointTrigger = null) -> void:
	var previous_trigger := checkpoint_trigger
	checkpoint_position = world_position
	checkpoint_trigger = trigger
	if previous_trigger == trigger:
		return
	if is_instance_valid(previous_trigger) and previous_trigger.is_inside_tree():
		previous_trigger.set_checked(false)
	if trigger != null:
		trigger.set_checked(true)


func request_checkpoint_return(damage: int) -> void:
	if health > 0:
		checkpoint_return_requested.emit(damage)


func apply_dead_zone_damage(amount: int) -> void:
	if _dialogue_active:
		return
	var previous_health := health
	health = maxi(health - amount, 0)
	if health < previous_health:
		$HurtSound.play_event()
	_invulnerability_left = INVULNERABILITY_DURATION
	_notify_health_changed()


func respawn(spawn_position: Vector2, snap_to_ground := false) -> void:
	global_position = spawn_position
	health = max_health
	reset_for_spawn(snap_to_ground)
	health_changed.emit(health, max_health)


func reset_for_spawn(snap_to_ground := false) -> void:
	$InteractionArea.clear_feedback()
	_clear_rewind_anchor()
	if is_petrified():
		_leave_stone(StoneExit.FADE)
	_collision_shape.disabled = false
	velocity = Vector2.ZERO
	_footstep_distance_left = FOOTSTEP_START_DISTANCE
	set_gravity_inverted(false)
	could_air_jump = false
	could_air_dash = true
	coyote_time_left = 0.0
	dash_time_left = 0.0
	dash_cooldown_left = 0.0
	gravity_flip_cooldown_left = 0.0
	jumped_this_frame = false
	_invulnerability_left = 0.0
	_stone_exit_invulnerability_left = 0.0
	_knockback_time_left = 0.0
	_knockback_velocity = 0.0
	_water = null
	_shatter_sources.clear()
	if snap_to_ground:
		_snap_to_spawn_floor()
	reset_physics_interpolation()

	sprite.show()
	_change_animation_state(AnimationState.IDLE, true)
	_refresh_interaction_state()


func _snap_to_spawn_floor() -> void:
	var previous_floor_layers := platform_floor_layers
	var previous_wall_layers := platform_wall_layers
	var previous_leave_mode := platform_on_leave
	# Refresh contacts at the new position without carrying momentum from the previous platform.
	platform_floor_layers = 0
	platform_wall_layers = 0
	platform_on_leave = PLATFORM_ON_LEAVE_DO_NOTHING
	floor_snap_length = 0.0
	for step in max_slides:
		var before := global_position
		move_and_slide()
		if is_on_floor() or global_position.is_equal_approx(before):
			break
	# Keep the search local so an airborne marker cannot snap to a different room below.
	floor_snap_length = SPAWN_FLOOR_SEARCH_DISTANCE
	apply_floor_snap()
	floor_snap_length = _default_floor_snap_length
	platform_floor_layers = previous_floor_layers
	platform_wall_layers = previous_wall_layers
	platform_on_leave = previous_leave_mode
	_airborne_peak = global_position.dot(up_direction)


func _update_water(moved_up := false) -> bool:
	var previous_water := _water
	_water = null
	var petrified := is_petrified()
	var body_shape := _stone.collision_shape if petrified else _collision_shape
	_water_query.shape = body_shape.shape
	_water_query.transform = body_shape.global_transform
	var checked: Array[WaterVolume] = []
	for hit in get_world_2d().direct_space_state.intersect_shape(_water_query):
		var water := hit.collider as WaterVolume
		if water == null or water.is_queued_for_deletion() or checked.has(water):
			continue
		if not water.has_filled_shape(hit.shape):
			continue
		checked.append(water)
		if _water == null:
			_water = water
			if previous_water == null:
				$WaterEnterSound.play_event()
		if not petrified and not _dialogue_active and water.fully_contains(body_shape):
			request_checkpoint_return(1)
			return true
	if _water != null:
		if dash_time_left > 0.0:
			end_dash()
		coyote_time_left = 0.0
	elif moved_up and is_instance_valid(previous_water) and not previous_water.is_queued_for_deletion():
		$WaterExitSound.play_event()
	return false


func _check_hazards() -> void:
	# The same hit stays harmless until it clears the former shell.
	if not _shatter_sources.is_empty():
		var contacts := _get_stone_breakers()
		for index in range(_shatter_sources.size() - 1, -1, -1):
			if not contacts.has(_shatter_sources[index]):
				_shatter_sources.remove_at(index)
	if health <= 0 or _dialogue_active or _is_invulnerable() or is_petrified():
		return
	for hazard in _hazard_detector.get_overlapping_areas():
		if not hazard.is_queued_for_deletion() and not _shatter_sources.has(hazard.get_instance_id()):
			if hazard is ThornsHazard and hazard.return_to_checkpoint_on_hit:
				request_checkpoint_return(1)
			else:
				take_damage(1, hazard.global_position)
			return


func _is_invulnerable() -> bool:
	return _invulnerability_left > 0.0 or not is_zero_approx(_stone_exit_invulnerability_left)


func _update_invulnerability(delta: float) -> void:
	_stone_exit_invulnerability_left = maxf(_stone_exit_invulnerability_left - delta, 0.0)
	if _invulnerability_left <= 0.0:
		return
	_invulnerability_left = maxf(_invulnerability_left - delta, 0.0)
	var elapsed := INVULNERABILITY_DURATION - _invulnerability_left
	if not is_petrified():
		sprite.visible = _invulnerability_left == 0.0 or int(elapsed / BLINK_INTERVAL) % 2 == 0


func _move_while_hurt(delta: float) -> void:
	var knockback_step := minf(_knockback_time_left, delta)
	_knockback_time_left -= knockback_step
	# Limit the last physics step to the remaining knockback distance.
	if not _just_launched:
		velocity.x = _knockback_velocity * (knockback_step / delta)
	apply_gravity(delta)
	_move_with_trampoline(delta)
