extends Control

@onready var _character: VisibilityTransition2D = %Character
@onready var _paper: PaperFlipEffect = _character.effect
@onready var _point: PointScaleEffect = preload("res://effects/point_scale_effect.gd").new()

var _character_revealed := true
var _character_animating := false


func _ready() -> void:
	_point.pivot_offset = _paper.pivot_offset
	%Style.add_item("纸片翻转")
	%Style.add_item("单点缩放")
	%Style.select(0)
	%Speed.add_item("0.5×")
	%Speed.add_item("1×")
	%Speed.add_item("2×")
	%Speed.select(1)
	for material_name in ["森林", "洞穴", "旧战场", "祭坛", "王宫"]:
		%PlatformMaterial.add_item(material_name)
	%PlatformMaterial.select(%StaticPlatform.platform_material)
	%PlatformMaterial.item_selected.connect(_on_platform_material_selected)
	%Activate.pressed.connect(%Countdown.activate)
	%Collapse.pressed.connect(%Crumble.start_collapse)
	%ToggleCharacter.pressed.connect(_toggle_character)
	_character.transition_finished.connect(_on_character_finished)
	%Style.item_selected.connect(_on_style_selected)
	%Axis.value_changed.connect(_on_axis_changed)


func _on_platform_material_selected(index: int) -> void:
	%StaticPlatform.platform_material = index
	%Countdown.platform_material = index
	%Crumble.platform_material = index


func _toggle_character() -> void:
	_character_revealed = not _character_revealed
	%ToggleCharacter.text = "收起角色" if _character_revealed else "展开角色"
	if not _character_animating:
		_paper.axis_degrees = %Axis.value
		_paper.reverse = %Reverse.button_pressed
		_character.effect = _paper if %Style.selected == 0 else _point
	var speed := pow(2.0, %Speed.selected - 1)
	_character.enter_duration = 0.65 / speed
	_character.exit_duration = 0.50 / speed
	_character_animating = true
	if _character_revealed:
		_character.appear()
	else:
		_character.disappear()


func _on_character_finished(_revealed: bool) -> void:
	_character_animating = false


func _on_style_selected(index: int) -> void:
	%Axis.editable = index == 0
	%Reverse.disabled = index != 0


func _on_axis_changed(degrees: float) -> void:
	%AxisLabel.text = "翻转轴  %d°" % int(degrees)
