extends SceneTree

const STATIC_PLATFORM := preload("res://mechanisms/static_platform.tscn")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var player := (load("res://player.tscn") as PackedScene).instantiate() as CharacterBody2D
	var stone := (load("res://player_stone.tscn") as PackedScene).instantiate() as CharacterBody2D
	var player_mask := player.collision_mask
	var stone_mask := stone.collision_mask
	player.free()
	stone.free()

	var cave := (load("res://stages/stage_cave_02.tscn") as PackedScene).instantiate()
	var shaft := cave.get_node("Bounds/ShaftBoundaries") as Node2D
	var lift := cave.get_node("Reservoir/Lift") as MovingPlatform
	shaft.get_parent().remove_child(shaft)
	shaft.owner = null
	root.add_child(shaft)
	lift.get_parent().remove_child(lift)
	lift.owner = null
	cave.free()
	await physics_frame
	await physics_frame
	_check(shaft.get_child_count() > 0, "The cave shaft has boundary platforms")
	for platform: StaticBody2D in shaft.get_children():
		for mask in [player_mask, stone_mask]:
			_check_ray(platform, Vector2(0, -40), Vector2.ZERO, mask, -12.0)
			_check_ray(platform, Vector2(0, 40), Vector2.ZERO, mask, 12.0)

	var forest := (load("res://stages/stage_forest_02.tscn") as PackedScene).instantiate()
	for platform_name in [^"StaticPlatform", ^"StaticPlatform2", ^"StaticPlatform3"]:
		var platform := forest.get_node(platform_name) as StaticBody2D
		forest.remove_child(platform)
		platform.owner = null
		root.add_child(platform)
		await physics_frame
		await physics_frame
		_check_ray(platform, Vector2(0, -40), Vector2.ZERO, player_mask, -12.0)
		platform.free()
	forest.free()

	await _check_custom_geometry(player_mask)
	await _check_lift_rider(lift, player_mask)
	for platform_layer in [1, 1 << 4]:
		await _check_grounded_petrification(platform_layer)
	print("StaticPlatform collision check. Failures: ", _failures)
	quit(int(_failures > 0))


func _check_custom_geometry(player_mask: int) -> void:
	var platform := STATIC_PLATFORM.instantiate() as StaticBody2D
	platform.set(&"platform_material", 1)
	platform.set(&"jump_through_from_below", true)
	root.add_child(platform)
	var probe := _add_probe(Vector2(300, 0), 3.0, player_mask)
	await physics_frame
	await physics_frame
	_check(probe.test_move(Transform2D(0.0, Vector2(0, -40)), Vector2(0, 40)), "One-way platform supports a player from above")
	_check(not probe.test_move(Transform2D(0.0, Vector2(0, 40)), Vector2(0, -40)), "One-way platform allows jumping through from below")
	probe.free()

	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(40, 16)
	collider.shape = shape
	collider.position = Vector2(60, 20)
	platform.add_child(collider)
	await physics_frame
	await physics_frame
	_check(collider.one_way_collision, "Custom geometry uses the same one-way setting")
	_check_ray(platform, Vector2(60, -40), Vector2(60, 20), player_mask, 12.0)
	_check(_ray(platform, Vector2(0, -40), Vector2.ZERO, player_mask).is_empty(), "Custom geometry replaces the default rectangle")

	collider.disabled = true
	await physics_frame
	await physics_frame
	_check(_ray(platform, Vector2(60, -40), Vector2(60, 20), player_mask).is_empty(), "Disabled custom geometry stays disabled")
	_check(_ray(platform, Vector2(0, -40), Vector2.ZERO, player_mask).is_empty(), "A disabled custom collider does not restore the default")
	platform.remove_child(collider)
	collider.free()
	await physics_frame
	await physics_frame
	_check_ray(platform, Vector2(0, -40), Vector2.ZERO, player_mask, -12.0)
	platform.free()


func _check_lift_rider(lift: MovingPlatform, player_mask: int) -> void:
	var start := Marker2D.new()
	var end := Marker2D.new()
	end.position = Vector2(-104, -500)
	root.add_child(start)
	root.add_child(end)
	lift.anchor_a = start
	lift.anchor_b = end
	root.add_child(lift)
	var rider := _add_probe(Vector2(0, -50), 8.0, player_mask)
	for frame in range(20):
		await physics_frame
		rider.velocity = Vector2(0, 100)
		rider.move_and_slide()
	_check(rider.is_on_floor(), "A rider can board the lift")
	var relative_position := rider.position - lift.position
	for destination in [end, start]:
		if destination == end:
			lift.move_on()
		else:
			lift.move_back()
		var stayed_on_deck := true
		for frame in range(70):
			await physics_frame
			rider.velocity = Vector2(0, 100)
			rider.move_and_slide()
			stayed_on_deck = stayed_on_deck and rider.is_on_floor() and (
				(rider.position - lift.position).distance_to(relative_position) < 0.5
			)
		_check(lift.position.is_equal_approx(destination.position), "The lift reaches its destination")
		_check(stayed_on_deck, "The rider moves with the deck throughout the trip")
	rider.free()
	lift.free()
	start.free()
	end.free()


func _check_grounded_petrification(platform_layer: int) -> void:
	var platform := STATIC_PLATFORM.instantiate() as StaticBody2D
	platform.collision_layer = platform_layer
	platform.set(&"jump_through_from_below", true)
	root.add_child(platform)
	var player := (load("res://player.tscn") as PackedScene).instantiate() as CharacterBody2D
	player.position = Vector2(0, -80)
	root.add_child(player)
	for frame in range(30):
		await physics_frame
	_check(player.is_on_floor(), "The player lands on the one-way platform")
	var standing_y := player.position.y

	Input.action_press(&"ability_2")
	await physics_frame
	await physics_frame
	Input.action_release(&"ability_2")
	for frame in range(15):
		await physics_frame
	var stone := player.get(&"_stone") as CharacterBody2D
	_check(stone != null and stone.is_on_floor() and absf(stone.position.y - standing_y) < 2.0,
		"Petrifying on a one-way platform keeps the player on its surface (layer mask %d)" % platform_layer)

	if stone != null:
		stone.free()
	player.free()
	platform.free()


func _add_probe(position: Vector2, radius: float, mask: int) -> CharacterBody2D:
	var probe := CharacterBody2D.new()
	probe.collision_layer = 0
	probe.collision_mask = mask
	probe.position = position
	var collider := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = radius
	collider.shape = shape
	probe.add_child(collider)
	root.add_child(probe)
	return probe


func _check_ray(platform: StaticBody2D, from: Vector2, to: Vector2, mask: int, local_y: float) -> void:
	var hit := _ray(platform, from, to, mask)
	_check(hit.get("collider") == platform, "%s registers on mask %d" % [platform.get_path(), mask])
	if hit.has("position"):
		_check(absf(platform.to_local(hit.position).y - local_y) < 0.1, "%s collision matches the platform bounds" % platform.get_path())


func _ray(platform: StaticBody2D, from: Vector2, to: Vector2, mask: int) -> Dictionary:
	var ray := PhysicsRayQueryParameters2D.create(platform.to_global(from), platform.to_global(to), mask)
	return root.world_2d.direct_space_state.intersect_ray(ray)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
