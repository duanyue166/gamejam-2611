extends Enemy

@onready var _guardian := owner as AltarGuardian


func take_damage(amount: int, attacker: Node = null) -> void:
	if not _guardian.battle_active or amount <= 0 or health <= 0:
		return
	if not _guardian.can_take_back_hit(attacker):
		_guardian.block_front_hit(attacker)
		return
	health = maxi(health - amount, 0)
	_guardian.play_hurt(health == 0)
