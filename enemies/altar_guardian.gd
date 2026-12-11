class_name AltarGuardian
extends CharacterBody2D

signal defeated
signal health_changed(health: int, maximum: int)

enum State { READY, WINDUP, ATTACKING, BLOCKING, HURT, DEFEATED }

const WORLD_LAYER := 1
const IDLE := &"idle"
const WALK := &"walk"
const ATTACK := &"attack"
const BLOCK := &"block"
const HURT := &"hurt"

@export_range(0.1, 0.99) var chase_speed_ratio := 0.85
@export var sight_range := 1400.0
@export var attack_range := 565.0
@export var attack_height := 180.0
@export_range(0.0, 3.0, 0.05, "or_greater", "suffix:s") var attack_windup := 0.45
@export var attack_cooldown := 0.65
@export var rewind_opening_duration := 0.85
@export var starts_facing_right := false

var battle_active := true

@onready var hurtbox: Enemy = $Facing/Hurtbox
@onready var _facing_root: Node2D = $Facing
@onready var _sprite: AnimatedSprite2D = $Facing/Visuals/Sprite
@onready var _sight_origin: Marker2D = $SightOrigin
@onready var _shield: CollisionShape2D = $Shield
@onready var _shield_offset := _shield.position.x
@onready var _shield_angle := _shield.rotation
@onready var _attack_polygon: CollisionPolygon2D = $Facing/Attack/CollisionPolygon2D
@onready var _animation_player: AnimationPlayer = $AnimationPlayer

var _state := State.READY
var _facing := -1.0
var _target: Player
var _attack_windup_elapsed := 0.0
var _attack_cooldown_left := 0.0
var _rewind_opening_left := 0.0


func _ready() -> void:
	_set_facing(1.0 if starts_facing_right else -1.0)
	_animation_player.animation_finished.connect(_on_animation_finished)
	_sprite.animation_finished.connect(_on_sprite_animation_finished)


func _physics_process(delta: float) -> void:
	velocity.x = 0.0
	if battle_active:
		_update_battle(delta)
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()
	if _state == State.READY:
		var walking := is_on_floor() and absf(get_real_velocity().x) > 1.0
		_sprite.play(WALK if walking else IDLE)


func _update_battle(delta: float) -> void:
	_attack_cooldown_left = maxf(_attack_cooldown_left - delta, 0.0)
	_rewind_opening_left = maxf(_rewind_opening_left - delta, 0.0)
	if _rewind_opening_left > 0.0 and not _target_is_behind():
		_rewind_opening_left = 0.0

	if _state == State.READY and _rewind_opening_left == 0.0:
		_update_chase()
	elif _state == State.WINDUP:
		_update_attack_windup(delta)
	elif _state == State.ATTACKING and not _can_see(_target):
		_cancel_attack()


func begin_event_control() -> bool:
	if _state == State.DEFEATED:
		return false
	_cancel_attack()
	_state = State.READY
	_sprite.play(IDLE)
	return true


func step_event_movement(destination: Vector2, speed: float, _allow_jump: bool, delta: float) -> bool:
	if _state == State.DEFEATED:
		return false
	var travel_speed := float(preload("res://resources/default_movement_data.tres").speed) * chase_speed_ratio if speed <= 0.0 else speed
	velocity.x = clampf((destination.x - global_position.x) / delta, -travel_speed, travel_speed)
	_face_toward(velocity.x)
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()
	if _state != State.BLOCKING:
		_sprite.play(WALK if absf(velocity.x) > 1.0 else IDLE)
	return true


func _update_chase() -> void:
	if not _find_visible_target():
		return
	var offset := _target.global_position - global_position
	_face_toward(offset.x)
	if _is_in_attack_range(offset):
		if _attack_cooldown_left == 0.0:
			if attack_windup > 0.0:
				_sprite.stop()
				_sprite.animation = ATTACK
				_attack_windup_elapsed = 0.0
				_state = State.WINDUP
			else:
				_start_attack()
		return
	if not is_zero_approx(offset.x):
		velocity.x = _facing * _target.movement_data.speed * chase_speed_ratio


func _update_attack_windup(delta: float) -> void:
	if not _can_continue_attack():
		_cancel_attack_windup()
		return

	_attack_windup_elapsed += delta
	if _attack_windup_elapsed >= attack_windup:
		_start_attack()
		return
	if _attack_windup_elapsed >= attack_windup * 0.5:
		_sprite.frame = 1


func _can_continue_attack() -> bool:
	if not _can_see(_target):
		return false
	var offset := _target.global_position - global_position
	return offset.x * _facing >= 0.0 and _is_in_attack_range(offset)


