class_name GameplayUI
extends CanvasLayer

signal pause_toggled

const ITEM_ICON_SIZE := Vector2(76, 76)

@export var health_unit_scene: PackedScene
@export var health_unit_size := Vector2(66, 79)
@export_range(0, 64, 1) var health_spacing := 16

@onready var _hearts: HFlowContainer = %Hearts
@onready var _inventory: HBoxContainer = $Inventory
@onready var _pause_button: UITextureButton = %PauseButton
@onready var _backpack_button: UITextureButton = %BackpackButton
@onready var _objective_button: UITextureButton = %ObjectiveButton
@onready var _inventory_frame: TextureRect = %InventoryFrame
@onready var _objective_panel: PanelContainer = %ObjectivePanel
@onready var _objective_label: Label = %ObjectiveLabel
@onready var _objective_updated: ColorRect = %ObjectiveUpdated
@onready var _animation: AnimationPlayer = $AnimationPlayer
@onready var _health_logo_animation: AnimationPlayer = $HealthLogoAnimationPlayer

var _previous_health := -1


func _ready() -> void:
	_hearts.add_theme_constant_override("h_separation", health_spacing)
	_pause_button.pressed.connect(pause_toggled.emit)
	_backpack_button.pressed.connect(_toggle_inventory)
	_objective_button.pressed.connect(_toggle_objective)


func set_pause_state(paused: bool, enabled: bool) -> void:
	_animation.play(&"paused" if paused else &"playing")
	_animation.advance(0.0)
	_pause_button.disabled = not enabled
	_pause_button.refresh_click_mask()
	_backpack_button.disabled = not enabled
	_objective_button.disabled = not enabled
	_pause_button.tooltip_text = "继续游戏（Esc）" if paused else "暂停游戏（Esc）"


func set_health(current_health: int, max_health: int) -> void:
	var heart_count := maxi(max_health, 0)
	var filled_count := clampi(current_health, 0, heart_count)
	if _previous_health >= 0 and current_health < _previous_health:
		_health_logo_animation.stop()
		_health_logo_animation.play(&"damage_swing")
		_health_logo_animation.advance(0.0)
	_previous_health = current_health

	while _hearts.get_child_count() > heart_count:
		var heart := _hearts.get_child(-1)
		_hearts.remove_child(heart)
		heart.queue_free()

	var existing_count := _hearts.get_child_count()
	while _hearts.get_child_count() < heart_count:
		var heart := health_unit_scene.instantiate() as HealthUnit
		heart.custom_minimum_size = health_unit_size
		_hearts.add_child(heart)

	for index in heart_count:
		var heart := _hearts.get_child(index) as HealthUnit
		heart.set_filled(index < filled_count, index < existing_count)


func set_inventory(items: Array[InventoryItem]) -> void:
	for child in _inventory.get_children():
		_inventory.remove_child(child)
		child.queue_free()

	for item in items:
		if item == null or item.icon == null:
			continue
		var slot := CenterContainer.new()
		slot.custom_minimum_size = Vector2(90, 90)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.tooltip_text = item.get_display_name()
		var icon := TextureRect.new()
		icon.texture = item.icon
		icon.custom_minimum_size = ITEM_ICON_SIZE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(icon)
		_inventory.add_child(slot)


func set_objective(text: String) -> void:
	if _objective_label.text == text:
		return
	_objective_label.text = text
	_objective_updated.visible = not _objective_panel.visible
	_objective_button.tooltip_text = "任务已更新，点击查看" if _objective_updated.visible else "查看当前任务"


func _toggle_inventory() -> void:
	var visible := not _inventory_frame.visible
	_inventory_frame.visible = visible
	_inventory.visible = visible


func _toggle_objective() -> void:
	_objective_panel.visible = not _objective_panel.visible
	_objective_updated.hide()
	_objective_button.tooltip_text = "查看当前任务"
