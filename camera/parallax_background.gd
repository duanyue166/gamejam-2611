extends CanvasLayer

var _camera: CameraController
var _paused := false
var _parallax_states: Dictionary[Parallax2D, Dictionary] = {}
var _unpaused_transform: Transform2D
var _unpaused_follow_viewport: bool
var _unpaused_follow_scale: float


func _ready() -> void:
	_camera = get_viewport().get_camera_2d() as CameraController
	if _camera != null:
		_camera.background_pause_changed.connect(_on_background_pause_changed)
		_on_background_pause_changed(_camera.is_background_paused())


func _exit_tree() -> void:
	if is_instance_valid(_camera):
		_camera.background_pause_changed.disconnect(_on_background_pause_changed)
	_camera = null
	if _paused:
		_restore_parallax()
		_paused = false
	request_ready()


func _on_background_pause_changed(paused: bool) -> void:
	if _paused == paused:
		return
	_paused = paused
	if _paused:
		for layer: Parallax2D in find_children("*", "Parallax2D", true, false):
			_parallax_states[layer] = {"ignore_camera_scroll": layer.ignore_camera_scroll, "autoscroll": layer.autoscroll}
			layer.ignore_camera_scroll = true
			layer.autoscroll = Vector2.ZERO
		_unpaused_transform = transform
		_unpaused_follow_viewport = follow_viewport_enabled
		_unpaused_follow_scale = follow_viewport_scale
		# Keep the current composition when switching the background to world coordinates.
		transform = get_viewport().get_canvas_transform().affine_inverse() * get_final_transform()
		follow_viewport_scale = 1.0
		follow_viewport_enabled = true
	else:
		_restore_parallax()


func _restore_parallax() -> void:
	follow_viewport_enabled = _unpaused_follow_viewport
	follow_viewport_scale = _unpaused_follow_scale
	transform = _unpaused_transform
	for layer in _parallax_states:
		if is_instance_valid(layer):
			var state := _parallax_states[layer]
			layer.ignore_camera_scroll = state.ignore_camera_scroll
			layer.autoscroll = state.autoscroll
	_parallax_states.clear()
