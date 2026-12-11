class_name KnightPhaseProfile
extends Resource

@export_range(1, 3) var phase := 1
@export_group("Movement and perception")
@export var chase_range := 2000.0
@export_range(32, 600, 1, "suffix:px") var max_safe_drop := 320.0
@export_range(60, 1000, 1, "suffix:px") var ledge_search_distance := 400.0
@export var action_interval := 0.45
## Time before the knight can turn toward a player who rewound behind her.
@export_range(0.0, 2.0, 0.05, "or_greater", "suffix:s") var rear_reacquire_delay := 0.7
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
@export var player_stun := 0.18
@export var trap_stun := 0.24
## Time after a damaging hit before another hit can deal damage.
@export_range(0.0, 2.0, 0.01, "or_greater", "suffix:s") var hurt_invulnerability := 0.50
@export_group("Threat responses")
@export_range(0, 1) var slam_retreat := 0.0
@export_range(0, 1) var approach_retreat := 0.0
@export_range(0, 1) var notice_projectile := 0.0
@export var prediction_time := 0.35
@export var danger_clearance := 65.0
## Chance to dodge a predicted stone slam before contact.
@export_range(0, 1) var dodge_chance := 0.0
## Horizontal range used to read a sword swing as it starts.
@export var dodge_range := 195.0
## Maximum horizontal distance per dodge on a clear route.
@export_range(0, 1200, 1, "or_greater", "suffix:px") var dodge_distance := 480.0
@export_range(0.02, 1, 0.01, "or_greater") var dodge_time := 0.24
@export_range(0.15, 12, 0.05, "or_greater") var dodge_cooldown := 1.65
@export_range(0, 1) var counter_chance := 0.0
@export_group("Homing arrow")
@export var ranged_min := 380.0
@export var ranged_max := 1480.0
@export var ranged_cooldown := 3.8
@export_range(0, 1) var ranged_chance := 0.0
