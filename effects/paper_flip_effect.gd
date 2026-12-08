@tool
class_name PaperFlipEffect
extends VisibilityTransitionEffect

## Axis angle in the visual's local space. 0° is horizontal and 90° is vertical.
@export_range(-180.0, 180.0, 1.0, "degrees") var axis_degrees := 0.0
## Offset from the visual origin to a point on the hinge, in local pixels.
@export var pivot_offset := Vector2.ZERO
## Swaps the side toward the viewer as the paper rotates.
@export var reverse := false
## Slides the projected depth along the hinge to suggest a slightly off-axis view.
@export_range(0.0, 0.6, 0.01) var depth_skew := 0.25
@export_range(0.0, 1.0, 0.01) var shade := 0.24


func sample_transform(progress: float) -> Transform2D:
	var hinge_angle := deg_to_rad(axis_degrees)
	var hinge := Vector2.from_angle(hinge_angle)
	var normal := Vector2(-hinge.y, hinge.x)
	var tilt := (1.0 - progress) * PI * 0.5
	var depth := sin(tilt) * (-1.0 if reverse else 1.0)
	# Project a quarter turn around the hinge into the 2D canvas.
	var cross_axis := normal * maxf(cos(tilt), 0.001) + hinge * depth * depth_skew
	var projection := Transform2D(
		hinge * hinge.x + cross_axis * normal.x,
		hinge * hinge.y + cross_axis * normal.y,
		Vector2.ZERO
	)
	projection.origin = pivot_offset - projection.basis_xform(pivot_offset)
	return projection


func sample_light(progress: float) -> float:
	return 1.0 - shade * sin((1.0 - progress) * PI * 0.5)
