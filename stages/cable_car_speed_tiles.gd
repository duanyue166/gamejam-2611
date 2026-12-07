extends TileMapLayer

const SPEED_MARKER_ATLAS := "缆车速度"


# Keep the speed stamps visible for painting and hide them during gameplay.
func _use_tile_data_runtime_update(coords: Vector2i) -> bool:
	var source_id := get_cell_source_id(coords)
	return tile_set.has_source(source_id) and tile_set.get_source(source_id).resource_name == SPEED_MARKER_ATLAS


func _tile_data_runtime_update(_coords: Vector2i, tile_data: TileData) -> void:
	tile_data.modulate.a = 0.0
