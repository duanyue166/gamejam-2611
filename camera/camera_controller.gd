class_name CameraController
extends Camera2D

signal background_pause_changed(paused: bool)

const DEFAULT_PROFILE := preload("res://camera/default_camera_profile.tres")
const MIN_ZOOM := Vector2(0.001, 0.001)

@export var follow_target: Node2D:
	set(value):
		follow_target = value
		if _view != null:
			_refresh_view()

var draw_debug_overlay := false:
	set(value):
		draw_debug_overlay = value
		queue_redraw()

var _subject: Node2D
var _triggers: Array[CameraEventTrigger] = []
var _active_triggers: Array[CameraEventTrigger] = []
var _event_overrides: Dictionary[Node, CameraEventTrigger] = {}
var _background_pause_owners: Dictionary[Node, bool] = {}
var _base_profile: CameraProfile = DEFAULT_PROFILE
var _base_bounds: Rect2
var _base_fixed_point: Node2D

var _view: CameraProfile
var _target: Node2D
var _fixed_point: Node2D
var _dead_zone: Rect2
var _bounds: Rect2
var _destination_bounds: Rect2
var _start_bounds: Rect2
var _start_center: Vector2
var _start_zoom: Vector2
var _goal: Vector2
var _elapsed: float
var _position_transition: bool


func _ready() -> void:
	# Sample the target after normal physics movement.
	process_physics_priority = 20
	limit_enabled = false
	z_index = 20
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	DEFAULT_PROFILE.changed.connect(_on_default_profile_changed)
	snap_to_target()


func configure_stage(subject: Node2D, triggers: Array[CameraEventTrigger], profile: CameraProfile,
		bounds: Rect2, fixed_point: Node2D) -> void:
	clear_stage()
	_subject = subject
	_triggers.assign(triggers)
	_base_profile = profile if profile != null else DEFAULT_PROFILE
	_base_bounds = bounds.abs()
	_base_fixed_point = fixed_point


func clear_stage() -> void:
	_subject = null
	_triggers.clear()
	_active_triggers.clear()
	_event_overrides.clear()
	if is_background_paused():
		_background_pause_owners.clear()
		_resume_background()
	_view = null
	_target = null
	_fixed_point = null
	_base_profile = DEFAULT_PROFILE
	_base_bounds = Rect2()
	_base_fixed_point = null
	draw_debug_overlay = false


func refresh_stage_triggers(triggers: Array[CameraEventTrigger]) -> void:
	_triggers.assign(triggers)
	snap_to_target()


## Each sequence owns one override. Removing it re-evaluates the current scene zones.
func set_event_override(source: Node, event: CameraEventTrigger) -> void:
	_event_overrides[source] = event
	_update_active_triggers()
	_refresh_view()


func clear_event_override(source: Node) -> void:
	if _event_overrides.erase(source):
		_update_active_triggers()
		_refresh_view()


func is_background_paused() -> bool:
	return not _background_pause_owners.is_empty()


func set_background_paused(source: Node, paused: bool) -> void:
	var was_paused := is_background_paused()
	if paused:
		_background_pause_owners[source] = true
	elif not _background_pause_owners.erase(source):
		return
	if not was_paused:
		background_pause_changed.emit(true)
	elif not is_background_paused():
		_resume_background()


func _resume_background() -> void:
	background_pause_changed.emit(false)
	if is_inside_tree():
		force_update_scroll()


## Set the base camera instruction for this stage. Active zones can override its fields.
func set_base_view(profile: CameraProfile, bounds := Rect2(), fixed_point: Node2D = null) -> void:
	_base_profile = profile if profile != null else DEFAULT_PROFILE
	_base_bounds = bounds.abs()
	_base_fixed_point = fixed_point
	_update_active_triggers()
	_refresh_view()
	_advance_camera(0.0)


## Re-evaluate zones at the destination, even when physics is paused during a stage change.
func snap_to_target() -> void:
	_update_active_triggers()
	_refresh_view(true)
	_advance_camera(0.0)
	reset_physics_interpolation()


func get_view_bounds() -> Rect2:
	var size := get_viewport_rect().size / zoom
	return Rect2(global_position - size * 0.5, size)


func _physics_process(delta: float) -> void:
	if _update_active_triggers() or (not is_instance_valid(_target) and _target != null):
		_refresh_view()
	if _view != null:
		_advance_camera(delta)


