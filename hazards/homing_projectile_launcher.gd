class_name HomingProjectileLauncher
extends Node2D

## Position to fire from. Leave empty to use the launcher's origin.
@export var launch_anchor: Node2D
## Child projectile to duplicate for each shot. The child stays idle in game.
@export var projectile_template: Projectile
@export_range(1.0, 3000.0, 1.0, "or_greater", "suffix:px/s") var projectile_speed := 600.0
@export_range(0, 20, 1, "or_greater") var projectile_damage := 1
@export_range(0.01, 60.0, 0.01, "or_greater", "suffix:s") var projectile_lifetime := 5.0
@export var enabled := true
## Fire forward along the launcher's local +X axis when no player is visible.
@export var allow_no_target := false

@export_group("Line of Sight")
## Maximum distance from the launch point or flying projectile to the player's aim point.
@export_range(1.0, 3000.0, 1.0, "or_greater", "suffix:px") var sight_range := 680.0
## Physics layers that block sight: World, Platform, PlayerPushable and PetrifiedPlayer by default.
@export_flags_2d_physics var sight_collision_mask := (1 << 0) | (1 << 4) | (1 << 7) | (1 << 9)


## Connect a trigger signal here, such as pressed, timeout or body_entered.
func blast(_trigger: Variant = null) -> void:
	if not enabled or not is_inside_tree():
		return
	# Triggers can arrive outside the physics step or during a collision signal.
	await get_tree().physics_frame
	_fire_projectile()


func enable(_trigger: Variant = null) -> void:
	enabled = true


func disable(_trigger: Variant = null) -> void:
	enabled = false


func _fire_projectile() -> void:
	if not enabled or not is_inside_tree() or is_queued_for_deletion():
		return
	if not is_instance_valid(projectile_template) or projectile_template.is_queued_for_deletion():
		return
	if not is_finite(projectile_speed) or projectile_speed <= 0.0 or not is_finite(projectile_lifetime) or projectile_lifetime <= 0.0:
		return

	var start := global_position
	if is_instance_valid(launch_anchor) and launch_anchor.is_inside_tree() and not launch_anchor.is_queued_for_deletion():
		start = launch_anchor.global_position
	var player := Projectile.find_visible_player(self, start, sight_range, sight_collision_mask)
	if player == null and not allow_no_target:
		return

	var aim_point := start + Vector2.RIGHT.rotated(global_rotation)
	if player != null:
		aim_point = player.get_projectile_target_position()
	var projectile := projectile_template.duplicate() as Projectile
	add_child(projectile)
	projectile.launch_homing(
		start, aim_point, projectile_speed, projectile_damage, projectile_lifetime, sight_range, sight_collision_mask
	)
