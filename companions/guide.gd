extends DialogueTrigger

@onready var _interaction_shape: CollisionShape2D = $CollisionShape2D


func accepts_pointer_at(world_position: Vector2) -> bool:
	return _interaction_shape.shape.get_rect().has_point(_interaction_shape.to_local(world_position))
