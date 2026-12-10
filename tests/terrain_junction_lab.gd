@tool
extends Node2D

const TERRAIN = preload("res://resources/tileset/terrain.tres")
const THEMES = ["Forest", "Cave", "Old battlefield", "Altar", "Castle"]
const STEP = Vector2(214, 217)

var layer: TileMapLayer

func _ready() -> void:
    layer = TileMapLayer.new()
    layer.name = "Terrain"
    layer.tile_set = TERRAIN
    add_child(layer)
    for theme in range(5):
        _add_examples(theme)
    if not Engine.is_editor_hint():
        var camera := Camera2D.new()
        camera.position = Vector2(3400, 400)
        camera.zoom = Vector2(0.24, 0.24)
        add_child(camera)
        var overlay := CanvasLayer.new()
        add_child(overlay)
        var help := Label.new()
        help.text = "WASD / arrows: move    Q / E: zoom"
        help.position = Vector2(20, 20)
        overlay.add_child(help)

func _place_tile(x: int, y: int, source: int, column: int, theme: int) -> void:
    layer.set_cell(Vector2i(x, y + theme * 7), source, Vector2i(column, theme))

func _add_examples(t: int) -> void:
    var label := Label.new()
    label.text = THEMES[t]
    label.position = Vector2(-60, (t * 7 - 2) * STEP.y)
    label.add_theme_font_size_override("font_size", 45)
    add_child(label)
    # Both inner corners use a full collision cell and the small surface join.
    _place_tile(0, 1, 0, 2, t)
    _place_tile(1, 0, 2, 0, t)
    _place_tile(1, 1, 3, 0, t)
    _place_tile(3, 0, 2, 1, t)
    _place_tile(3, 1, 3, 1, t)
    _place_tile(4, 1, 0, 2, t)
    # Left- and right-facing slopes join ordinary horizontal surfaces.
    _place_tile(6, 0, 0, 2, t)
    _place_tile(7, 0, 2, 5, t)
    _place_tile(7, 1, 0, 5, t)
    _place_tile(8, 1, 0, 2, t)
    _place_tile(10, 1, 0, 2, t)
    _place_tile(11, 0, 0, 6, t)
    _place_tile(11, 1, 0, 5, t)
    _place_tile(12, 0, 0, 2, t)
    # Ceiling-facing slope tiles meet the vertical wall above their ends.
    _place_tile(14, 0, 2, 0, t)
    _place_tile(14, 1, 3, 2, t)
    _place_tile(15, 0, 0, 5, t)
    _place_tile(17, 0, 0, 5, t)
    _place_tile(18, 0, 2, 1, t)
    _place_tile(18, 1, 3, 3, t)
    # Existing rounded transitions connect a flat to each end of a slope.
    _place_tile(20, 1, 0, 2, t)
    _place_tile(21, 0, 2, 10, t)
    _place_tile(22, 0, 2, 11, t)
    _place_tile(21, 1, 0, 5, t)
    _place_tile(22, 1, 0, 5, t)
    _place_tile(23, 0, 0, 2, t)
    _place_tile(25, 0, 0, 2, t)
    _place_tile(26, 0, 2, 12, t)
    _place_tile(27, 0, 2, 13, t)
    _place_tile(26, 1, 0, 5, t)
    _place_tile(27, 1, 0, 5, t)
    _place_tile(28, 1, 0, 2, t)
    # Existing outward corners remain available for platform edges.
    _place_tile(30, 0, 0, 7, t)
    _place_tile(31, 0, 0, 2, t)
    _place_tile(32, 0, 0, 9, t)

func _process(delta: float) -> void:
    if Engine.is_editor_hint():
        return
    var camera := get_viewport().get_camera_2d()
    if camera:
        var movement := Vector2(
            float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
            float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
        camera.position += movement.normalized() * 1000 * delta / camera.zoom.x

    var zoom_change := float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
    if zoom_change != 0 and camera:
        var zoom_value := clampf(camera.zoom.x * exp(zoom_change * delta), 0.15, 2.0)
        camera.zoom = Vector2(zoom_value, zoom_value)
