extends DeadZone

@onready var _rock: RollingRock = get_parent()
@onready var _zone_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	body_shape_entered.connect(_on_body_shape_entered)


func _on_body_shape_entered(
	_body_rid: RID, body: Node2D, body_shape_index: int, _local_shape_index: int
) -> void:
	if body is Player:
		var shape_owner_id: int = body.shape_find_owner(body_shape_index)
		var player_shape := body.shape_owner_get_owner(shape_owner_id) as CollisionShape2D
		_recover_player.call_deferred(body, player_shape)


func _recover_player(player: Player, player_shape: CollisionShape2D) -> void:
	if not is_instance_valid(player) or player.health <= 0 or player.is_petrified():
		return
	# Re-enabling the human collider after a teleport can report its old position.
	if not is_instance_valid(player_shape) or not _zone_shape.shape.collide(
		_zone_shape.global_transform, player_shape.shape, player_shape.global_transform
	):
		return
	_rock.reset()
	super._on_body_entered(player)
