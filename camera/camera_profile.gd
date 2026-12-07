@tool
class_name CameraProfile
extends Resource

enum FollowMode { FIXED, DEAD_ZONE, DIRECT_FOLLOW }
enum Override { MOVEMENT = 1, FRAMING = 2, ZOOM = 4, BOUNDARY = 8, TRANSITION = 16, FOLLOW_TARGET = 32 }

@export_group("Movement")
@export var follow_mode := FollowMode.DEAD_ZONE
## Damping outside the dead zone. Zero makes normal following immediate.
@export_range(0.0, 30.0, 0.1, "or_greater") var follow_speed := 5.0

@export_group("Framing")
## Normalized screen position. Moves the dead zone, or sets the tracked point in Direct Follow.
@export var anchor := Vector2(0.5, 0.5)
## World-space offset added to the followed point.
@export var target_offset := Vector2.ZERO
@export_range(0.0, 1.0, 0.01) var margin_left := 0.30
@export_range(0.0, 1.0, 0.01) var margin_right := 0.30
@export_range(0.0, 1.0, 0.01) var margin_top := 0.20
@export_range(0.0, 1.0, 0.01) var margin_bottom := 0.20

@export_group("Zoom")
@export var zoom := Vector2.ONE

@export_group("Transition")
## Time to move into the new composition and blend the camera boundary. Zero cuts immediately.
@export_range(0.0, 5.0, 0.05, "or_greater", "suffix:s") var position_duration := 0.5
@export_range(0.0, 5.0, 0.05, "or_greater", "suffix:s") var zoom_duration := 0.5


func get_dead_zone() -> Rect2:
	var screen_anchor := anchor.clamp(Vector2.ZERO, Vector2.ONE)
	if follow_mode == FollowMode.DIRECT_FOLLOW:
		return Rect2(screen_anchor, Vector2.ZERO)

	var leading := Vector2(margin_left, margin_top).clamp(Vector2.ZERO, Vector2.ONE)
	var trailing := Vector2(margin_right, margin_bottom).clamp(Vector2.ZERO, Vector2.ONE)
	# When opposing margins meet or overlap, that axis tracks a single point.
	var span := (leading + trailing).max(Vector2.ONE)
	var size := Vector2.ONE - (leading + trailing) / span
	var origin := leading / span + screen_anchor - Vector2(0.5, 0.5)
	return Rect2(origin.clamp(Vector2.ZERO, Vector2.ONE - size), size)


func apply_overrides(profile: CameraProfile, flags: int) -> void:
	if flags & Override.MOVEMENT:
		follow_mode = profile.follow_mode
		follow_speed = profile.follow_speed
	if flags & Override.FRAMING:
		anchor = profile.anchor
		target_offset = profile.target_offset
		margin_left = profile.margin_left
		margin_right = profile.margin_right
		margin_top = profile.margin_top
		margin_bottom = profile.margin_bottom
	if flags & Override.ZOOM:
		zoom = profile.zoom
	if flags & Override.TRANSITION:
		position_duration = profile.position_duration
		zoom_duration = profile.zoom_duration
