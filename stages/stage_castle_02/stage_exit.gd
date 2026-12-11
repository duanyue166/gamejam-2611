extends Node2D

@export var pre_battle_bgm: AudioStream

@onready var stage_exit: StageExit = $"../StageExit"
@onready var knight: Knight = $"../Knight"
@onready var knight_animated_sprite_2d: AnimatedSprite2D = $"../Knight/AnimatedSprite2D"

func _ready() -> void:
	knight.brain.ai_enabled = false
	knight_animated_sprite_2d.play(&"idle")


func play_pre_battle_bgm() -> void:
	AudioManager.bgm.play(pre_battle_bgm)


func knight_play_attack_start() -> void:
	# Let the scripted animation hold its last frame until the stage changes.
	knight.set_physics_process(false)
	knight_animated_sprite_2d.stop()
	knight_animated_sprite_2d.play(&"attack_start")


func exit() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Player
	stage_exit.request_stage_change(player)
