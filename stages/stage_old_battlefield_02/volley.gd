extends Node2D


func blast() -> void:
	for child in get_children():
		if child is HomingProjectileLauncher:
			child.blast()


func disable_launchers() -> void:
	for child in get_children():
		if child is HomingProjectileLauncher:
			child.disable()


func stop_and_clear_projectiles() -> void:
	disable_launchers()
	for launcher in get_children():
		if launcher is not HomingProjectileLauncher:
			continue
		for projectile in launcher.get_children():
			if projectile is Projectile and projectile != launcher.projectile_template:
				projectile.set_physics_process(false)
				projectile.hide()
				projectile.queue_free()


func enable_launchers() -> void:
	for child in get_children():
		if child is HomingProjectileLauncher:
			child.enable()
