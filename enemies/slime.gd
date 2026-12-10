@tool
extends CharacterBody2D

enum Variant { GREEN, BLUE, PINK, ORANGE }

const SKIN_TEXTURES: Array[Texture2D] = [
	preload("res://assets/怪物/史莱姆/绿/1.png"),
	preload("res://assets/怪物/史莱姆/蓝色/1.png"),
	preload("res://assets/怪物/史莱姆/粉/1.png"),
	preload("res://assets/怪物/史莱姆/橘/1.png"),
]
const WINDUP_DURATION := 0.16
const HIGH_HOP_RECOVERY := 0.22
const HOPS_PER_CYCLE := 3

@export var variant: Variant = Variant.GREEN:
	set(value):
		variant = value
		_apply_skin()

@export_range(1, 99, 1, "or_greater") var max_health := 1

@export_group("Hopping")
@export_range(1.0, 2000.0, 1.0, "or_greater", "suffix:px") var detection_radius := 660.0
@export_range(1.0, 1000.0, 1.0, "or_greater", "suffix:px/s") var hop_speed := 240.0
@export_range(1.0, 1500.0, 1.0, "or_greater", "suffix:px/s") var short_hop_velocity := 415.0
@export_range(1.0, 1500.0, 1.0, "or_greater", "suffix:px/s") var high_hop_velocity := 650.0
@export_range(0.2, 3.0, 0.05, "or_greater", "suffix:s") var hop_interval := 0.5
@export_range(1.0, 3000.0, 1.0, "or_greater", "suffix:px/s²") var gravity := 1500.0

@onready var _visual: Node2D = $Visual
@onready var _sprite: Sprite2D = $Visual/Sprite2D
@onready var _hurtbox: Enemy = $Hurtbox

var _hop_index := 0
var _hop_wait := 0.0
var _landing_elapsed := 0.0
var _landing_strength := 0.0
var _stretch := 0.0
var _lean := 0.0


func _ready() -> void:
	_apply_skin()
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	_hurtbox.max_health = max_health
	_hurtbox.health = max_health
	_hop_wait = hop_interval


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	var was_on_floor := is_on_floor()
	velocity.y += gravity * delta
	if was_on_floor:
		_update_hop(delta)

	var fall_speed := velocity.y
	move_and_slide()
	_landing_elapsed += delta
	if is_on_floor() and not was_on_floor:
		velocity.x = 0.0
		_landing_elapsed = 0.0
		_landing_strength = 0.38 * clampf(fall_speed / high_hop_velocity, 0.0, 1.0)

	_update_visual(delta)


func begin_event_control() -> bool:
	velocity.x = 0.0
	return not is_queued_for_deletion()


func step_event_movement(destination: Vector2, speed: float, _allow_jump: bool, delta: float) -> bool:
	if is_queued_for_deletion():
		return false
	var grounded := is_on_floor()
	velocity.y += gravity * delta
	if grounded and absf(destination.x - global_position.x) > 2.0:
		_update_hop(delta, destination, speed)
	elif grounded:
		velocity.x = 0.0
	var fall_speed := velocity.y
	move_and_slide()
	_landing_elapsed += delta
	if is_on_floor() and not grounded:
		velocity.x = 0.0
		_landing_elapsed = 0.0
		_landing_strength = 0.38 * clampf(fall_speed / high_hop_velocity, 0.0, 1.0)
	_update_visual(delta)
	return true


func _update_hop(delta: float, destination := Vector2.INF, speed := 0.0) -> void:
	velocity.x = 0.0
	if not destination.is_finite():
		var target := _nearest_player()
		if target == null:
			_hop_wait = hop_interval
			_hop_index = 0
			return
		destination = target.global_position

	_hop_wait -= delta
	if _hop_wait > 0.0:
		return

	_hop_index = (_hop_index + 1) % HOPS_PER_CYCLE
	var high_hop := _hop_index == 0
	var launch_speed := high_hop_velocity if high_hop else short_hop_velocity
	_hop_wait = hop_interval + (HIGH_HOP_RECOVERY if high_hop else 0.0)
	var horizontal_offset := destination.x - global_position.x
	# Aim for the player's takeoff-time position over a level-ground arc.
	var flight_time := 2.0 * launch_speed / gravity
	var travel_speed := hop_speed if speed <= 0.0 else speed
	velocity = Vector2(clampf(horizontal_offset / flight_time, -travel_speed, travel_speed), -launch_speed)
	if not is_zero_approx(velocity.x):
		_sprite.flip_h = velocity.x < 0.0


func _nearest_player() -> Player:
	var nearest: Player
	var nearest_distance := detection_radius * detection_radius
	for member in get_tree().get_nodes_in_group(&"player"):
		var player := member as Player
		if player == null or player.health <= 0 or player.is_petrified():
			continue
		var distance := global_position.distance_squared_to(player.sprite.global_position)
		if distance <= nearest_distance:
			nearest = player
			nearest_distance = distance
	return nearest


func _update_visual(delta: float) -> void:
	var stretch := 0.0
	var lean := 0.0
	if is_on_floor():
		var windup := 1.0 - smoothstep(0.0, WINDUP_DURATION, _hop_wait)
		var landing := _landing_strength * exp(-12.0 * _landing_elapsed) * cos(TAU * 4.5 * _landing_elapsed)
		stretch = -0.22 * windup - landing
	else:
		stretch = 0.30 * clampf(absf(velocity.y) / high_hop_velocity, 0.0, 1.0)
		lean = 0.15 * velocity.x / hop_speed

	var blend := 1.0 - exp(-42.0 * delta)
	_stretch = lerpf(_stretch, stretch, blend)
	_lean = lerpf(_lean, lean, blend)
	# Scale and shear around the feet so the base stays on the contact point.
	_visual.transform = Transform2D(
		Vector2(1.0 - _stretch * 0.7, 0.0),
		Vector2(-_lean, 1.0 + _stretch),
		Vector2.ZERO
	)


func _apply_skin() -> void:
	if is_instance_valid(_sprite):
		_sprite.texture = SKIN_TEXTURES[variant]
