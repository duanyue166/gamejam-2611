class_name ProximityDialogueCharacter
extends DialogueTrigger

@onready var _interaction_shape: CollisionShape2D = $CollisionShape2D
@onready var _visual: VisibilityTransition2D = $Visual

var _player_in_range := false
var _dialogue_enabled := false
var _dialogue_areas: Array[DialogueTrigger] = []


func _ready() -> void:
	if monitoring:
		_dialogue_areas.append(self)
	for child in get_children():
		if child is DialogueTrigger and child.monitoring:
			_dialogue_areas.append(child)
	_set_dialogue_enabled(false)
	_visual.transition_finished.connect(_on_reveal_finished)


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Player
	var in_range := player != null and _is_player_in_range(player)
	if in_range == _player_in_range:
		return
	_player_in_range = in_range
	if in_range:
		_visual.appear()
	else:
		_set_dialogue_enabled(false)
		_visual.disappear()


func _is_player_in_range(player: Player) -> bool:
	var camera := get_viewport().get_camera_2d()
	var zoom_x := camera.zoom.x if camera != null else 1.0
	var radius := get_viewport_rect().size.x * 0.3 / zoom_x
	return global_position.distance_squared_to(player.global_position) <= radius * radius


func _on_reveal_finished(revealed: bool) -> void:
	if revealed:
		_set_dialogue_enabled(true)


func _set_dialogue_enabled(enabled: bool) -> void:
	_dialogue_enabled = enabled
	for trigger in _dialogue_areas:
		trigger.set_deferred(&"monitoring", enabled)


func is_interactable() -> bool:
	return _dialogue_enabled and super.is_interactable()


func accepts_pointer_at(world_position: Vector2) -> bool:
	return _interaction_shape.shape.get_rect().has_point(_interaction_shape.to_local(world_position))
