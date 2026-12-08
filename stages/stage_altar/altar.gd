extends StageTemplate

@export var boss_bgm: AudioStream

@onready var phases: PhaseContainer = $DuelArena/PhaseContainer
@onready var status: Label = $FightHUD/Status
@onready var health_bar: ProgressBar = $FightHUD/Status/HealthBar
@onready var arena: CameraEventTrigger = $CameraEvents/ArenaCamera
var _player: Player
var _won := false
var _playing_boss_bgm := false


func _ready() -> void:
	super._ready()
	phases.phase_changed.connect(_phase_changed)
	phases.completed.connect(_complete)
	checkpoint_returned.connect(_on_return)
	# Children enter first, so the initial phase is already mounted.
	_phase_changed(0, phases.get_active_phase())


func on_enter(player: Player) -> void:
	_player = player
	_update_arena_state()


func _process(_delta: float) -> void:
	_update_arena_state()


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
		_player.reset_for_spawn()


func _show_health(hp: int, maximum: int, phase: int, hint: String) -> void:
	status.text = "骑士 · 第%s阶段      体力  %d / %d\n%s" % [["一", "二", "三"][phase - 1], hp, maximum, hint]
	health_bar.max_value = maximum
	health_bar.value = hp


func _on_return() -> void:
	if not _won and is_instance_valid(_player) and arena.contains_point(_player.global_position):
		phases.restart_current_phase.call_deferred()


func _complete() -> void:
	_won = true
	_update_arena_state()
	health_bar.hide()
	status.text = "骑士已被击败　·　向右离开祭坛战场"
	$StageExits/Leave.target_stage_path = scene_file_path
	$StageExits/Leave.show()
