class_name EventTrigger
extends Interactable

signal sequence_started(activator: Node2D)
signal action_started(index: int, action: EventAction)
signal sequence_finished(completed: bool)

const DIALOGUE_PROMPT := preload("res://interaction/dialogue_prompt.tscn")

@export var enabled := true
@export var one_shot := true
## Enable to start with the interaction key. Disable to start on overlap.
@export var requires_interaction := false
## Create an EventAction, choose Type, then configure the fields for that action.
@export var actions: Array[EventAction] = []
@export var dialogue_prompt_offset := Vector2(0, -112)

@export_group("Scene Services")
## Empty references are discovered from the current scene.
@export var player: Player
@export var camera_controller: CameraController
@export var dialogue_ui: DialogueUI

var has_played := false
var _context: EventSequenceContext
var _dialogue_prompt: Sprite2D


func _ready() -> void:
	if requires_interaction:
		set_collision_layer_value(2, true)
		monitorable = true
		monitoring = false
		set_physics_process(false)
		for action in actions:
			if action != null and action.type == EventAction.Type.DIALOGUE and action.dialogue != null:
				_dialogue_prompt = DIALOGUE_PROMPT.instantiate() as Sprite2D
				_dialogue_prompt.position = dialogue_prompt_offset
				_dialogue_prompt.visible = is_interactable()
				add_child(_dialogue_prompt)
				break
		return
	body_entered.connect(_on_entered)
	area_entered.connect(_on_entered)
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	if not _can_start() or EventSequenceContext.is_scene_paused(get_tree()):
		return
	var shape_node := get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if shape_node == null or shape_node.shape == null:
		return
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape_node.shape
	query.transform = shape_node.global_transform
	query.collision_mask = collision_mask
	query.collide_with_bodies = true
	query.collide_with_areas = true
	query.exclude = [get_rid()]
	for hit in get_world_2d().direct_space_state.intersect_shape(query):
		var collider := hit.get("collider") as Node2D
		if collider != null:
			trigger(collider)
			return


func is_running() -> bool:
	return is_instance_valid(_context)


func is_interactable() -> bool:
	return requires_interaction and super.is_interactable() and _can_start()


func interact(body: Node2D) -> void:
	if is_interactable() and trigger(body) and _dialogue_prompt != null:
		_dialogue_prompt.hide()


func _can_start() -> bool:
	return enabled and not is_running() and not (one_shot and has_played)


## Can also be invoked from a signal or custom script.
func trigger(body: Node2D = null) -> bool:
	if not is_inside_tree() or not _can_start():
		return false
	if EventSequenceContext.is_scene_paused(get_tree()):
		return false
	var context := EventSequenceContext.new()
	context.trigger = self
	context.activator = body
	context.player = player if is_instance_valid(player) else get_tree().get_first_node_in_group(&"player") as Player
	context.camera = camera_controller if is_instance_valid(camera_controller) else get_viewport().get_camera_2d() as CameraController
	context.dialogue_ui = dialogue_ui if is_instance_valid(dialogue_ui) else get_tree().get_first_node_in_group(&"dialogue_ui") as DialogueUI
	_context = context
	add_child(context)
	_run.call_deferred(context)
	return true


func cancel() -> void:
	if not is_running():
		return
	var context := _context
	context.abort()
	_complete(context, false)


func reset() -> void:
	cancel()
	has_played = false


func _on_entered(body: Node2D) -> void:
	trigger(body)


func _run(context: EventSequenceContext) -> void:
	if _context != context or not context.running:
		return
	sequence_started.emit(context.activator)
	for index in actions.size():
		if not is_instance_valid(context) or _context != context:
			return
		var action := actions[index]
		if action == null:
			context.abort("Action %d is empty." % (index + 1))
			break
		action_started.emit(index, action)
		if not context.running or not await context.execute(action):
			break
	if is_instance_valid(context) and _context == context:
		var completed := await context.wait_for_movements()
		_complete(context, completed)


func _complete(context: EventSequenceContext, completed: bool) -> void:
	if _context != context:
		return
	_context = null
	if not context.error.is_empty():
		push_warning("EventTrigger %s: %s" % [get_path(), context.error])
	context.finish()
	has_played = has_played or completed
	if one_shot and has_played and _dialogue_prompt != null:
		_dialogue_prompt.hide()
	context.queue_free()
	sequence_finished.emit(completed)


func _exit_tree() -> void:
	cancel()
