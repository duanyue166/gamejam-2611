@tool
class_name PhaseContainer
extends Node2D

## Emitted after a phase enters the tree. The index is zero-based.
signal phase_changed(index: int, phase: RoomPhase)
## Emitted when the last phase finishes. That phase stays in the room.
signal completed

const PhaseSmoke := preload("res://effects/phase_smoke_transition.gd")

## Packed scenes with RoomPhase roots, in play order.
@export var phases: Array[PackedScene] = []:
	set(value):
		phases = value
		if Engine.is_editor_hint():
			if preview_phase > phases.size():
				preview_phase = 0
			notify_property_list_changed()
			_queue_preview_update()

## Select a phase to display in the 2D editor for the current session.
@export var preview_phase := 0:
	set(value):
		preview_phase = value
		_queue_preview_update()

var _active_index := -1
var _active_phase: RoomPhase
var _smoke: PhaseSmoke
var _preview: RoomPhase
var _preview_update_pending := false


func _ready() -> void:
	if Engine.is_editor_hint():
		_queue_preview_update()
	else:
		_advance_phase()


func _advance_phase() -> void:
	_mount_phase(_active_index + 1)


func get_active_phase() -> RoomPhase:
	return _active_phase


func restart_current_phase() -> void:
	if _active_index >= 0:
		_clear_smoke()
		_mount_phase(_active_index)


func _on_phase_finished(phase: RoomPhase) -> void:
	if not is_instance_valid(phase) or phase != _active_phase:
		return
	_clear_smoke()
	if is_instance_valid(phase.smoke_area):
		var smoke := PhaseSmoke.new()
		add_child(smoke, false, Node.INTERNAL_MODE_BACK)
		if smoke.play(phase.smoke_area, _advance_phase):
			_smoke = smoke
			return
		smoke.queue_free()
	_advance_phase()


func _clear_smoke() -> void:
	if is_instance_valid(_smoke):
		_smoke.cancel()
	_smoke = null


func _mount_phase(index: int) -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if index >= phases.size():
		if _active_index >= 0:
			completed.emit()
		return

	var phase := _instantiate_phase(index)
	if phase == null:
		return
	if is_instance_valid(_active_phase):
		remove_child(_active_phase)
		_active_phase.queue_free()
	_active_index = index
	_active_phase = phase
	# A mechanism can finish during a physics callback.
	phase.phase_finished.connect(_on_phase_finished.bind(phase), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	add_child(phase)
	phase_changed.emit(index, phase)


func _instantiate_phase(index: int) -> RoomPhase:
	var scene := phases[index]
	if scene != null and scene.can_instantiate():
		var instance := scene.instantiate()
		if instance is RoomPhase:
			return instance
		if instance != null:
			instance.free()
	push_warning("PhaseContainer %s: phase %d needs a PackedScene with a RoomPhase root." % [get_path(), index + 1])
	return null


func _validate_property(property: Dictionary) -> void:
	if property.name != &"preview_phase":
		return
	if not Engine.is_editor_hint():
		property.usage = PROPERTY_USAGE_NONE
		return
	property.usage &= ~PROPERTY_USAGE_STORAGE
	var options := PackedStringArray(["None"])
	for index in phases.size():
		var scene := phases[index]
		var label := "Empty"
		if scene != null and scene.can_instantiate():
			label = str(scene.get_state().get_node_name(0))
			if scene.resource_path.begins_with("res://") and not "::" in scene.resource_path:
				label = scene.resource_path.get_file().get_basename()
		# The Inspector's enum hint uses commas and colons as separators.
		options.append("%d. %s" % [index + 1, label.replace(",", " ").replace(":", " ")])
	property.hint = PROPERTY_HINT_ENUM
	property.hint_string = ",".join(options)


func _queue_preview_update() -> void:
	if Engine.is_editor_hint() and is_inside_tree() and not _preview_update_pending:
		_preview_update_pending = true
		_refresh_preview.call_deferred()


func _refresh_preview() -> void:
	_preview_update_pending = false
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if is_instance_valid(_preview):
		remove_child(_preview)
		_preview.queue_free()
		_preview = null
	if preview_phase > 0 and preview_phase <= phases.size():
		_preview = _instantiate_phase(preview_phase - 1)
		if _preview != null:
			_preview.process_mode = Node.PROCESS_MODE_DISABLED
			# Keep the preview out of the editable scene tree and the saved scene.
			add_child(_preview, false, Node.INTERNAL_MODE_BACK)
