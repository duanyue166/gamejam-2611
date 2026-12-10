class_name EventActorMotion
extends Node
## Drives the actor's own collision, gravity and animation implementation.

const CONTROL_META := &"event_actor_motion"

var actor: CharacterBody2D
var context: EventSequenceContext
var done := false
var succeeded := false
var error := ""

var _action: EventAction
var _points: Array[Node2D] = []
var _point_index := 0
var _elapsed := 0.0
var _was_processing := false
var _holding_position := Vector2.ZERO


func start(body: CharacterBody2D, sequence: EventSequenceContext) -> bool:
	if body.has_meta(CONTROL_META) or not body.has_method(&"step_event_movement"):
		return false
	if not body.begin_event_control():
		return false
	actor = body
	context = sequence
	_was_processing = actor.is_physics_processing()
	actor.set_meta(CONTROL_META, self)
	actor.set_physics_process(false)
	context.keep_processing(actor)
	if actor is Player:
		actor.set_event_input_locked(self, true)
	return true


func move(action: EventAction, points: Array[Node2D]) -> void:
	_action = action
	_points = points
	_point_index = 0
	_elapsed = 0.0
	done = false
	succeeded = false
	error = ""


func _physics_process(delta: float) -> void:
	if not is_instance_valid(context) or not context.running or context.is_suspended():
		return
	if not is_instance_valid(actor) or actor.is_queued_for_deletion():
		_fail("The moving character was removed.")
		return
	if done:
		if succeeded:
			actor.step_event_movement(_holding_position, _action.move_speed, false, delta)
		return
	_elapsed += delta
	if _action.timeout > 0.0 and _elapsed >= _action.timeout:
		_fail("Character %s could not reach %s before the timeout (position=%s, on_floor=%s, point=%d/%d)." % [actor.name, str(_points[_point_index].global_position), str(actor.global_position), str(actor.is_on_floor()), _point_index + 1, _points.size()])
		return
	var point := _points[_point_index]
	if not is_instance_valid(point) or not point.is_inside_tree():
		_fail("The character's destination was removed.")
		return
	var destination := point.global_position
	var offset := destination - actor.global_position
	if absf(offset.x) <= _action.arrival_tolerance and absf(offset.y) <= _action.arrival_tolerance and actor.is_on_floor():
		_point_index += 1
		if _point_index == _points.size():
			done = true
			succeeded = true
			_holding_position = actor.global_position
			actor.velocity.x = 0.0
		return
	if not actor.step_event_movement(destination, _action.move_speed, _action.allow_jump, delta):
		_fail("The character can no longer move under event control.")


func release() -> void:
	if not is_instance_valid(actor) or not actor.has_meta(CONTROL_META) or actor.get_meta(CONTROL_META) != self:
		return
	actor.remove_meta(CONTROL_META)
	actor.velocity.x = 0.0
	if actor is Player:
		actor.set_event_input_locked(self, false)
	actor.set_physics_process(_was_processing)


func _fail(message: String) -> void:
	if done:
		return
	error = message
	done = true
	succeeded = false
	context.abort(message)


func _exit_tree() -> void:
	release()


## Local platform navigation. Intermediate markers describe more complex routes.
static func wants_jump(body: CharacterBody2D, destination: Vector2, jump_velocity: float,
		gravity: float, speed: float) -> bool:
	if not body.is_on_floor() or gravity <= 0.0:
		return false
	var offset := destination - body.global_position
	var heading := signf(offset.x)
	var up := body.up_direction
	var forward := Vector2(heading, 0.0)
	var reach := speed * absf(jump_velocity) * 2.0 / gravity
	var collider := body.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	var foot := body.global_position
	var radius := 24.0
	if collider != null and collider.shape != null:
		var rect := collider.shape.get_rect()
		radius = rect.size.x * absf(collider.global_scale.x) * 0.5
		foot = collider.global_position - up * rect.size.y * absf(collider.global_scale.y) * 0.5
	var look_ahead := radius + 20.0
	var space := body.get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(foot + up * 12.0,
		foot + up * 12.0 + forward * look_ahead, body.collision_mask, [body.get_rid()])
	var blocked := not space.intersect_ray(query).is_empty()
	query.from = foot + forward * look_ahead + up * 16.0
	query.to = query.from - up * 64.0
	var gap := space.intersect_ray(query).is_empty()
	var higher := offset.dot(up) > 32.0 and absf(offset.x) < reach * 0.65
	return blocked or (gap and absf(offset.x) > look_ahead) or higher
