class_name EventSequenceScript
extends RefCounted
## Override run(context), which may await context.wait(seconds) or other signals.
## Use context.add_cleanup(callable) and context.track_node(node) for temporary effects.
## cleanup(context) also runs on cancellation, timeouts and scene removal.


func run(_context: EventSequenceContext) -> void:
	pass


func cleanup(_context: EventSequenceContext) -> void:
	pass
