extends "res://hazards/falling_hazard.gd"

@export_range(1, 20) var player_damage := 1

@onready var _shape: CollisionShape2D = $CollisionShape2D
var _struck_player := false

func reset() -> void:
	super.reset()
	_struck_player = false


func _damage_enemies(space: PhysicsDirectSpaceState2D, motion: Vector2) -> void:
	super._damage_enemies(space, motion)
	if _struck_player:
		return
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _shape.shape
	query.transform = _shape.global_transform
	query.motion = motion
	query.collision_mask = 8 | 512
	for hit in space.intersect_shape(query):
		var player := Player.from_body(hit.collider)
		if player != null:
			_struck_player = true
			player.take_damage(player_damage, global_position)
			break


func _finish_drop() -> void:
	# The hoist owns the impact pose and restores the entire mechanism.
	_landing_timer = null
