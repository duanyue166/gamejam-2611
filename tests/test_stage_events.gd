extends StageTemplate

const ACTION_NAMES := ["暂停游戏", "锁定玩家输入", "角色或平台移动", "摄像机事件", "对话", "自定义脚本", "等待"]

@onready var _trigger: EventTrigger = $EventTrigger
@onready var _status: Label = $Instructions/Status

var _player: Player


func _ready() -> void:
	super()
	_trigger.action_started.connect(_on_action_started)
	_trigger.sequence_finished.connect(_on_sequence_finished)
	_open_direct_preview.call_deferred()


func _open_direct_preview() -> void:
	if get_tree().current_scene == self:
		var main := (load("res://main.tscn") as PackedScene).instantiate()
		main.set(&"main_scene", load(scene_file_path))
		main.set(&"start_in_stage", true)
		get_tree().change_scene_to_node(main)


func on_enter(body: Player) -> void:
	_player = body
	_reset_demo()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		get_viewport().set_input_as_handled()
		_reset_demo()


func _reset_demo() -> void:
	_trigger.reset()
	if is_instance_valid(_player):
		_player.respawn($SpawnPoint.global_position, true)
	$Actors/Knight.position = Vector2(1120, -2)
	$Actors/Knight.velocity = Vector2.ZERO
	$Actors/Knight.wait_and_watch(60.0)
	$Actors/Slime.position = Vector2(1660, -2)
	$Actors/Slime.velocity = Vector2.ZERO
	$MovingPlatform.reset_to_start()
	_status.text = "向右走入蓝色区域触发演出。R 重置，Esc 暂停，空格继续对话。"


func _on_action_started(index: int, action: EventAction) -> void:
	_status.text = "演出进行中  %d / %d  %s" % [index + 1, _trigger.actions.size(), ACTION_NAMES[action.type]]


func _on_sequence_finished(completed: bool) -> void:
	_status.text = "演出结束，控制权和场景镜头已恢复。R 重播。" if completed else "演出已取消并清理。R 重试。"
