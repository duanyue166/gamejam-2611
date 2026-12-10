extends Node2D


func blast() -> void:
	for child in get_children():
		if child is HomingProjectileLauncher:
			child.blast()


func disable_launchers() -> void:
	for child in get_children():
		if child is HomingProjectileLauncher:
			child.disable()

func enable_launchers() -> void:
	for child in get_children():
		if child is HomingProjectileLauncher:
			child.enable()
