@tool
class_name RhythmController
extends Node

signal _beat_due

const MIN_PERIOD := 0.01
const TIME_EPSILON := 0.000000001

class RhythmEntry:
	var emitter: RhythmEmitter
	var time_offset := 0.0
	var one_shot := false

class ScheduledEntry extends RhythmEntry:
	var order: int

	func _init(entry: RhythmEntry, index: int) -> void:
		emitter = entry.emitter
		time_offset = entry.time_offset
		one_shot = entry.one_shot
		order = index


## Length of each cycle in seconds.
@export_range(0.01, 60.0, 0.01, "or_greater", "suffix:s") var period := 2.0
## Stop after the first complete cycle.
@export var one_shot := false
## Begin on the first physics tick after entering the scene.
@export var auto_start := true

var _entries: Array[RhythmEntry] = []
var _schedule: Array[ScheduledEntry] = []
var _running := false
var _run_id := 0
var _cycle_period := 0.0
var _single_cycle := false
var _cycle_elapsed := 0.0
var _next_entry := 0
var _first_cycle := true


func _ready() -> void:
	set_physics_process(_running)
	if auto_start:
		start()


func _exit_tree() -> void:
	stop()


## Start at the beginning of a cycle. Repeated calls keep the current rhythm.
func start(_trigger: Variant = null) -> void:
	if Engine.is_editor_hint() or _running or not is_inside_tree() or is_queued_for_deletion():
		return
	if not is_finite(period) or period < MIN_PERIOD:
		push_warning("RhythmController %s: period must be at least %s seconds." % [get_path(), MIN_PERIOD])
		return

	_cycle_period = period
	_single_cycle = one_shot
	_cycle_elapsed = 0.0
	_next_entry = 0
	_first_cycle = true
	_build_schedule()
	_running = true
	set_physics_process(true)


## Stop scheduling beats. The next start() begins a new run.
func stop(_trigger: Variant = null) -> void:
	_running = false
	_run_id += 1
	set_physics_process(false)
	_schedule.clear()


func _physics_process(delta: float) -> void:
	var run_id := _run_id
	_cycle_elapsed += delta
	while true:
		while _next_entry < _schedule.size():
			var entry := _schedule[_next_entry]
			if entry.time_offset > _cycle_elapsed + TIME_EPSILON:
				break
			_next_entry += 1
			if entry.one_shot and not _first_cycle:
				continue
			var emitter := entry.emitter
			if not is_instance_valid(emitter) or not emitter.is_inside_tree() or emitter.is_queued_for_deletion():
				continue
			_beat_due.connect(emitter.trigger, CONNECT_ONE_SHOT)
			_beat_due.emit()
			# An action can stop or restart this controller synchronously.
			if _run_id != run_id or is_queued_for_deletion():
				return

		if _cycle_elapsed + TIME_EPSILON < _cycle_period:
			return
		if _single_cycle:
			stop()
			return
		_cycle_elapsed = maxf(0.0, _cycle_elapsed - _cycle_period)
		_next_entry = 0
		_first_cycle = false


func _build_schedule() -> void:
	for index in _entries.size():
		var entry := _entries[index]
		if not is_instance_valid(entry.emitter):
			continue
		if not is_finite(entry.time_offset) or entry.time_offset < 0.0 or entry.time_offset > _cycle_period:
			push_warning("RhythmController %s: entry %d offset must be between zero and the period." % [get_path(), index + 1])
			continue
		_schedule.append(ScheduledEntry.new(entry, index))

	_schedule.sort_custom(func(a: ScheduledEntry, b: ScheduledEntry) -> bool:
		if a.time_offset == b.time_offset:
			return a.order < b.order
		return a.time_offset < b.time_offset
	)


# Keep the node references on the controller so Godot can update them on scene edits.
func _get_property_list() -> Array[Dictionary]:
	var properties: Array[Dictionary] = [{
		"name": "entry_count",
		"type": TYPE_INT,
		"usage": PROPERTY_USAGE_DEFAULT | PROPERTY_USAGE_ARRAY,
		"class_name": "Entries,beat_,add_button_text=Add Beat",
	}]
	for index in _entries.size():
		var prefix := "beat_%d/" % index
		properties.append_array([
			{"name": prefix + "emitter", "type": TYPE_OBJECT, "hint": PROPERTY_HINT_NODE_TYPE,
				"hint_string": "RhythmEmitter"},
			{"name": prefix + "time_offset", "type": TYPE_FLOAT, "hint": PROPERTY_HINT_RANGE,
				"hint_string": "0,60,0.01,or_greater,suffix:s"},
			{"name": prefix + "one_shot", "type": TYPE_BOOL},
		])
	return properties


func _get(property: StringName) -> Variant:
	if property == &"entry_count":
		return _entries.size()
	var entry := _entry_for_property(property)
	if entry != null:
		return entry.get(property.get_slice("/", 1))
	return null


func _set(property: StringName, value: Variant) -> bool:
	if property == &"entry_count":
		var previous_count := _entries.size()
		_entries.resize(maxi(0, value))
		for index in range(previous_count, _entries.size()):
			_entries[index] = RhythmEntry.new()
		notify_property_list_changed()
		return true
	var entry := _entry_for_property(property)
	if entry != null:
		entry.set(property.get_slice("/", 1), value)
		return true
	return false


func _entry_for_property(property: StringName) -> RhythmEntry:
	if not property.begins_with("beat_"):
		return null
	var index_text := property.get_slice("/", 0).trim_prefix("beat_")
	if not index_text.is_valid_int():
		return null
	var index := index_text.to_int()
	if index < 0 or index >= _entries.size():
		return null
	return _entries[index]
