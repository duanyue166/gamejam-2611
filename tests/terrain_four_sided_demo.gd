@tool
extends Node2D

const THEMES = ["Forest", "Cave", "Old battlefield", "Altar", "Castle"]
const PATTERN = [
	"..##......#..",
	"..##...####..",
	"..######..#..",
	"###...###.#..",
	"###.#.#####..",
	"..###.###....",
	"..#######....",
]

@onready var terrain: TileMapLayer = $Terrain
@onready var camera: Camera2D = $Camera2D

func _ready() -> void:
	terrain.clear()
	for theme in range(THEMES.size()):
		var cells: Array[Vector2i] = []
		var row_offset := theme * 9
		for y in range(PATTERN.size()):
			for x in range(PATTERN[y].length()):
				if PATTERN[y][x] == "#":
					cells.append(Vector2i(x, y + row_offset))
		terrain.set_cells_terrain_connect(cells, 0, theme, false)
		var label := Label.new()
		label.text = THEMES[theme]
		label.position = Vector2(0, row_offset * 217 - 90)
		label.add_theme_font_size_override("font_size", 58)
		add_child(label)

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var movement := Vector2(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	camera.position += movement.normalized() * 1000 * delta / camera.zoom.x
	var zoom_change := float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
	var zoom_value := clampf(camera.zoom.x * exp(zoom_change * delta), 0.1, 2.0)
	camera.zoom = Vector2(zoom_value, zoom_value)
