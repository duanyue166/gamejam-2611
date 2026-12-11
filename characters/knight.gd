class_name Knight
extends CharacterBody2D

signal health_changed(current: int, maximum: int)
signal defeated

enum State { IDLE, APPROACH, DESCEND, RETREAT, WANDER, WINDUP, STRIKE, RECOVERY, THINK, DODGE, STUNNED, TRANSITION, DEAD }

const MAX_HEALTH := 6
const HURT_COLOR := Color(1.0, 0.10, 0.08)
const DODGE_COLOR := Color(0.55, 0.84, 1.0)

@export var debug_control_enabled := false
@export var starts_facing_right := true
@export_range(1, 2000, 1, "or_greater") var move_speed := 360.0
@export_range(-2000, -1, 1) var jump_velocity := -850.0
@export_range(0.1, 10, 0.1, "or_greater") var gravity_scale := 2.0
@export var profile: KnightPhaseProfile = preload("res://characters/knight/phase_1.tres")

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _hit_material := sprite.material as ShaderMaterial
@onready var _sprite_offset := sprite.position
@onready var _blade: Area2D = $AttackArea
@onready var _blade_offset := _blade.position
@onready var _polygon: CollisionPolygon2D = $AttackArea/CollisionPolygon2D
@onready var _animation: AnimationPlayer = $AnimationPlayer
@onready var _launcher: HomingProjectileLauncher = $Launcher
@onready var brain: KnightBrain = $Brain

var state := State.IDLE
var health: int
var facing := 1.0
var direction := 0.0
var time_left := 0.0
var attack_cooldown := 0.0
var dodge_cooldown := 0.0
var retreat_cooldown := 0.0
var ranged_cooldown := 0.0
var hit_target := false
var ranged := false
var _shot_fired := false
var _checked_cancel := false
var _retreat_after_stun := false
var _hurt_invulnerability_left := 0.0
var _lunge_left := 0.0
var _jump_target_x := INF
var _active_swing := 0
var _descent_landing := Vector2.ZERO
var _descent_start_y := 0.0
var _dodge_needs_lane := false
var _dodge_distance_left := 0.0
var _flash_tween: Tween
var _home: Vector2
## Set by the encounter. Standalone instances use the perception range alone.
var arena_bounds := Rect2()


func _ready() -> void:
	_home = global_position
	health = MAX_HEALTH
	set_facing(1.0 if starts_facing_right else -1.0)
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_on_frame_changed)
	_blade.body_entered.connect(_on_blade_body)
	_blade.area_entered.connect(_on_blade_area)
	_launcher.sight_range = profile.ranged_max
	sprite.play(&"idle")


func _physics_process(delta: float) -> void:
	if state in [State.DEAD, State.TRANSITION]:
		return
	if state != State.DODGE:
		time_left -= delta
	_hurt_invulnerability_left = maxf(0.0, _hurt_invulnerability_left - delta)
	attack_cooldown = maxf(0, attack_cooldown - delta)
	retreat_cooldown = maxf(0, retreat_cooldown - delta)
	dodge_cooldown = maxf(0, dodge_cooldown - delta)
	ranged_cooldown = maxf(0, ranged_cooldown - delta)
	var grounded := is_on_floor()
	velocity.x = 0.0
	if not grounded:
		velocity += get_gravity() * gravity_scale * delta
	brain.observe(delta)
	if not brain.ai_enabled:
		if state == State.STUNNED and _stun_finished():
			wait_and_watch(0.0)
	elif grounded and not debug_control_enabled and brain.should_evade_projectile():
		_close_blade()
		hit_target = false
		_jump_target_x = INF
		velocity.y = jump_velocity
		wait_and_watch(profile.action_interval)
	elif state == State.DODGE:
		_step_dodge(delta)
	elif debug_control_enabled:
		_manual_step()
	else:
		_ai_step(delta)
	move_and_slide()
	if is_on_floor():
		_jump_target_x = INF
	if state in [State.IDLE, State.APPROACH, State.DESCEND, State.RETREAT, State.WANDER, State.THINK]:
		_update_pose(grounded)
	if global_position.y > _home.y + 1250.0:
		global_position = _home
		velocity = Vector2.ZERO
		reset_physics_interpolation()
		wait_and_watch(profile.action_interval)


