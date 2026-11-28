class_name AltarGuardian
extends CharacterBody2D

enum State { READY, WINDUP, ATTACKING, HURT, DEFEATED }

const WORLD_LAYER := 1
const ATTACK := &"attack"
const HURT := &"hurt"

@export_range(0.1, 0.99) var chase_speed_ratio := 0.85
@export var sight_range := 680.0
@export var attack_range := 94.0
@export var attack_height := 72.0
@export_range(0.0, 3.0, 0.05, "or_greater", "suffix:s") var attack_windup := 0.45
@export var attack_cooldown := 0.65
@export var rewind_opening_duration := 0.85
@export var starts_facing_right := false

@onready var _facing_root: Node2D = $Facing
@onready var _visuals: Node2D = $Facing/Visuals
@onready var _rest_visual_rotation := _visuals.rotation
@onready var _shield: CollisionShape2D = $Shield
@onready var _body: CollisionShape2D = $Body
@onready var _attack_polygon: CollisionPolygon2D = $Facing/Attack/CollisionPolygon2D
@onready var _animation_player: AnimationPlayer = $AnimationPlayer
@onready var _pivot: Vector2 = _facing_root.position
@onready var _shield_offset: float = _shield.position.x - _pivot.x
@onready var _body_offset: float = _body.position.x - _pivot.x

var _state := State.READY
var _facing := -1.0
var _target: DebugPlayer
var _attack_windup_elapsed := 0.0
var _attack_cooldown_left := 0.0
var _rewind_opening_left := 0.0


func _ready() -> void:
	_set_facing(1.0 if starts_facing_right else -1.0)
	_animation_player.animation_finished.connect(_on_animation_finished)


func _physics_process(delta: float) -> void:
	_attack_cooldown_left = maxf(_attack_cooldown_left - delta, 0.0)
	_rewind_opening_left = maxf(_rewind_opening_left - delta, 0.0)
	if _rewind_opening_left > 0.0 and not _target_is_behind():
		_rewind_opening_left = 0.0

	velocity.x = 0.0
	if _state == State.READY and _rewind_opening_left == 0.0:
		_update_chase()
	elif _state == State.WINDUP:
		_update_attack_windup(delta)
	elif _state == State.ATTACKING and not _can_continue_attack():
		_cancel_attack()
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()


func _update_chase() -> void:
	if not _find_visible_target():
		return
	var offset := _target.sprite.global_position - to_global(_pivot)
	_face_toward(offset.x)
	if _is_in_attack_range(offset):
		if _attack_cooldown_left == 0.0:
			if attack_windup > 0.0:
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
	var progress := _attack_windup_elapsed / attack_windup
	_visuals.rotation = _rest_visual_rotation + deg_to_rad(8.0) * ease(progress, 0.55)


func _can_continue_attack() -> bool:
	if not is_instance_valid(_target) or not _can_see(_target):
		return false
	var offset := _target.sprite.global_position - to_global(_pivot)
	return offset.x * _facing >= 0.0 and _is_in_attack_range(offset)


func _is_in_attack_range(offset: Vector2) -> bool:
	return absf(offset.x) <= attack_range and absf(offset.y) <= attack_height


func _cancel_attack_windup() -> void:
	_reset_attack_windup()
	_state = State.READY


func _reset_attack_windup() -> void:
	_attack_windup_elapsed = 0.0
	_visuals.rotation = _rest_visual_rotation


func _start_attack() -> void:
	_reset_attack_windup()
	_state = State.ATTACKING
	_animation_player.play(ATTACK)


func _cancel_attack() -> void:
	_animation_player.stop()
	_end_attack()


func _find_visible_target() -> bool:
	if is_instance_valid(_target) and _can_see(_target):
		return true
	for member in get_tree().get_nodes_in_group(&"player"):
		var player := member as DebugPlayer
		if _can_see(player):
			_set_target(player)
			return true
	return false


func _can_see(player: DebugPlayer) -> bool:
	if player == null or not player.is_inside_tree() or player.health <= 0 or player.is_petrified():
		return false
	var origin := to_global(_pivot)
	var destination := player.sprite.global_position
	if origin.distance_squared_to(destination) > sight_range * sight_range:
		return false
	var sight_ray := PhysicsRayQueryParameters2D.create(origin, destination, WORLD_LAYER)
	return get_world_2d().direct_space_state.intersect_ray(sight_ray).is_empty()


func _set_target(player: DebugPlayer) -> void:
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
	var front_distance := (from_position.x - to_global(_pivot).x) * _facing
	if front_distance > 0.0 and front_distance <= sight_range and _target_is_behind():
		_rewind_opening_left = rewind_opening_duration


func _target_is_behind() -> bool:
	if not is_instance_valid(_target) or not _target.is_inside_tree() or _target.health <= 0 or _target.is_petrified():
		return false
	return (_target.global_position.x - to_global(_pivot).x) * _facing < 0.0


func can_take_back_hit(attacker: Node) -> bool:
	return (
		(_state == State.READY or _state == State.ATTACKING)
		and attacker == _target
		and _rewind_opening_left > 0.0
		and _target_is_behind()
	)


func play_hurt(defeated: bool) -> void:
	_rewind_opening_left = 0.0
	if _state == State.ATTACKING:
		_end_attack()
	_state = State.DEFEATED if defeated else State.HURT
	_animation_player.play(HURT)


func _end_attack() -> void:
	_attack_polygon.set_deferred(&"disabled", true)
	_attack_polygon.set_deferred(&"polygon", PackedVector2Array())
	_attack_cooldown_left = attack_cooldown
	_state = State.READY


func _on_animation_finished(animation: StringName) -> void:
	match animation:
		ATTACK:
			_end_attack()
		HURT:
			if _state == State.DEFEATED:
				queue_free()
				return
			_set_facing(-_facing)
			_state = State.READY


func _face_toward(horizontal_offset: float) -> void:
	if not is_zero_approx(horizontal_offset) and signf(horizontal_offset) != _facing:
		_set_facing(signf(horizontal_offset))


func _set_facing(direction: float) -> void:
	_facing = direction
	var mirror := -_facing
	_facing_root.transform = Transform2D(0.0, Vector2(mirror, 1.0), 0.0, _pivot)
	_shield.position.x = _pivot.x + _shield_offset * mirror
	_body.position.x = _pivot.x + _body_offset * mirror
