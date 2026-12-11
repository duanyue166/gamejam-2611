extends Area2D

const ARROW_SCENE := preload("res://hazards/arrow_projectile.tscn")
const ARROW_DISTANCE := 1000.0
const ARROW_SPEED := 1200.0

@export var prompt_text := ""
@export var petrified_prompt_text := ""
@export var demonstrate_stone_immunity := false

var _demonstration_arrow: ArrowProjectile


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func get_tutorial_text(player: Player) -> String:
	if player.is_petrified() and not petrified_prompt_text.is_empty():
		return petrified_prompt_text
	return prompt_text


func _on_body_entered(body: Node2D) -> void:
	var player := Player.from_body(body)
	if not is_instance_valid(player):
		return
	player.get_node(^"InteractionArea").track_tutorial_area(self)
	if demonstrate_stone_immunity and body is PlayerStone:
		_launch_demonstration_arrow.call_deferred(body)


func _launch_demonstration_arrow(stone: PlayerStone) -> void:
	if not is_inside_tree() or not is_instance_valid(stone) or is_instance_valid(_demonstration_arrow):
		return
	var player := stone.controlling_player
	if not is_instance_valid(player) or player.health <= 0 or not overlaps_body(stone):
		return

	var target := player.get_projectile_target_position()
	var start := target + Vector2.RIGHT * ARROW_DISTANCE
	_demonstration_arrow = ARROW_SCENE.instantiate() as ArrowProjectile
	_demonstration_arrow.collision_mask |= 1 << (PlayerStone.CONTROLLED_COLLISION_LAYER - 1)
	add_child(_demonstration_arrow)
	_demonstration_arrow.launch_homing(start, target, ARROW_SPEED, 1, 2.0, ARROW_DISTANCE * 2.0, 0)
