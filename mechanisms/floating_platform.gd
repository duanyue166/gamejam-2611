@tool
extends StaticBody2D

const PlatformSurface := preload("res://mechanisms/platform_surface.gd")
const PLATFORM_TILESET := preload("res://resources/tileset/floating_platforms.tres")
const PLATFORM_SHADER := preload("res://mechanisms/floating_platform.gdshader")
const WALK_SURFACE_Y := [28.0, 26.0, 25.0, 26.0, 27.0]
const DEFAULT_ART_BOUNDS := Rect2(-96, -12, 192, 24)

enum AnimationMode { IDLE, CRUMBLE, COUNTDOWN }

## The original appearance keeps any visuals already authored on this instance.
@export_enum("原有外观:-1", "森林:0", "洞穴:1", "旧战场:2", "祭坛:3", "王宫:4")
var platform_material: int = -1:
	set(value):
		platform_material = value
		_refresh_artwork()
## Pick an end, a middle segment, or a standalone block from the selected material.
@export_enum("左端", "中段", "右端", "单块") var platform_piece: int = 3:
	set(value):
		platform_piece = value
		_refresh_artwork()

var _artwork: Sprite2D
var _artwork_material: ShaderMaterial
var _artwork_bounds: Rect2
var _breakup: Tween


func _ready() -> void:
	var atlas := PLATFORM_TILESET.get_source(0) as TileSetAtlasSource
	_artwork_material = ShaderMaterial.new()
	_artwork_material.shader = PLATFORM_SHADER
	_artwork_material.set_shader_parameter(&"platform_atlas", atlas.texture)
	_artwork = Sprite2D.new()
	_artwork.name = &"FloatingPlatformArtwork"
	_artwork.centered = false
	_artwork.region_enabled = true
	_artwork.texture = atlas.texture
	_artwork.material = _artwork_material
	var visual := get_node_or_null("Visual") as Node2D
	if visual == null:
		visual = self
	visual.add_child(_artwork, false, Node.INTERNAL_MODE_FRONT)
	_refresh_artwork()


func _notification(what: int) -> void:
	# Collision nodes do not emit item_rect_changed when resized or moved.
	if what == NOTIFICATION_INTERNAL_PROCESS:
		_fit_artwork_to_collision()


func _refresh_artwork() -> void:
	if not is_instance_valid(_artwork):
		return
	var atlas := PLATFORM_TILESET.get_source(0) as TileSetAtlasSource
	var tile := Vector2i(platform_piece, platform_material)
	_artwork.visible = atlas.has_tile(tile)
	set_process_internal(_artwork.visible)
	_on_platform_artwork_changed(_artwork.visible)
	for child in get_children(true):
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.queue_redraw()
	if not _artwork.visible:
		return
	var region := Rect2(atlas.get_tile_texture_region(tile))
	var atlas_size := atlas.texture.get_size()
	_artwork.region_rect = region
	_artwork_material.set_shader_parameter(&"art_size", region.size)
	_artwork_material.set_shader_parameter(&"walk_surface_y", WALK_SURFACE_Y[platform_material])
	_artwork_material.set_shader_parameter(&"atlas_region", Vector4(
		region.position.x / atlas_size.x, region.position.y / atlas_size.y,
		region.size.x / atlas_size.x, region.size.y / atlas_size.y
	))
	_artwork_bounds = Rect2()
	_fit_artwork_to_collision()


func _fit_artwork_to_collision() -> void:
	if not _has_platform_artwork():
		return
	var bounds := Rect2()
	for child in get_children(true):
		var rect := PlatformSurface.get_collision_rect(child, true)
		if rect.has_area():
			var local_rect: Rect2 = child.transform * rect
			bounds = bounds.merge(local_rect) if bounds.has_area() else local_rect
	if not bounds.has_area():
		bounds = DEFAULT_ART_BOUNDS
	if bounds.is_equal_approx(_artwork_bounds):
		return
	_artwork_bounds = bounds
	var atlas := PLATFORM_TILESET.get_source(0) as TileSetAtlasSource
	var tile := Vector2i(platform_piece, platform_material)
	var tile_data := atlas.get_tile_data(tile, 0)
	var edge := tile_data.get_collision_polygon_points(0, 0)
	var tile_bounds := Rect2(edge[0], Vector2.ZERO)
	for point in edge:
		tile_bounds = tile_bounds.expand(point)
	var width := tile_bounds.size.x
	var left := _artwork.region_rect.size.x * 0.5 + tile_bounds.position.x - tile_data.texture_origin.x
	var art_scale := bounds.size.x / width
	_artwork.scale = Vector2.ONE * art_scale
	_artwork.position = bounds.position - Vector2(left, WALK_SURFACE_Y[platform_material]) * art_scale


func _on_platform_artwork_changed(_enabled: bool) -> void:
	pass


func _has_platform_artwork() -> bool:
	return is_instance_valid(_artwork) and _artwork.visible


func _set_artwork_mode(mode: AnimationMode) -> void:
	_artwork_material.set_shader_parameter(&"animation_mode", mode)


func _set_artwork_progress(progress: float) -> void:
	_artwork_material.set_shader_parameter(&"progress", progress)


func _set_breakup(progress: float) -> void:
	_artwork_material.set_shader_parameter(&"breakup", progress)


func _break_artwork(duration: float) -> Tween:
	_set_artwork_progress(1.0)
	_breakup = create_tween()
	_breakup.tween_method(_set_breakup, 0.0, 1.0, duration)
	return _breakup


func _reset_artwork_animation() -> void:
	if _breakup != null:
		_breakup.kill()
		_breakup = null
	_set_breakup(0.0)
	_set_artwork_progress(0.0)