func _update_active_triggers() -> bool:
	var contained: Array[CameraEventTrigger] = []
	if is_instance_valid(_subject):
		for trigger in _triggers:
			if is_instance_valid(trigger) and trigger.is_inside_tree() and trigger.contains_point(_subject.global_position):
				contained.append(trigger)
	for source in _event_overrides.keys():
		var event := _event_overrides[source]
		if not is_instance_valid(source) or not is_instance_valid(event) or not event.is_inside_tree():
			_event_overrides.erase(source)
		elif not contained.has(event):
			contained.append(event)
	# Keep zones already occupied in their original entry order.
	var active: Array[CameraEventTrigger] = []
	for trigger in _active_triggers:
		if contained.has(trigger):
			active.append(trigger)
			contained.erase(trigger)
	active.append_array(contained)
	if active == _active_triggers:
		return false
	_active_triggers = active
	return true


func _refresh_view(snap := false) -> void:
	var profile := _base_profile.duplicate() as CameraProfile
	var bounds := _base_bounds
	var fixed_point := _base_fixed_point
	var default_target := follow_target if is_instance_valid(follow_target) else null
	var target := default_target
	var ordered := _active_triggers.duplicate()
	# Array.sort_custom is unstable. Break ties using the original entry order.
	ordered.sort_custom(func(a: CameraEventTrigger, b: CameraEventTrigger) -> bool:
		if a.priority == b.priority:
			return _active_triggers.find(a) < _active_triggers.find(b)
		return a.priority < b.priority
	)
	for trigger in ordered:
		var flags: int = trigger.overrides
		if trigger.profile != null:
			profile.apply_overrides(trigger.profile, flags)
		if flags & CameraProfile.Override.MOVEMENT:
			fixed_point = trigger.fixed_point
		if flags & CameraProfile.Override.BOUNDARY:
			bounds = trigger.boundary.get_world_bounds() if is_instance_valid(trigger.boundary) else Rect2()
		if flags & CameraProfile.Override.FOLLOW_TARGET:
			target = trigger.follow_target if is_instance_valid(trigger.follow_target) else default_target
	profile.zoom = profile.zoom.max(MIN_ZOOM)
	var zone := profile.get_dead_zone()
	var reframed := (_view == null or _view.follow_mode != profile.follow_mode or _dead_zone != zone
		or _view.target_offset != profile.target_offset or _target != target or _fixed_point != fixed_point)
	var changed := (reframed or _destination_bounds != bounds or _view.zoom != profile.zoom
		or _view.follow_speed != profile.follow_speed or _view.position_duration != profile.position_duration
		or _view.zoom_duration != profile.zoom_duration)
	if not snap and not changed:
		return

	_start_center = global_position
	_start_zoom = zoom
	_start_bounds = _bounds
	if not _start_bounds.has_area() and bounds.has_area():
		_start_bounds = bounds.merge(get_view_bounds())
	_destination_bounds = bounds
	if profile.follow_mode == CameraProfile.FollowMode.FIXED:
		if is_instance_valid(fixed_point):
			_goal = fixed_point.global_position
		elif _view == null and is_instance_valid(_subject):
			_goal = _subject.global_position
		elif _view == null or _view.follow_mode != profile.follow_mode or _fixed_point != fixed_point:
			_goal = global_position
	else:
		if not _position_transition or reframed or snap:
			_goal = global_position
		if (snap or reframed) and is_instance_valid(target):
			var final_zoom := _fit_zoom(profile.zoom, bounds)
			var final_size := get_viewport_rect().size / final_zoom
			_goal = target.global_position + profile.target_offset - (zone.get_center() - Vector2(0.5, 0.5)) * final_size
	_view = profile
	_target = target
	_fixed_point = fixed_point
	_dead_zone = zone
	_elapsed = maxf(profile.position_duration, profile.zoom_duration) if snap else 0.0
	_position_transition = true


