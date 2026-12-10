class_name Knight
extends CharacterBody2D

signal health_changed(current: int, maximum: int)
signal defeated

enum State { IDLE, APPROACH, DESCEND, RETREAT, WANDER, GUARD, WINDUP, STRIKE, RECOVERY, THINK, DODGE, STUNNED, TRANSITION, DEAD }

const MAX_HEALTH := 6
const HURT_COLOR := Color(1.0, 0.10, 0.08)
const GUARD_COLOR := Color(1.0, 0.82, 0.35)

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
var guard_cooldown := 0.0
var hit_target := false
var ranged := false
var _shot_fired := false
var _checked_cancel := false
var _retreat_after_stun := false
var _lunge_left := 0.0
var _jump_target_x := INF
var _active_swing := 0
var _descent_landing := Vector2.ZERO
var _descent_start_y := 0.0
var _parried := false
var _riposte := false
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
	time_left -= delta
	attack_cooldown = maxf(0, attack_cooldown - delta)
	retreat_cooldown = maxf(0, retreat_cooldown - delta)
	dodge_cooldown = maxf(0, dodge_cooldown - delta)
	ranged_cooldown = maxf(0, ranged_cooldown - delta)
	guard_cooldown = maxf(0, guard_cooldown - delta)
	var grounded := is_on_floor()
	velocity.x = 0.0
	if not grounded:
		velocity += get_gravity() * gravity_scale * delta
	brain.observe(delta)
	if debug_control_enabled:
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


func begin_event_control() -> bool:
	if state in [State.DEAD, State.TRANSITION]:
		return false
	_close_blade()
	_jump_target_x = INF
	wait_and_watch(0.0)
	return true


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
	if state == State.GUARD:
		_step_guard()
		return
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
	if is_on_floor() and guard_cooldown <= 0.0 and Input.is_action_just_pressed(&"knight_debug_guard"):
		begin_guard()
	elif is_on_floor() and Input.is_action_just_pressed(&"knight_debug_attack"):
		velocity.x = 0.0
		begin_attack(false)
	elif is_on_floor() and Input.is_action_just_pressed(&"knight_debug_jump"):
		velocity.y = jump_velocity


func _ai_step(delta: float) -> void:
	if profile.guard_after_hit and hit_target and not ranged:
		var sword_lowered := state == State.RECOVERY and sprite.frame == sprite.sprite_frames.get_frame_count(&"attack_end") - 1
		if (sword_lowered or state == State.THINK) and brain.react_to_sword(false):
			return
	match state:
		State.DESCEND:
			var dx := _descent_landing.x - global_position.x
			if is_on_floor() and (global_position.y >= _descent_start_y + KnightBrain.STEP_HEIGHT - 2.0 or absf(dx) < 1.0 or time_left <= 0.0):
				wait_and_watch(0.0)
			else:
				velocity.x = clampf(dx / delta, -move_speed, move_speed)
		State.GUARD:
			_step_guard()
		State.WINDUP:
			if ranged or _riposte:
				return
			if brain.react_to_sword(false):
				return
			if not _checked_cancel and not brain.can_strike():
				_checked_cancel = true
				if randf() < profile.cancel_windup:
					wait_and_watch(profile.action_interval)
		State.STRIKE:
			if is_on_floor() and _lunge_left > 0.0 and brain.can_step(facing, true):
				var length := minf(profile.lunge_speed * delta, _lunge_left)
				velocity.x = facing * length / delta
				_lunge_left -= length
		State.DODGE:
			if time_left <= 0.0 or not brain.can_step(direction):
				if brain.can_counter():
					set_facing(brain.toward_player())
					begin_attack(false)
				else:
					wait_and_watch(0.0)
			else:
				velocity.x = direction * profile.dodge_speed
		State.STUNNED:
			if _stun_finished():
				if _retreat_after_stun:
					begin_move(State.RETREAT, -brain.toward_player(), profile.retreat_distance)
				else:
					wait_and_watch(profile.action_interval)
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
	_blade.transform = Transform2D(0.0, Vector2(facing, 1), 0.0, Vector2.ZERO)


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


func begin_guard() -> void:
	state = State.GUARD
	_parried = false
	hit_target = false
	_lunge_left = 0.0
	velocity.x = 0.0
	time_left = profile.guard_duration
	guard_cooldown = profile.guard_cooldown
	sprite.play(&"defense")


func _step_guard() -> void:
	if time_left > 0.0:
		return
	if _parried and not debug_control_enabled and brain.can_strike() and randf() < profile.parry_counter_chance:
		begin_attack(false, true)
	else:
		wait_and_watch(profile.guard_recovery, not debug_control_enabled)


func begin_dodge(heading: float) -> void:
	state = State.DODGE
	direction = heading
	time_left = brain.dodge_distance(heading) / profile.dodge_speed
	dodge_cooldown = profile.dodge_cooldown
	sprite.play(&"dodge")


func begin_attack(shoot: bool, riposte := false) -> void:
	state = State.WINDUP
	ranged = shoot
	hit_target = false
	_shot_fired = false
	_checked_cancel = false
	_riposte = riposte
	_active_swing += 1
	_lunge_left = 0.0
	if shoot:
		ranged_cooldown = profile.ranged_cooldown
	elif not debug_control_enabled and is_instance_valid(brain.player):
		_lunge_left = clampf(absf(brain.offset().x) - 55.0, 0.0, profile.lunge_distance)
	sprite.play(&"attack_start", profile.riposte_windup_speed if riposte else profile.windup_speed)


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
	receive_hit(amount, source)


func receive_hit(amount: int, attacker: Node) -> void:
	if amount <= 0 or state in [State.TRANSITION, State.DEAD]:
		return
	var direct := attacker is Player or attacker is PlayerStone or (is_instance_valid(attacker) and attacker.is_in_group(&"stone_impact"))
	if direct and state == State.DODGE:
		return
	if attacker is Player and state == State.GUARD and not _parried:
		if (attacker.global_position.x - global_position.x) * facing > 0.0:
			_parried = true
			time_left = profile.parry_hold
			_flash(GUARD_COLOR)
			# Area2D can deliver this hit while physics is flushing overlaps.
			attacker.recoil_from_parry.call_deferred(profile.sword_recoil)
			return
	var minimum := 1 if direct and profile.phase == 3 else 0
	var remaining := maxi(minimum, health - amount)
	if remaining < health:
		health = remaining
		health_changed.emit(health, MAX_HEALTH)
		_flash(HURT_COLOR)
		sprite.stop()
		sprite.play(&"hurt")
	else:
		# The last point of armour requires a trap. A sword can still interrupt a cast.
		_flash(GUARD_COLOR)
		if state != State.WINDUP or not ranged:
			return
		sprite.play(&"idle")
	_close_blade()
	hit_target = false
	_jump_target_x = INF
	velocity.x = 0.0
	if health == 0:
		state = State.DEAD if profile.phase == 3 else State.TRANSITION
		defeated.emit()
		return
	# Separate sword swings still deal damage during a stun. They do not reset
	# its timer or turn an environmental punish window into a forced retreat.
	if state == State.STUNNED and direct:
		return
	state = State.STUNNED
	_retreat_after_stun = direct
	time_left = profile.player_stun if direct else profile.trap_stun


func _flash(color: Color) -> void:
	if _flash_tween:
		_flash_tween.kill()
	_hit_material.set_shader_parameter(&"flash_color", color)
	_hit_material.set_shader_parameter(&"flash_amount", 0.9)
	_flash_tween = create_tween()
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