func _is_in_attack_range(offset: Vector2) -> bool:
	return absf(offset.x) <= attack_range and absf(offset.y) <= attack_height


func _cancel_attack_windup() -> void:
	_state = State.READY
	_sprite.play(IDLE)


func _start_attack() -> void:
	_state = State.ATTACKING
	_sprite.stop()
	_sprite.animation = ATTACK
	_animation_player.play(ATTACK)


func _cancel_attack() -> void:
	# A sword hit can cancel the attack during a physics overlap callback.
	_animation_player.stop(true)
	_end_attack()


func _find_visible_target() -> bool:
	if is_instance_valid(_target) and _can_see(_target):
		return true
	for member in get_tree().get_nodes_in_group(&"player"):
		var player := member as Player
		if _can_see(player):
			_set_target(player)
			return true
	return false


func _can_see(player: Player) -> bool:
	if not is_instance_valid(player) or not player.is_inside_tree() or player.health <= 0:
		return false
	var origin := _sight_origin.global_position
	var destination := player.sprite.global_position
	if origin.distance_squared_to(destination) > sight_range * sight_range:
		return false
	var sight_ray := PhysicsRayQueryParameters2D.create(origin, destination, WORLD_LAYER)
	return get_world_2d().direct_space_state.intersect_ray(sight_ray).is_empty()


func _set_target(player: Player) -> void:
	if is_instance_valid(_target):
		_target.rewound.disconnect(_on_player_rewound)
	_target = player
	_target.rewound.connect(_on_player_rewound)


func _on_player_rewound(from_position: Vector2) -> void:
	if _state == State.HURT or _state == State.DEFEATED:
		return
	if _state == State.WINDUP:
		_cancel_attack_windup()
	elif _state == State.ATTACKING and not _can_continue_attack():
		_cancel_attack()
	var front_distance := (from_position.x - global_position.x) * _facing
	if front_distance > 0.0 and front_distance <= sight_range and _target_is_behind():
		_rewind_opening_left = rewind_opening_duration


func _target_is_behind() -> bool:
	if not is_instance_valid(_target) or not _target.is_inside_tree() or _target.health <= 0 or _target.is_petrified():
		return false
	return (_target.global_position.x - global_position.x) * _facing < 0.0


func block_front_hit(attacker: Node) -> void:
	var player := attacker as Player
	if player == null or _state == State.HURT or _state == State.DEFEATED:
		return
	if (player.global_position.x - global_position.x) * _facing < 0.0:
		return
	if _state == State.ATTACKING:
		_cancel_attack()
	_state = State.BLOCKING
	_sprite.stop()
	_sprite.play(BLOCK)


func can_take_back_hit(attacker: Node) -> bool:
	return (
		(_state == State.READY or _state == State.ATTACKING or _state == State.BLOCKING)
		and attacker == _target
		and _rewind_opening_left > 0.0
		and _target_is_behind()
	)


func play_hurt(fatal: bool) -> void:
	_rewind_opening_left = 0.0
	if _state == State.ATTACKING:
		_cancel_attack()
	_state = State.DEFEATED if fatal else State.HURT
	if fatal:
		SFXController.play_event_at(&"guardian_death", self)
	_sprite.stop()
	_sprite.animation = IDLE
	_animation_player.play(HURT)
	health_changed.emit(hurtbox.health, hurtbox.max_health)


func _end_attack() -> void:
	_attack_polygon.set_deferred(&"disabled", true)
	_attack_cooldown_left = attack_cooldown
	_state = State.READY
	_sprite.play(IDLE)


func _on_sprite_animation_finished() -> void:
	if _state == State.BLOCKING:
		_state = State.READY
		_sprite.play(IDLE)


func _on_animation_finished(animation: StringName) -> void:
	match animation:
		ATTACK:
			_end_attack()
		HURT:
			if _state == State.DEFEATED:
				defeated.emit()
				queue_free()
				return
			_set_facing(-_facing)
			_attack_cooldown_left = attack_cooldown
			_state = State.READY


func _face_toward(horizontal_offset: float) -> void:
	if not is_zero_approx(horizontal_offset) and signf(horizontal_offset) != _facing:
		_set_facing(signf(horizontal_offset))


func _set_facing(direction: float) -> void:
	_facing = direction
	var mirror := -_facing
	_facing_root.transform = Transform2D(0.0, Vector2(mirror, 1.0), 0.0, Vector2.ZERO)
	_shield.position.x = _shield_offset * mirror
	_shield.rotation = _shield_angle * mirror
