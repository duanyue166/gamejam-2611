class_name AutoResetSupport
extends Node

## The checkpoint that resets this node's parent. Leave empty for any return in this stage.
@export var target: CheckpointTrigger


func connect_checkpoint_return(stage_checkpoint_returned: Signal) -> void:
	if not get_parent().has_method(&"reset"):
		push_warning("%s requires a parent with a reset() method." % get_path())
		return
	if target == null:
		stage_checkpoint_returned.connect(_on_checkpoint_returned)
	else:
		target.checkpoint_returned.connect(_on_checkpoint_returned)


func _on_checkpoint_returned() -> void:
	if is_inside_tree():
		get_parent().call(&"reset")