func stop_ai_action() -> void:
	if state in [State.DEAD, State.TRANSITION, State.STUNNED]:
		return
	_close_blade()
	hit_target = false
	_jump_target_x = INF
	velocity.x = 0.0
	wait_and_watch(0.0)


func begin_event_control() -> bool:
	if state in [State.DEAD, State.TRANSITION]:
		return false
	_close_blade()
	_jump_target_x = INF
	wait_and_watch(0.0)
	return true


func settle_after_defeat(delta: float) -> void:
	if is_on_floor():
		return
	velocity.y = maxf(0.0, velocity.y) + get_gravity().y * gravity_scale * delta
	move_and_slide()


func step_event_movement(destination: Vector2, speed: float, allow_jump: bool, delta: float) -> bool:
	if state in [State.DEAD, State.TRANSITION]:
		return false
	var travel_speed := move_speed if speed <= 0.0 else speed
	var grounded := is_on_floor()
	if allow_jump and EventActorMotion.wants_jump(self, destination, jump_velocity,
			absf(get_gravity().y * gravity_scale), travel_speed):
		velocity.y = jump_velocity
	if not grounded or velocity.y < 0.0:
		velocity += get_gravity() * gravity_scale * delta
	velocity.x = clampf((destination.x - global_position.x) / delta, -travel_speed, travel_speed)
	set_facing(velocity.x)
	move_and_slide()
	_update_pose(grounded)
	return true


func _manual_step() -> void:
	if state == State.STUNNED:
		if _stun_finished():
			wait_and_watch(0.0)
		return
	if is_attacking():
		return
	var axis := Input.get_axis(&"knight_debug_left", &"knight_debug_right")
	if axis != 0.0:
		set_facing(signf(axis))
	velocity.x = axis * move_speed
	if is_on_floor() and Input.is_action_just_pressed(&"knight_debug_dodge"):
		begin_dodge(facing if axis != 0.0 else -facing)
	elif is_on_floor() and Input.is_action_just_pressed(&"knight_debug_attack"):
		velocity.x = 0.0
		begin_attack(false)
	elif is_on_floor() and Input.is_action_just_pressed(&"knight_debug_jump"):
		velocity.y = jump_velocity


func _ai_step(delta: float) -> void:
	match state:
		State.DESCEND:
			var dx := _descent_landing.x - global_position.x
			if is_on_floor() and (global_position.y >= _descent_start_y + KnightBrain.STEP_HEIGHT - 2.0 or absf(dx) < 1.0 or time_left <= 0.0):
				wait_and_watch(0.0)
			else:
				velocity.x = clampf(dx / delta, -move_speed, move_speed)
		State.WINDUP:
			if ranged:
				return
			if not _checked_cancel and not brain.is_reacquiring_player() and not brain.can_strike():
				_checked_cancel = true
				if randf() < profile.cancel_windup:
					wait_and_watch(profile.action_interval)
		State.STRIKE:
			if is_on_floor() and _lunge_left > 0.0 and brain.can_step(facing, true):
				var length := minf(profile.lunge_speed * delta, _lunge_left)
				velocity.x = facing * length / delta
				_lunge_left -= length
		State.STUNNED:
			if _stun_finished():
				if _retreat_after_stun and not brain.is_reacquiring_player():
					begin_move(State.RETREAT, -brain.toward_player(), profile.retreat_distance)
				else:
					wait_and_watch(0.0)
		State.THINK:
			if time_left <= 0.0:
				brain.decide()
		State.IDLE, State.APPROACH, State.RETREAT, State.WANDER:
			if not is_on_floor() and is_finite(_jump_target_x):
				velocity.x = clampf((_jump_target_x - global_position.x) / delta, -move_speed, move_speed)
				return
			if not is_on_floor() or brain.react():
				return
			if time_left <= 0.0:
				brain.decide()
			if state in [State.APPROACH, State.RETREAT, State.WANDER]:
				if brain.should_jump(direction):
					_jump_target_x = brain.jump_landing_x
					velocity.y = jump_velocity
				elif not brain.can_step(direction):
					wait_and_watch(profile.action_interval)
					return
				velocity.x = direction * move_speed


