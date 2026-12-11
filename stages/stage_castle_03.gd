extends StageTemplate


func _on_battle_completed() -> void:
	CurseQuest.mark_knight_defeated()
	var game := get_tree().get_first_node_in_group(&"game_main")
	if game != null:
		game.play_credits()
