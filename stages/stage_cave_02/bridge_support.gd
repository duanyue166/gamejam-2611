extends BreakablePlank

signal shattered


func shatter() -> void:
	if is_queued_for_deletion():
		return
	super()
	shattered.emit()
