class_name KnightBrain
extends Node

const SOLIDS := 1 | 16 | 1024
const AVOID := 1 << 11 # Arena spikes and pressure plates.
const BODY_RADIUS := 39.0
const STEP_HEIGHT := 24.0

## Disable to keep the knight idle while retaining physics and damage handling.
@export var ai_enabled := true:
	set(value):
		if ai_enabled == value:
			return
		ai_enabled = value
		if not value and is_instance_valid(knight) and knight.is_node_ready():
			knight.stop_ai_action()

@onready var knight: Knight = get_parent()
@onready var p: KnightPhaseProfile = knight.profile
@onready var _body_collider: CollisionShape2D = knight.get_node("CollisionShape2D")
@onready var _terrain_exclusions: Array[RID] = [knight.get_rid()]

var player: Player
var _stone_platform: PhysicsBody2D
var jump_landing_x := 0.0
var _still := 0.0
var _previous := Vector2.ZERO
var _previous_distance := 0.0
var _measured_velocity := Vector2.ZERO
var _closing := false
var _rear_reacquire_left := 0.0
var _saw_slam := false
var _saw_approach := false
var _sword_dodged := false
var _noticed: Dictionary[int, bool] = {}
var _projectile_path := SegmentShape2D.new()


func observe(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group(&"player") as Player
		if player == null:
			return
		player.rewound.connect(_on_rewind)
		player.attack_started.connect(_on_sword_started)
		_previous = player.global_position
		_previous_distance = absf(offset().x)
	_sync_stone_platform(player.get_petrified_platform())
	if knight.debug_control_enabled:
		return
	var position_now := player.global_position
	_rear_reacquire_left = maxf(0.0, _rear_reacquire_left - delta)
	var current_x := (position_now.x - knight.global_position.x) * knight.facing
	if current_x > 0.0:
		_rear_reacquire_left = 0.0
	elif current_x < 0.0 and ai_enabled and knight.state in [Knight.State.IDLE, Knight.State.APPROACH, Knight.State.RETREAT, Knight.State.WANDER]:
		var previous_x := (_previous.x - knight.global_position.x) * knight.facing
		if previous_x >= 0.0:
			var crossing_y := lerpf(_previous.y, position_now.y, previous_x / (previous_x - current_x))
			if absf(crossing_y - knight.global_position.y) <= p.vertical_tolerance:
				_rear_reacquire_left = 0.0
				knight.time_left = 0.0
	_measured_velocity = (position_now - _previous) / delta
	var distance := absf(offset().x)
	_closing = distance < _previous_distance
	_previous_distance = distance
	_previous = position_now
	_still = _still + delta if _measured_velocity.length() <= p.still_speed else 0.0
	if not player.is_petrified() or _measured_velocity.y <= 0:
		_saw_slam = false
	if not _is_approaching():
		_saw_approach = false


func _on_rewind(_from: Vector2) -> void:
	_previous = player.global_position
	_previous_distance = absf(offset().x)
	_measured_velocity = Vector2.ZERO
	_still = 0.0
	_closing = false
	_saw_slam = false
	_saw_approach = false
	if not ai_enabled or knight.debug_control_enabled:
		return
	_rear_reacquire_left = p.rear_reacquire_delay if offset().x * knight.facing < 0.0 else 0.0
	if knight.state in [Knight.State.IDLE, Knight.State.APPROACH, Knight.State.RETREAT, Knight.State.WANDER]:
		knight.wait_and_watch(0.0)


func is_reacquiring_player() -> bool:
	return _rear_reacquire_left > 0.0


func offset() -> Vector2:
	return player.global_position - knight.global_position


func _available() -> bool:
	if not is_instance_valid(player) or player.health <= 0:
		return false
	if knight.arena_bounds.has_area():
		return knight.arena_bounds.has_point(player.global_position)
	return offset().length() <= p.chase_range


func toward_player() -> float:
	if is_instance_valid(player) and not is_zero_approx(offset().x):
		return signf(offset().x)
	return knight.facing


func _sync_stone_platform(platform: PhysicsBody2D) -> void:
	# The controlled statue also owns a one-way floor. On rewind that floor
	# becomes ordinary terrain again, while the player is free to cross the knight.
	if platform == null and _terrain_exclusions.size() == 1:
		return
	if is_instance_valid(_stone_platform):
		if _stone_platform == platform:
			return
		knight.remove_collision_exception_with(_stone_platform)
	_stone_platform = platform
	_terrain_exclusions.resize(1)
	if platform != null:
		knight.add_collision_exception_with(platform)
		_terrain_exclusions.append(platform.get_rid())


func _ray(start: Vector2, end: Vector2, mask: int, areas := false, ignore_one_way := false) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(start, end, mask, _terrain_exclusions)
	query.collide_with_areas = areas
	query.collide_with_bodies = not areas
	query.hit_from_inside = true
	var space := knight.get_world_2d().direct_space_state
	var hit := space.intersect_ray(query)
	while ignore_one_way and not hit.is_empty():
		var body := hit.collider as CollisionObject2D
		if body == null:
			break
		var shape := body.shape_owner_get_owner(body.shape_find_owner(hit.shape))
		if not (shape is CollisionShape2D or shape is CollisionPolygon2D) or not shape.one_way_collision:
			break
		var excluded := query.exclude
		excluded.append(hit.rid)
		query.exclude = excluded
		hit = space.intersect_ray(query)
	return hit


func _clear_to_target() -> bool:
	return _ray(knight.global_position + Vector2.UP * 80, player.get_projectile_target_position(), SOLIDS).is_empty()


func can_strike(extra := -1.0) -> bool:
	if not _available():
		return false
	var d := offset()
	var reach := p.melee_reach + (p.lunge_distance if extra < 0.0 else extra)
	return d.x * knight.facing >= 0 and absf(d.x) <= reach and absf(d.y) <= p.vertical_tolerance and _clear_to_target()


func _floor_at(x: float, depth: float) -> bool:
	var start := knight.global_position + Vector2(x, -16)
	return not _ray(start, start + Vector2.DOWN * (depth + 16), SOLIDS).is_empty()


func _marked(x: float, depth := 12.0) -> bool:
	var foot := knight.global_position + Vector2(x, 0)
	return not _ray(foot + Vector2.UP * 52, foot + Vector2.DOWN * depth, AVOID, true).is_empty()


func can_step(heading: float, committed := false, ahead := 0.0) -> bool:
	if heading == 0.0:
		return false
	var lead := heading * (BODY_RADIUS + 12.0 + ahead)
	var chest := knight.global_position + Vector2.UP * 75
	if not _ray(chest, chest + Vector2(lead, 0), SOLIDS, false, true).is_empty():
		return false
	var foot := knight.global_position + Vector2(lead, 0.0)
	var floor_hit := _ray(foot + Vector2.UP * 16, foot + Vector2.DOWN * 42, SOLIDS)
	if floor_hit.is_empty():
		return false
	return committed or p.phase == 1 or not _marked(lead, floor_hit.position.y - foot.y + 6.0)


func should_jump(heading: float) -> bool:
	if not is_instance_valid(player) or heading == 0.0:
		return false
	var g := knight.get_gravity().y * knight.gravity_scale
	var flight := -2.0 * knight.jump_velocity / g
	var distance := heading * knight.move_speed * flight
	var crossing := p.phase >= 2 and _marked(heading * (BODY_RADIUS + 18.0))
	var climb := knight.state == Knight.State.APPROACH and offset().y < -70.0
	if not crossing and not climb:
		return false
	# One-way ledges can be reached from beneath. Sample the landing region and
	# the width of the capsule on both sides of a marked crossing.
	var peak := knight.jump_velocity * knight.jump_velocity / (2.0 * g)
	if climb:
		var landing_x := clampf(offset().x, -absf(distance * 0.7), absf(distance * 0.7))
		var ledge := knight.global_position + Vector2(landing_x, -peak)
		var support := _ray(ledge, ledge + Vector2.DOWN * (peak - 45.0), SOLIDS)
		if not support.is_empty():
			var platform: Node = support.collider
			if platform is MovingPlatform or (platform is StaticBody2D and platform.get("jump_through_from_below") == true):
				jump_landing_x = ledge.x
				return true
	if not crossing:
		return false
	var chest := knight.global_position + Vector2.UP * (peak + 90.0)
	# A full jump can land on the next trap. Shorten it until the entire
	# capsule fits on safe ground beyond the obstacle immediately ahead.
	while absf(distance) > BODY_RADIUS * 2.0 + 18.0:
		if _floor_at(distance, 45) and not _marked(distance - BODY_RADIUS) and not _marked(distance) and not _marked(distance + BODY_RADIUS):
			if _ray(chest, chest + Vector2(distance, 0), SOLIDS, false, true).is_empty():
				jump_landing_x = knight.global_position.x + distance
				return true
		distance -= heading * BODY_RADIUS
	return false


func _descent_on_side(heading: float) -> Vector2:
	var feet := knight.global_position
	var chest := feet + Vector2.UP * 75.0
	var spacing := BODY_RADIUS * 0.5
	var lip_distance := INF
	var gravity := knight.get_gravity().y * knight.gravity_scale
	for i in range(1, 1 + ceili(p.ledge_search_distance / spacing)):
		var distance := i * spacing
		var ahead := Vector2(heading * distance, 0)
		if not _ray(chest + ahead - Vector2(heading * spacing, 0), chest + ahead, SOLIDS, false, true).is_empty():
			break
		var ground := _ray(feet + ahead + Vector2.UP * 12, feet + ahead + Vector2.DOWN * p.max_safe_drop, SOLIDS)
		if ground.is_empty():
			lip_distance = minf(lip_distance, distance)
			continue
		var landing: Vector2 = ground.position
		var drop := landing.y - feet.y
		if drop < STEP_HEIGHT:
			if is_finite(lip_distance) or (p.phase >= 2 and _marked(ahead.x)):
				break
			continue
		lip_distance = minf(lip_distance, distance)
		var air_travel := knight.move_speed * sqrt(2.0 * drop / gravity)
		# The lip can be anywhere between the first missing tread and the previous probe.
		if distance - lip_distance + spacing > air_travel:
			break
		# Clear the lip with the whole capsule. Check the landing surface itself,
		# so a plate beneath the platform does not block walking along its top.
		if distance - lip_distance < BODY_RADIUS or not _safe_landing(landing):
			continue
		return landing
	return Vector2.INF


func _safe_landing(landing: Vector2) -> bool:
	for side: float in [-BODY_RADIUS, 0.0, BODY_RADIUS]:
		var foot := landing + Vector2(side, 0)
		if _ray(foot + Vector2.UP * 12, foot + Vector2.DOWN * 12, SOLIDS).is_empty():
			return false
		if p.phase >= 2 and not _ray(foot + Vector2.UP * 52, foot + Vector2.DOWN * 8, AVOID, true).is_empty():
			return false
	return true


func _descent_target(toward: float) -> Vector2:
	var best := Vector2.INF
	var best_length := INF
	for heading: float in [toward, -toward]:
		var landing := _descent_on_side(heading)
		if landing.is_finite():
			var length := absf(landing.x - knight.global_position.x) + landing.distance_to(player.global_position)
			if length < best_length:
				best_length = length
				best = landing
	return best


func _is_approaching() -> bool:
	if not is_instance_valid(player) or player.is_petrified() or not _closing:
		return false
	var d := offset()
	var player_facing := -1.0 if player.sprite.flip_h else 1.0
	return absf(d.x) <= p.approach_notice and absf(d.y) < p.vertical_tolerance and (
		player_facing == -toward_player() and _measured_velocity.x * player_facing > p.still_speed)


func _slam_incoming() -> bool:
	var d := offset()
	if not player.is_petrified() or d.y >= -20 or _measured_velocity.y < 70:
		return false
	var arrival := maxf(0.0, -d.y - 145.0) / _measured_velocity.y
	return arrival <= p.prediction_time and absf(d.x + _measured_velocity.x * arrival) <= p.danger_clearance


func dodge_distance(heading: float) -> float:
	if heading == 0.0:
		return 0.0
	var distance := p.dodge_distance
	if is_instance_valid(player) and heading == toward_player():
		distance = minf(distance, absf(offset().x) + BODY_RADIUS * 2.2)
	return distance


func _dodge_lane(heading: float) -> bool:
	var distance := dodge_distance(heading)
	var steps := maxi(1, ceili(distance / BODY_RADIUS))
	for i in range(steps + 1):
		if not can_step(heading, false, distance * i / steps):
			return false
	return true


func dodge_heading(preferred: float) -> float:
	for heading: float in [preferred, -preferred]:
		if _dodge_lane(heading):
			return heading
	for heading: float in [preferred, -preferred]:
		if can_step(heading):
			return heading
	return 0.0


func _try_dodge(toward: float) -> bool:
	if knight.dodge_cooldown > 0.0 or p.dodge_chance <= 0.0 or randf() >= p.dodge_chance:
		return false
	for heading: float in [toward, -toward]:
		if _dodge_lane(heading):
			knight.begin_dodge(heading)
			return true
	return false


func _on_sword_started() -> void:
	_sword_dodged = false
	if not ai_enabled or knight.debug_control_enabled or is_reacquiring_player() or not _available():
		return
	var toward := toward_player()
	var d := offset()
	if absf(d.x) > p.dodge_range or absf(d.y) > p.vertical_tolerance:
		return
	if (not is_zero_approx(d.x) and player.sprite.flip_h != (toward > 0.0)) or not _clear_to_target():
		return
	try_dodge_sword(player)


func try_dodge_sword(attacker: Player) -> bool:
	if _sword_dodged and attacker == player and attacker.is_attacking():
		return true
	if not knight.should_dodge_player_attack(attacker.global_position):
		return false
	knight.dodge_direct_attack(attacker.global_position)
	_sword_dodged = attacker == player and attacker.is_attacking()
	return true


func react() -> bool:
	if not ai_enabled or is_reacquiring_player() or not _available():
		return false
	if p.phase == 1:
		return false
	var toward := toward_player()
	if not _saw_slam and _slam_incoming():
		_saw_slam = true
		if _try_dodge(toward):
			return true
		if randf() < p.slam_retreat and can_step(-toward):
			knight.begin_move(Knight.State.RETREAT, -toward, p.retreat_distance)
			return true
	if not _is_approaching():
		return false
	if not _saw_approach and knight.retreat_cooldown == 0:
		_saw_approach = true
		if randf() < p.approach_retreat and can_step(-toward):
			knight.begin_move(Knight.State.RETREAT, -toward, p.retreat_distance)
			return true
	return false


func should_evade_projectile() -> bool:
	if p.notice_projectile <= 0.0:
		return false
	for hazard in get_tree().get_nodes_in_group(&"arena_projectile"):
		var arrow := hazard as ArrowProjectile
		if arrow == null or not arrow.is_physics_processing() or arrow.is_queued_for_deletion():
			continue
		var id := arrow.get_instance_id()
		if _noticed.has(id):
			continue
		_projectile_path.b = arrow.get_flight_velocity() * p.prediction_time
		var path_transform := Transform2D(0.0, arrow.global_position)
		if not _body_collider.shape.collide(_body_collider.global_transform, _projectile_path, path_transform):
			continue
		_noticed[id] = true
		arrow.tree_exited.connect(func(): _noticed.erase(id), CONNECT_ONE_SHOT)
		if randf() < p.notice_projectile:
			return true
	return false


func can_counter() -> bool:
	if is_reacquiring_player() or not _available() or knight.attack_cooldown > 0 or randf() >= p.counter_chance:
		return false
	var player_faces_knight := player.sprite.flip_h == (toward_player() > 0.0)
	return not player_faces_knight and absf(offset().x) <= p.melee_reach and absf(offset().y) <= p.vertical_tolerance and _clear_to_target()


func decide() -> void:
	if not ai_enabled or is_reacquiring_player():
		return
	if not _available():
		knight.wait_and_watch(p.action_interval)
		return
	var toward := toward_player()
	var distance := absf(offset().x)
	var stationary := _still >= p.still_time
	var aggression := p.idle_aggression if stationary else p.initiative
	var last_hit := knight.hit_target
	knight.hit_target = false
	knight.set_facing(toward)
	var in_reach := can_strike(0.0)
	if in_reach:
		var ready_to_swing := knight.attack_cooldown <= 0.0
		if ready_to_swing and last_hit and randf() < p.followup_chance:
			knight.begin_attack(false)
			return
		if knight.retreat_cooldown <= 0.0 and can_step(-toward):
			if p.phase >= 2 and knight.health * 2 <= Knight.MAX_HEALTH and randf() < p.approach_retreat:
				knight.begin_move(Knight.State.RETREAT, -toward, p.retreat_distance)
				return
			if stationary and randf() < p.wander_chance:
				knight.begin_move(Knight.State.WANDER, -toward, p.wander_distance)
				return
		if ready_to_swing:
			knight.begin_attack(false)
		else:
			knight.wait_and_watch(knight.attack_cooldown)
		return
	if knight.attack_cooldown <= 0.0 and can_strike() and randf() < aggression:
		knight.begin_attack(false)
		return
	if offset().y >= STEP_HEIGHT and knight.is_on_floor():
		var landing := _descent_target(toward)
		if landing.is_finite():
			knight.begin_descent(landing)
			return
	if p.ranged_chance > 0 and knight.ranged_cooldown == 0 and distance >= p.ranged_min and (
		distance <= p.ranged_max and _clear_to_target() and randf() < p.ranged_chance):
		knight.begin_attack(true)
		return
	var stride := knight.move_speed * p.action_interval
	if absf(offset().y) <= p.vertical_tolerance:
		# Stop inside reliable sword range, even if the next decision tick
		# would otherwise carry the knight past a motionless target.
		stride = clampf(distance - p.melee_reach * 0.8, knight.move_speed / Engine.physics_ticks_per_second, stride)
	knight.begin_move(Knight.State.APPROACH, toward, stride)
