@tool
extends RefCounted


static func generate(path: Path2D) -> void:
	var source := path.curve
	if not Engine.is_editor_hint() or source == null or source.point_count < 2:
		return
	var updated_curve := _with_missing_bezier_handles(source)
	var editor := Engine.get_singleton(&"EditorInterface")
	var undo_redo: Object = editor.get_editor_undo_redo()
	undo_redo.create_action("Generate Bezier Handles", UndoRedo.MERGE_DISABLE, path)
	undo_redo.add_do_property(path, &"curve", updated_curve)
	undo_redo.add_undo_property(path, &"curve", source)
	undo_redo.commit_action()


static func _with_missing_bezier_handles(source: Curve2D) -> Curve2D:
	var result := source.duplicate() as Curve2D
	var last := source.point_count - 1
	var closed := last > 1 and source.get_point_position(0).is_equal_approx(source.get_point_position(last))
	for i in range(source.point_count):
		var point := source.get_point_position(i)
		var previous_index := i - 1 if i > 0 else (last - 1 if closed else i)
		var next_index := i + 1 if i < last else (1 if closed else i)
		var previous := source.get_point_position(previous_index)
		var next := source.get_point_position(next_index)
		var incoming := source.get_point_in(i)
		var outgoing := source.get_point_out(i)
		var direction := (next - previous).normalized()
		if not incoming.is_zero_approx():
			direction = -incoming.normalized()
		elif not outgoing.is_zero_approx():
			direction = outgoing.normalized()
		elif direction.is_zero_approx():
			direction = (next - point).normalized()
		if i > 0 and incoming.is_zero_approx():
			result.set_point_in(i, -direction * previous.distance_to(point) / 3.0)
		if i < last and outgoing.is_zero_approx():
			result.set_point_out(i, direction * point.distance_to(next) / 3.0)
	return result
