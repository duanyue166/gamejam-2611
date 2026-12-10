extends Enemy


func take_damage(amount: int, attacker: Node = null) -> void:
	super.take_damage(amount, attacker)
	if health == 0:
		get_parent().queue_free()
