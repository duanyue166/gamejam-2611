extends RefCounted
## Saves camera edits to disk before applying them to the running game.

const TRIGGER_SCRIPT := preload("res://camera/camera_event_trigger.gd")
const LAYER_PATH := ^"CameraEvents"
const EDIT_LOCK := &"_edit_lock_"
const DRAWN_BOUNDARY_NAME := &"CameraEventDrawnBoundary"
const NODE_REFERENCES := [&"boundary", &"fixed_point", &"follow_target"]

static var _edited_scenes: Dictionary[String, bool] = {}


static func instantiate_scene(scene: PackedScene) -> Node:
	if _edited_scenes.has(scene.resource_path):
		# A cache replacement could overwrite subresources still being used by the running stage.
		scene = ResourceLoader.load(scene.resource_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	return scene.instantiate() if scene != null else null


static func can_save(stage: StageTemplate) -> bool:
	return OS.has_feature("editor") and is_instance_valid(stage) and stage.scene_file_path.begins_with("res://") \
		and stage.scene_file_path.get_extension() == "tscn" and FileAccess.file_exists(stage.scene_file_path)


static func save_default_profile_property(property: StringName, value: Variant) -> Error:
	if not OS.has_feature("editor"):
		return ERR_UNAVAILABLE
	var profile: CameraProfile = CameraController.DEFAULT_PROFILE
	var path := profile.resource_path
	if not FileAccess.file_exists(path):
		return ERR_FILE_CANT_READ
	var source_hash := FileAccess.get_sha256(path)
	var copy := ResourceLoader.load(path, "Resource", ResourceLoader.CACHE_MODE_IGNORE) as CameraProfile
	if copy == null:
		return ERR_FILE_CANT_READ
	copy.set(property, value)
	var error := _replace_resource_file(copy, path, source_hash)
	if error == OK:
		profile.apply_overrides(copy, CameraProfile.Override.MOVEMENT | CameraProfile.Override.FRAMING
			| CameraProfile.Override.ZOOM | CameraProfile.Override.TRANSITION)
		profile.emit_changed()
	return error


static func apply_saved_overrides(stage: StageTemplate) -> void:
	# Instanced rooms can have camera edits of their own. Apply their settings before the outer stage's.
	var rooms := stage.find_children("*", "Node2D", true, false)
	rooms.reverse()
	for room in rooms:
		if is_instance_valid(room) and room is StageTemplate:
			_apply_scene_overrides(room)
	_apply_scene_overrides(stage)


static func _apply_scene_overrides(stage: StageTemplate) -> void:
	var pending: Array[CameraEventTrigger] = []
	for path in stage.camera_event_overrides:
		var trigger := stage.get_node_or_null(path) as CameraEventTrigger
		if trigger == null:
			continue
		var changes := stage.camera_event_overrides[path]
		if changes.has(&"deleted"):
			pending.append(trigger)
		else:
			_apply_properties(stage, trigger, changes)
	for trigger in pending:
		if is_instance_valid(trigger):
			trigger.free()


static func save_edit(stage: StageTemplate, path: NodePath, changes: Dictionary) -> Error:
	if not can_save(stage):
		return ERR_UNAVAILABLE
	var scene_path := stage.scene_file_path
	var source_hash := FileAccess.get_sha256(scene_path)
	var source := ResourceLoader.load(scene_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if source == null:
		return ERR_FILE_CANT_READ
	var instance := source.instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
	var copy := instance as StageTemplate
	if copy == null:
		if instance != null:
			instance.free()
		return ERR_INVALID_DATA
	var error := _edit_copy(copy, source.get_state(), path, changes)
	var packed := PackedScene.new()
	if error == OK:
		error = packed.pack(copy)
	copy.free()
	if error != OK:
		return error
	error = _replace_resource_file(packed, scene_path, source_hash)
	if error == OK:
		_edited_scenes[scene_path] = true
	return error


static func _replace_resource_file(resource: Resource, path: String, source_hash: String) -> Error:
	var temporary := "%s.camera-edit-%d-%d.%s" % [
		path.get_basename(), OS.get_process_id(), Time.get_ticks_usec(), path.get_extension(),
	]
	var error := ResourceSaver.save(resource, temporary)
	var uid := ResourceLoader.get_resource_uid(path)
	if error == OK and uid != ResourceUID.INVALID_ID:
		error = ResourceSaver.set_uid(temporary, uid)
	if error == OK and FileAccess.get_sha256(path) != source_hash:
		error = ERR_BUSY
	if error == OK:
		error = DirAccess.rename_absolute(temporary, path)
	if error != OK and FileAccess.file_exists(temporary):
		DirAccess.remove_absolute(temporary)
	return error


static func apply_live_edit(stage: StageTemplate, path: NodePath, changes: Dictionary) -> CameraEventTrigger:
	var trigger := stage.get_node_or_null(path) as CameraEventTrigger
	if changes.has(&"add"):
		trigger = _add_trigger(stage, path)
	if changes.has(&"deleted"):
		trigger.get_parent().remove_child(trigger)
		trigger.queue_free()
		return null
	_apply_properties(stage, trigger, changes)
	return trigger


static func _edit_copy(stage: StageTemplate, state: SceneState, path: NodePath, changes: Dictionary) -> Error:
	var trigger := stage.get_node_or_null(path) as CameraEventTrigger
	if changes.has(&"add"):
		if stage.has_node(path):
			return ERR_ALREADY_EXISTS
		trigger = _add_trigger(stage, path)
		if trigger == null:
			return ERR_INVALID_DATA
		_apply_properties(stage, trigger, changes)
		return OK
	if trigger == null:
		return ERR_DOES_NOT_EXIST
	for index in state.get_node_count():
		# Nodes declared by this scene can be changed or removed directly.
		if String(state.get_node_path(index)).trim_prefix("./") != String(path):
			continue
		if state.get_node_type(index).is_empty() or state.get_node_instance(index) != null:
			continue
		if changes.has(&"deleted"):
			trigger.free()
		else:
			_apply_properties(stage, trigger, changes)
		return OK
	# An instanced room keeps its own scene. Store changes to its trigger on this stage.
	var overrides := stage.camera_event_overrides.get(path, {}).duplicate() as Dictionary
	if changes.has(&"deleted"):
		overrides.clear()
	else:
		if changes.has(&"fixed_point"):
			overrides.erase(&"point_position")
		elif changes.has(&"point_position"):
			overrides.erase(&"fixed_point")
		if changes.has(&"drawn_boundary"):
			overrides.erase(&"boundary")
	overrides.merge(changes, true)
	stage.camera_event_overrides[path] = overrides
	return OK


static func _add_trigger(stage: StageTemplate, path: NodePath) -> CameraEventTrigger:
	var layer := stage.get_node_or_null(LAYER_PATH)
	if layer == null:
		layer = Node2D.new()
		layer.name = LAYER_PATH.get_name(0)
		stage.add_child(layer)
		layer.owner = stage
	if not layer is Node2D:
		return null
	layer.set_meta(&"_edit_group_", true)
	layer.set_meta(EDIT_LOCK, true)
	var area: Node2D = Area2D.new()
	area.name = path.get_name(path.get_name_count() - 1)
	area.monitoring = false
	area.monitorable = false
	area.collision_layer = 0
	area.collision_mask = 0
	area.set_script(TRIGGER_SCRIPT)
	area.set_meta(EDIT_LOCK, true)
	layer.add_child(area)
	area.owner = stage
	var collision := CollisionShape2D.new()
	collision.name = &"CameraEventShape"
	collision.disabled = true
	collision.set_meta(EDIT_LOCK, true)
	area.add_child(collision)
	collision.owner = stage
	return area as CameraEventTrigger


static func _apply_properties(stage: StageTemplate, trigger: CameraEventTrigger, changes: Dictionary) -> void:
	if changes.has(&"drawn_boundary"):
		_set_drawn_boundary(stage, trigger, changes[&"drawn_boundary"])
	for property in changes:
		var value: Variant = changes[property]
		if property in NODE_REFERENCES:
			value = stage.get_node_or_null(value) if not value.is_empty() else null
		elif property in [&"add", &"drawn_boundary"]:
			continue
		elif property == &"point_position":
			var point := trigger.get_node_or_null(^"CameraEventFixedPoint") as Marker2D
			if point == null:
				point = Marker2D.new()
				point.name = &"CameraEventFixedPoint"
				point.set_meta(EDIT_LOCK, true)
				trigger.add_child(point)
				point.owner = stage
			point.position = value
			trigger.fixed_point = point
			continue
		trigger.set(property, value)


static func _set_drawn_boundary(stage: StageTemplate, trigger: CameraEventTrigger, drawing: Dictionary) -> void:
	var boundary := trigger.get_node_or_null(NodePath(DRAWN_BOUNDARY_NAME)) as CameraBoundary
	if boundary == null:
		boundary = CameraBoundary.new()
		boundary.name = DRAWN_BOUNDARY_NAME
		boundary.set_meta(EDIT_LOCK, true)
		trigger.add_child(boundary, true)
		boundary.owner = stage
	boundary.transform = drawing[&"transform"]
	boundary.bounds = Rect2(Vector2.ZERO, drawing[&"size"])
	trigger.boundary = boundary
