extends Enemy

func _ready() -> void:
	var knight := get_parent() as Knight
	max_health = Knight.MAX_HEALTH
	health = max_health
	knight.health_changed.connect(func(current: int, _maximum: int): health = current)


func take_damage(amount: int, attacker: Node = null) -> void:
	get_parent().receive_hit(amount, attacker)