func is_attacking() -> bool:
	return state in [State.WINDUP, State.STRIKE, State.RECOVERY]


func _stun_finished() -> bool:
	return time_left <= 0.0 and not (sprite.animation == &"hurt" and sprite.is_playing())


func set_facing(value: float) -> void:
	if value == 0.0:
		return
	facing = signf(value)
	sprite.flip_h = facing < 0.0
	sprite.position.x = _sprite_offset.x * facing
	var mirror := Vector2(facing, 1.0)
	_blade.transform = Transform2D(0.0, mirror, 0.0, _blade_offset * mirror)


func begin_move(action: State, heading: float, distance: float) -> void:
	direction = signf(heading)
	state = action
	time_left = distance / move_speed
	if action in [State.RETREAT, State.WANDER]:
		retreat_cooldown = profile.retreat_cooldown
	else:
		set_facing(direction)


func wait_and_watch(duration: float, thinking := false) -> void:
	state = State.THINK if thinking else State.IDLE
	time_left = duration
	sprite.play(&"idle")


func begin_descent(landing: Vector2) -> void:
	state = State.DESCEND
	_descent_landing = landing
	_descent_start_y = global_position.y
	var dx := landing.x - global_position.x
	direction = signf(dx)
	set_facing(direction)
	# Replan if a travelling platform is still underneath the intended exit.
	time_left = absf(dx) / move_speed + 0.55


func should_dodge_player_attack(attacker_position: Vector2) -> bool:
	return profile.phase != 1 or (attacker_position.x - global_position.x) * facing >= 0.0


func dodge_direct_attack(attacker_position: Vector2) -> void:
	if not brain.ai_enabled or state in [State.DEAD, State.TRANSITION, State.DODGE]:
		return
	var away := signf(global_position.x - attacker_position.x)
	begin_dodge(away if away != 0.0 else -facing, true)


func begin_dodge(heading: float, find_lane := false) -> void:
	_close_blade()
	state = State.DODGE
	direction = heading
	hit_target = false
	_jump_target_x = INF
	velocity.x = 0.0
	_dodge_needs_lane = find_lane
	_dodge_distance_left = brain.dodge_distance(heading)
	time_left = profile.dodge_time
	dodge_cooldown = profile.dodge_cooldown
	sprite.stop()
	sprite.play(&"dodge")
	_flash(DODGE_COLOR)


func _step_dodge(delta: float) -> void:
	if time_left <= 0.0:
		if not debug_control_enabled and brain.can_counter():
			set_facing(brain.toward_player())
			begin_attack(false)
		else:
			wait_and_watch(0.0)
		return
	if _dodge_needs_lane:
		# A dodge triggered by an overlap picks its movement on the next physics tick.
		direction = brain.dodge_heading(direction)
		_dodge_distance_left = brain.dodge_distance(direction)
		_dodge_needs_lane = false
	var move_time := minf(delta, time_left)
	time_left -= move_time
	if _dodge_distance_left > 0.0 and (debug_control_enabled or brain.can_step(direction)):
		var distance := minf(profile.dodge_distance * move_time / profile.dodge_time, _dodge_distance_left)
		velocity.x = direction * distance / delta
		_dodge_distance_left -= distance


func begin_attack(shoot: bool) -> void:
	state = State.WINDUP
	ranged = shoot
	hit_target = false
	_shot_fired = false
	_checked_cancel = false
	_active_swing += 1
	_lunge_left = 0.0
	if shoot:
		ranged_cooldown = profile.ranged_cooldown
	elif not debug_control_enabled and is_instance_valid(brain.player):
		_lunge_left = clampf(absf(brain.offset().x) - 55.0, 0.0, profile.lunge_distance)
	sprite.play(&"attack_start", profile.windup_speed)


func _on_animation_finished() -> void:
	match sprite.animation:
		&"attack_start":
			if state == State.WINDUP:
				state = State.STRIKE
				if not ranged:
					_animation.play(&"attack")
					_animation.advance(0.0)
				sprite.play(&"attack")
		&"attack":
			if state == State.STRIKE:
				_close_blade()
				state = State.RECOVERY
				sprite.play(&"attack_end", 1.0 if debug_control_enabled else profile.recovery_speed)
		&"attack_end":
			if state == State.RECOVERY:
				attack_cooldown = profile.attack_interval
				var delay := profile.attack_interval if hit_target or ranged else profile.miss_recovery
				wait_and_watch(delay, not debug_control_enabled)
		&"fall":
			sprite.play(&"fall_loop")
		&"landing_buffer":
			sprite.play(&"idle")


