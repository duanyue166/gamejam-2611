class_name KnightPhaseProfile
extends Resource

@export_range(1, 3) var phase := 1
@export_group("Movement and perception")
@export var chase_range := 2000.0
@export_range(32, 600, 1, "suffix:px") var max_safe_drop := 320.0
@export_range(60, 800, 1, "suffix:px") var ledge_search_distance := 400.0
@export var action_interval := 0.45
@export var retreat_distance := 140.0
@export var retreat_cooldown := 1.3
@export var wander_distance := 90.0
@export var approach_notice := 290.0
@export var still_time := 0.45
@export var still_speed := 24.0
## Chance to commit at lunge range instead of advancing into sword reach.
@export_range(0, 1) var initiative := 0.64
@export_range(0, 1) var idle_aggression := 0.90
## Occasional spacing step against a stationary opponent already in sword reach.
@export_range(0, 1) var wander_chance := 0.06
@export_group("Sword")
## Distances are measured between feet. Both capsules extend about 40 px horizontally.
@export var melee_reach := 108.0
@export var vertical_tolerance := 85.0
@export var attack_interval := 0.36
@export var miss_recovery := 0.80
@export_range(0.1, 3) var windup_speed := 1.0
@export_range(0.1, 3) var recovery_speed := 0.85
@export_range(0, 1) var cancel_windup := 0.24
@export_range(0, 1) var followup_chance := 0.86
## Extra distance available during the two active frames of a committed strike.
@export var lunge_distance := 0.0
@export var lunge_speed := 1250.0
@export var player_stun := 0.30
@export var trap_stun := 1.05
@export_group("Parry and riposte")
## Rolled once per incoming frontal sword swing, when free or winding up a normal melee.
@export_range(0, 1) var frontal_guard := 0.55
## Chance to raise the guard early against a close, approaching swordsman.
@export_range(0, 1) var anticipate_guard := 0.0
## Guard during the final recovery frame or subsequent pause after a confirmed melee hit.
@export var guard_after_hit := false
@export_range(60, 300, 1, "suffix:px") var guard_range := 145.0
@export_range(0.1, 1, 0.01) var guard_duration := 0.36
@export_range(0.1, 4, 0.01) var guard_cooldown := 1.40
@export_range(0, 1) var parry_counter_chance := 0.32
## Only the player's sword needs to recover after a confirmed parry.
@export_range(0.1, 1, 0.01) var sword_recoil := 0.58
## Time the successful defense pose stays on screen before a possible riposte.
@export_range(0.08, 0.5, 0.01) var parry_hold := 0.20
@export_range(1, 3, 0.05) var riposte_windup_speed := 1.45
@export_range(0.05, 1, 0.01) var guard_recovery := 0.30
@export_group("Threat responses")
@export_range(0, 1) var slam_retreat := 0.0
@export_range(0, 1) var approach_retreat := 0.0
@export_range(0, 1) var notice_projectile := 0.0
@export var prediction_time := 0.35
@export var danger_clearance := 65.0
@export_range(0, 1) var dodge_chance := 0.0
@export var dodge_range := 165.0
@export_range(1, 2400, 1, "or_greater") var dodge_speed := 1000.0
@export_range(0.02, 1, 0.01, "or_greater") var dodge_time := 0.24
@export_range(0.15, 12, 0.05, "or_greater") var dodge_cooldown := 1.65
@export_range(0, 1) var counter_chance := 0.0
@export_group("Homing arrow")
@export var ranged_min := 380.0
@export var ranged_max := 1480.0
@export var ranged_cooldown := 3.8
@export_range(0, 1) var ranged_chance := 0.0
