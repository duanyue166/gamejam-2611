extends Node

# Stable object IDs map to serializable state. Scenes use their authored defaults
# when no entry exists for an object.
var _objects: Dictionary = {}


func reset() -> void:
	_objects.clear()


func get_object_state(object_id: String) -> Dictionary:
	var state: Dictionary = _objects.get(object_id, {})
	return state.duplicate(true)


func set_object_state(object_id: String, state: Dictionary) -> void:
	if object_id.is_empty():
		return
	if state.is_empty():
		_objects.erase(object_id)
	else:
		_objects[object_id] = state.duplicate(true)


func capture_snapshot() -> Dictionary:
	return _objects.duplicate(true)


## Load a snapshot before mounting the first stage of a session.
func restore_snapshot(snapshot: Dictionary) -> void:
	_objects = snapshot.duplicate(true)
