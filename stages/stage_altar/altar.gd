extends StageTemplate

const GUARDIAN_SCENE := preload("res://enemies/altar_guardian.tscn")
const GUARDIAN_HUD_RANGE := 1500.0

@export var boss_bgm: AudioStream

@onready var phases: PhaseContainer = $DuelArena/PhaseContainer
@onready var status: Label = $FightHUD/Status
@onready var health_bar: ProgressBar = $FightHUD/Status/HealthBar
@onready var arena: CameraEventTrigger = $CameraEvents/ArenaCamera
@onready var _guardian_spawn: Marker2D = $GuardianSpawn
@onready var _guardian_status: Label = $FightHUD/GuardianStatus
@onready var _arena_exit: StageExit = $StageExits/Leave
@onready var animation_player: AnimationPlayer = %AnimationPlayer

var _player: Player
var _guardian: AltarGuardian
var _guardian_battle_started := false
var _guardian_defeated := false
var _won := false
var _playing_boss_bgm := false


func _ready() -> void:
	super._ready()
	phases.phase_changed.connect(_phase_changed)
	phases.completed.connect(_complete)
	checkpoint_returned.connect(_on_return)
	_spawn_guardian()
	# Children enter first, so the initial phase is already mounted.
	_phase_changed(0, phases.get_active_phase())


func on_enter(player: Player) -> void:
	_player = player
	_update_arena_state()


func _process(_delta: float) -> void:
	_guardian_status.visible = (
		_guardian_battle_started and not _guardian_defeated
		and is_instance_valid(_player) and is_instance_valid(_guardian)
		and _player.global_position.distance_squared_to(_guardian.global_position) <= GUARDIAN_HUD_RANGE ** 2
	)
	_update_arena_state()


func _spawn_guardian() -> void:
	if _guardian_defeated:
		return
	if is_instance_valid(_guardian):
		_guardian.get_parent().remove_child(_guardian)
		_guardian.queue_free()
	_guardian = GUARDIAN_SCENE.instantiate() as AltarGuardian
	_guardian.position = get_actor_container().to_local(_guardian_spawn.global_position)
	_guardian.battle_active = _guardian_battle_started
	_guardian.starts_facing_right = true
	_guardian.chase_speed_ratio = 0.58
	_guardian.rewind_opening_duration = 1.5
	_guardian.health_changed.connect(_show_guardian_health)
	_guardian.defeated.connect(_on_guardian_defeated)
	_guardian.z_index = -1
	get_actor_container().add_child(_guardian)
	_show_guardian_health(_guardian.hurtbox.health, _guardian.hurtbox.max_health)


func start_guardian_battle() -> void:
	_guardian_battle_started = true
	if is_instance_valid(_guardian):
		_guardian.battle_active = true


func _show_guardian_health(hp: int, maximum: int) -> void:
	_guardian_status.text = "祭坛守卫　%d / %d\n留下回溯点，引开守卫后回到背后出剑。" % [hp, maximum]


func _on_guardian_defeated() -> void:
	_guardian_defeated = true
	CurseQuest.mark_altar_guardian_defeated()
	_guardian_status.hide()
	$StoneGate2.start_opening()


func _update_arena_state() -> void:
	var in_arena := is_instance_valid(_player) and arena.contains_point(_player.global_position)
	status.visible = in_arena
	var should_play_boss := in_arena and not _won and boss_bgm != null
	if _playing_boss_bgm == should_play_boss:
		return
	_playing_boss_bgm = should_play_boss
	if should_play_boss:
		AudioManager.bgm.play(boss_bgm)
	elif bgm != null:
		AudioManager.bgm.play(bgm)
	else:
		AudioManager.bgm.stop_music()


func _phase_changed(_index: int, phase: RoomPhase) -> void:
	var knight := phase.get_node("Knight") as Knight
	knight.arena_bounds = arena.global_transform * arena.region
	knight.health_changed.connect(_show_health.bind(knight.profile.phase, phase.get("hint")))
	_show_health(knight.health, Knight.MAX_HEALTH, knight.profile.phase, phase.get("hint"))
	if is_instance_valid(_player) and arena.contains_point(_player.global_position):
		_player.global_position = $SpawnPoints/BossRoom.global_position
		_player.reset_for_spawn(true)


func _show_health(hp: int, maximum: int, phase: int, hint: String) -> void:
	status.text = "骑士 · 第%s阶段      体力  %d / %d\n%s" % [["一", "二", "三"][phase - 1], hp, maximum, hint]
	health_bar.max_value = maximum
	health_bar.value = hp


func _on_return() -> void:
	_spawn_guardian.call_deferred()
	if not _won and is_instance_valid(_player) and arena.contains_point(_player.global_position):
		phases.restart_current_phase.call_deferred()


func _complete() -> void:
	_won = true
	CurseQuest.mark_knight_defeated()
	_update_arena_state()
	health_bar.hide()
	status.text = "骑士已被击败　·　向右离开祭坛战场"
	_arena_exit.target_stage_path = scene_file_path
	_arena_exit.show()

func play_comp() -> void:
	if is_instance_valid(_player):
		for item_id in CurseQuest.INGREDIENTS_BY_ID:
			_player.remove_item(StringName(item_id))
	animation_player.play("comp")
	
func play_rock_out() -> void:
	animation_player.play("rock_out")
	_guardian.z_index = 0
	
func play_pick_up() -> void:
	animation_player.play("pick_up")
	
