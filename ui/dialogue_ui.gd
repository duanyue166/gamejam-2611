class_name DialogueUI
extends CanvasLayer

signal dialogue_finished

const ADVANCE_ACTION := &"dialogue_advance"
const INACTIVE_PORTRAIT_COLOR := Color(0.5, 0.5, 0.5, 1.0)

@onready var _portrait_left: TextureRect = %PortraitLeft
@onready var _portrait_right: TextureRect = %PortraitRight
@onready var _speaker: Label = %Speaker
@onready var _body: RichTextLabel = %Body

var _lines: Array[DialogueLine] = []
var _line_index := 0
var _portrait_speakers: Dictionary[TextureRect, DialogueCharacter] = {}


func _ready() -> void:
	hide()


func play_dialogue(dialogue: DialogueData) -> bool:
	if not _lines.is_empty() or dialogue == null:
		return false
	for line in dialogue.lines:
		if line != null:
			_lines.append(line)
	if _lines.is_empty():
		return false
	_line_index = 0
	show()
	_show_line(_lines[_line_index])
	return true


func _input(event: InputEvent) -> void:
	if _lines.is_empty() or not event.is_action_pressed(ADVANCE_ACTION):
		return
	get_viewport().set_input_as_handled()
	_line_index += 1
	if _line_index < _lines.size():
		_show_line(_lines[_line_index])
	else:
		_lines.clear()
		_portrait_speakers.clear()
		for portrait in [_portrait_left, _portrait_right]:
			portrait.texture = null
			portrait.hide()
		hide()
		dialogue_finished.emit()


func _show_line(line: DialogueLine) -> void:
	var speaker := line.speaker
	_speaker.text = speaker.display_name if speaker != null else ""
	_speaker.visible = not _speaker.text.is_empty()
	_show_portraits(line)
	_body.text = line.text
	_body.scroll_to_line(0)


func _show_portraits(line: DialogueLine) -> void:
	var speaker := line.speaker
	if speaker == null:
		_portrait_left.hide()
		_portrait_right.hide()
		return

	var on_right := line.portrait_side == DialogueLine.PortraitSide.RIGHT
	var active := _portrait_right if on_right else _portrait_left
	var inactive := _portrait_left if on_right else _portrait_right
	if _portrait_speakers.get(inactive) == speaker:
		inactive.texture = null
		_portrait_speakers.erase(inactive)

	_portrait_speakers[active] = speaker
	active.texture = speaker.get_portrait(line.portrait_id)
	active.self_modulate = Color.WHITE
	active.visible = active.texture != null
	inactive.self_modulate = INACTIVE_PORTRAIT_COLOR
	inactive.visible = inactive.texture != null