func _on_frame_changed() -> void:
	if state != State.STRIKE or sprite.animation != &"attack":
		return
	var count := sprite.sprite_frames.get_frame_count(&"attack")
	if ranged:
		if sprite.frame == count - 1 and not _shot_fired:
			_shot_fired = true
			_launcher.blast()
	else:
		_animation.seek(_animation.current_animation_length * float(sprite.frame) / count, true)


func _close_blade() -> void:
	_animation.stop(true)
	_polygon.set_deferred(&"disabled", true)
	_polygon.hide()


func _on_blade_body(body: Node2D) -> void:
	var victim := Player.from_body(body)
	if victim != null and not hit_target and state == State.STRIKE and not ranged:
		_resolve_sword.call_deferred(victim, _active_swing)


func _resolve_sword(victim: Player, swing: int) -> void:
	if not is_instance_valid(victim) or state != State.STRIKE or swing != _active_swing or hit_target:
		return
	hit_target = true
	if not victim.shatter_petrification():
		victim.take_damage(1, global_position)


func _on_blade_area(area: Area2D) -> void:
	if area.is_in_group(&"cuttable_rope") and state == State.STRIKE and not ranged:
		(area as Enemy).take_damage(1, self)


func take_environment_damage(amount: int, source: Node) -> void:
	receive_hit(amount, source, true)


func receive_hit(amount: int, attacker: Node, environment_hit := false) -> void:
	if amount <= 0 or _hurt_invulnerability_left > 0.0 or state in [State.TRANSITION, State.DEAD]:
		return
	var stone_wave := is_instance_valid(attacker) and attacker.is_in_group(&"stone_impact")
	var player_attack := attacker is Player or attacker is PlayerStone or stone_wave
	if profile.phase == 3:
		if player_attack:
			dodge_direct_attack(attacker.global_position)
			return
		if not is_instance_valid(attacker) or not attacker.is_in_group(&"knight_finisher"):
			return
	elif player_attack:
		if attacker is Player:
			if brain.try_dodge_sword(attacker):
				return
		elif should_dodge_player_attack(attacker.global_position):
			dodge_direct_attack(attacker.global_position)
			return
	elif profile.phase == 1 or not environment_hit:
		return
	_hurt_invulnerability_left = profile.hurt_invulnerability
	health = maxi(0, health - amount)
	health_changed.emit(health, MAX_HEALTH)
	_flash(HURT_COLOR)
	sprite.stop()
	sprite.play(&"hurt")
	_close_blade()
	hit_target = false
	_jump_target_x = INF
	velocity.x = 0.0
	if health == 0:
		state = State.DEAD if profile.phase == 3 else State.TRANSITION
		_launcher.disable()
		sprite.play(&"squat")
		defeated.emit()
		return
	# A landing wave can deal damage during a stun without resetting its timer.
	if state == State.STUNNED and stone_wave:
		return
	state = State.STUNNED
	_retreat_after_stun = stone_wave
	time_left = profile.player_stun if player_attack else profile.trap_stun


func _flash(color: Color) -> void:
	if _flash_tween:
		_flash_tween.kill()
	_hit_material.set_shader_parameter(&"flash_color", color)
	_hit_material.set_shader_parameter(&"flash_amount", 0.9)
	_flash_tween = sprite.create_tween()
	_flash_tween.tween_property(_hit_material, ^"shader_parameter/flash_amount", 0.0, 0.16).set_delay(0.05)


func _update_pose(was_on_floor: bool) -> void:
	var pose := &"idle"
	if not is_on_floor():
		pose = &"jump" if velocity.y < 0 else &"fall"
		if pose == &"fall" and sprite.animation == &"fall_loop":
			return
	elif not was_on_floor:
		pose = &"landing_buffer"
	elif sprite.animation == &"landing_buffer" and sprite.is_playing():
		return
	elif not is_zero_approx(velocity.x):
		pose = &"run"
	if sprite.animation != pose:
		sprite.play(pose)
