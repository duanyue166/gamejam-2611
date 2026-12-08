@tool
class_name PointScaleEffect
extends VisibilityTransitionEffect

## Point the artwork expands from or shrinks to, in local pixels.
@export var pivot_offset := Vector2.ZERO


func sample_transform(progress: float) -> Transform2D:
	var size := maxf(progress, 0.001)
	return Transform2D(Vector2(size, 0.0), Vector2(0.0, size), pivot_offset * (1.0 - size))
