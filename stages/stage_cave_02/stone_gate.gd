extends StaticBody2D

var _opened := false


func open() -> void:
	if _opened:
		return
	_opened = true
	$Shape.set_deferred(&"disabled", true)
	create_tween().tween_property($Slab, ^"position:y", -$Shape.shape.size.y, 0.42)
