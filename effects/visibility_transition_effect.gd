@tool
class_name VisibilityTransitionEffect
extends Resource

## Progress runs from folded/hidden (0) to the original pose (1).
func sample_transform(_progress: float) -> Transform2D:
	return Transform2D.IDENTITY


func sample_light(_progress: float) -> float:
	return 1.0