func _advance_camera(delta: float) -> void:
	_elapsed += delta
	var position_weight := _transition_weight(_view.position_duration)
	var zoom_weight := _transition_weight(_view.zoom_duration)
	var viewport_size := get_viewport_rect().size
	if _position_transition and _view.follow_mode != CameraProfile.FollowMode.FIXED:
		var final_size := viewport_size / _fit_zoom(_view.zoom, _destination_bounds)
		_goal = _follow_center(_goal, final_size)
	_bounds = _destination_bounds
	if _start_bounds.has_area() and position_weight < 1.0:
		if not _bounds.has_area():
			# Release a limit by expanding it to contain the unrestricted destination view.
			var desired_size := viewport_size / _view.zoom
			_bounds = _start_bounds.merge(Rect2(_goal - desired_size * 0.5, desired_size))
		_bounds = Rect2(_start_bounds.position.lerp(_bounds.position, position_weight),
			_start_bounds.size.lerp(_bounds.size, position_weight))
	zoom = _fit_zoom(_start_zoom.lerp(_view.zoom, zoom_weight), _bounds)
	var visible_size := viewport_size / zoom
	var center := _goal
	if _position_transition:
		center = _start_center.lerp(_goal, position_weight)
		_position_transition = position_weight < 1.0
	elif _view.follow_mode != CameraProfile.FollowMode.FIXED:
		var weight := 1.0
		if _view.follow_speed > 0.0:
			weight = 1.0 - exp(-_view.follow_speed * delta)
		_goal = _follow_center(global_position, visible_size)
		center = global_position.lerp(_goal, weight)
	global_position = _confine_center(center, visible_size)
	force_update_scroll()
	if draw_debug_overlay:
		queue_redraw()


func _follow_center(center: Vector2, visible_size: Vector2) -> Vector2:
	if not is_instance_valid(_target):
		return center
	var zone := _get_follow_zone(center, visible_size)
	var point := _target.global_position
	return center + (point - point.clamp(zone.position, zone.end))


func _get_follow_zone(center: Vector2, visible_size: Vector2) -> Rect2:
	# Express the zone in the tracked node's coordinates, including the framing offset.
	var origin := center + (_dead_zone.position - Vector2(0.5, 0.5)) * visible_size - _view.target_offset
	return Rect2(origin, _dead_zone.size * visible_size)


func _confine_center(center: Vector2, visible_size: Vector2) -> Vector2:
	if not _bounds.has_area():
		return center
	var half_size := visible_size * 0.5
	var midpoint := _bounds.get_center()
	return center.clamp((_bounds.position + half_size).min(midpoint), (_bounds.end - half_size).max(midpoint))


func _fit_zoom(requested: Vector2, bounds: Rect2) -> Vector2:
	if not bounds.has_area():
		return requested
	var fit := get_viewport_rect().size / (bounds.size * requested)
	return requested * maxf(1.0, maxf(fit.x, fit.y))


func _transition_weight(duration: float) -> float:
	if duration <= 0.0:
		return 1.0
	return smoothstep(0.0, duration, _elapsed)


func _on_viewport_size_changed() -> void:
	if _view != null:
		_advance_camera(0.0)


func _on_default_profile_changed() -> void:
	if _base_profile == DEFAULT_PROFILE or _active_triggers.any(
			func(trigger: CameraEventTrigger) -> bool:
				return is_instance_valid(trigger) and trigger.profile == DEFAULT_PROFILE
	):
		snap_to_target()


func _draw() -> void:
	if not draw_debug_overlay or _view == null:
		return
	var size := get_viewport_rect().size / zoom
	var display_camera := get_viewport().get_camera_2d()
	var display_zoom := display_camera.zoom if display_camera != null else zoom
	var width := 2.0 / minf(display_zoom.x, display_zoom.y)
	var view := Rect2(-size * 0.5, size)
	draw_rect(view.grow(-width), Color(0.35, 1.0, 0.55, 0.6), false, width)
	if _bounds.has_area():
		draw_rect(Rect2(to_local(_bounds.position), _bounds.size).grow(-width * 3.0), Color(0.25, 0.65, 1.0), false, width)
	if _view.follow_mode != CameraProfile.FollowMode.FIXED:
		var zone := _get_follow_zone(Vector2.ZERO, size)
		if zone.has_area():
			draw_rect(zone, Color.YELLOW, false, width)
		elif zone.size != Vector2.ZERO:
			draw_line(zone.position, zone.end, Color.YELLOW, width)
		else:
			draw_circle(zone.position, width * 2.0, Color.YELLOW, false, width)
	if is_instance_valid(_target):
		draw_circle(to_local(_target.global_position), width * 3.0, Color.TOMATO, false, width)
	var goal := to_local(_confine_center(_goal, size))
	var arm := width * 4.0
	draw_line(goal - Vector2(arm, 0), goal + Vector2(arm, 0), Color.CYAN, width)
	draw_line(goal - Vector2(0, arm), goal + Vector2(0, arm), Color.CYAN, width)
