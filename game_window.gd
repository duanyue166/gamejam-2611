extends SubViewportContainer

const MAIN_SCENE_PATH := "res://main.tscn"
# Compile the shared dialogue resource script before the worker loads its instances.
const DIALOGUE_CHARACTER_SCRIPT := preload("res://resources/dialogue/dialogue_character.gd")
const FADE_IN_SECONDS := 0.2
const ZOOM_SECONDS := 3.0
const FADE_OUT_SECONDS := 0.5
const ARTWORK_INITIAL_SCALE := Vector2(0.94, 0.94)
const ARTWORK_FINAL_SCALE := Vector2(1.06, 1.06)

@onready var _game_viewport: SubViewport = $GameViewport
@onready var _startup: CanvasLayer = $Startup
@onready var _composite: CanvasGroup = $Startup/Composite
@onready var _background: ColorRect = $Startup/Composite/Background
@onready var _artwork: TextureRect = $Startup/Composite/Background/Artwork

var _startup_ticks: int
var _fade_out_ticks := -1


func _ready() -> void:
	set_process(false)
	get_viewport().size_changed.connect(_resize_startup)
	_resize_startup()
	if DisplayServer.get_name() == "headless":
		_start_animation()
	else:
		RenderingServer.frame_post_draw.connect(_start_animation, CONNECT_ONE_SHOT)

	var main_scene := await _load_main_scene()
	if main_scene == null:
		push_error("Could not load startup scene: %s" % MAIN_SCENE_PATH)
		get_tree().quit(1)
		return

	# Even a cached load leaves enough time for the artwork to finish appearing.
	while not is_equal_approx(_artwork.self_modulate.a, 1.0):
		await get_tree().process_frame
	_game_viewport.add_child(main_scene.instantiate())
	_fade_out_ticks = Time.get_ticks_usec()


func _start_animation() -> void:
	_startup_ticks = Time.get_ticks_usec()
	set_process(true)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var elapsed := (now - _startup_ticks) / 1_000_000.0
	_artwork.self_modulate.a = minf(elapsed / FADE_IN_SECONDS, 1.0)
	_artwork.scale = ARTWORK_INITIAL_SCALE.lerp(ARTWORK_FINAL_SCALE, smoothstep(0.0, ZOOM_SECONDS, elapsed))
	if _fade_out_ticks < 0:
		return

	var fade_elapsed := (now - _fade_out_ticks) / 1_000_000.0
	_composite.self_modulate.a = maxf(1.0 - fade_elapsed / FADE_OUT_SECONDS, 0.0)
	if fade_elapsed < FADE_OUT_SECONDS:
		return
	set_process(false)
	get_viewport().size_changed.disconnect(_resize_startup)
	_startup.queue_free()
	_game_viewport.gui_disable_input = false


func _resize_startup() -> void:
	_background.size = get_viewport_rect().size


func _load_main_scene() -> PackedScene:
	if ResourceLoader.load_threaded_request(MAIN_SCENE_PATH, "PackedScene") != OK:
		return null
	var status := ResourceLoader.load_threaded_get_status(MAIN_SCENE_PATH)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		status = ResourceLoader.load_threaded_get_status(MAIN_SCENE_PATH)
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		return null
	return ResourceLoader.load_threaded_get(MAIN_SCENE_PATH) as PackedScene
