extends StageTemplate


func _ready() -> void:
	super()
	_open_direct_preview.call_deferred()


func _open_direct_preview() -> void:
	# F6 opens the stage through the same Main and CameraController as the game.
	if get_tree().current_scene == self:
		var main := (load("res://main.tscn") as PackedScene).instantiate()
		main.set(&"main_scene", load(scene_file_path))
		get_tree().change_scene_to_node(main)
