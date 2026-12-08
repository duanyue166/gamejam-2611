extends Enemy

signal cut

func take_damage(amount: int, attacker: Node = null) -> void:
	if amount > 0 and (attacker is Player or attacker is Knight):
		cut.emit()
