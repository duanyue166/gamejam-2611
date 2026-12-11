class_name DialogueTypewriter
extends RichTextLabel

enum Speed { SLOW, NORMAL, FAST }

const CHARACTER_INTERVALS := [1.0 / 12.0, 0.045, 1.0 / 42.0]
const SHORT_PUNCTUATION_PAUSE := 0.12
const LONG_PUNCTUATION_PAUSE := 0.22

static var _voiced_character := RegEx.create_from_string(r"[\p{L}\p{N}]")

var speed: Speed = Speed.NORMAL
var _parsed_text := ""
var _time_until_next_character := 0.0


func _ready() -> void:
	visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	set_process(false)


func reveal(message: String) -> void:
	text = message
	_parsed_text = get_parsed_text()
	_time_until_next_character = 0.0
	visible_characters = 0
	set_process(is_revealing())


func is_revealing() -> bool:
	return visible_characters >= 0 and visible_characters < _parsed_text.length()


func finish_reveal() -> void:
	visible_characters = -1
	set_process(false)


func set_reveal_paused(paused: bool) -> void:
	set_process(not paused and is_revealing())


func _process(delta: float) -> void:
	_time_until_next_character -= delta
	var count := visible_characters
	var should_play_sound := false
	while count < _parsed_text.length() and _time_until_next_character <= 0.0:
		var character := _parsed_text[count]
		count += 1
		_time_until_next_character += _character_interval(character)
		if not should_play_sound and _voiced_character.search(character) != null:
			should_play_sound = true
	if count == visible_characters:
		return

	visible_characters = count
	# A slow frame can reveal several characters at once. Play one tick for that frame.
	if should_play_sound:
		AudioManager.sfx.play_event(&"dialogue_type")
	if not is_revealing():
		finish_reveal()


func _character_interval(character: String) -> float:
	var interval: float = CHARACTER_INTERVALS[speed]
	match character:
		",", "，", "、", ";", "；", ":", "：":
			return interval + SHORT_PUNCTUATION_PAUSE
		".", "。", "!", "！", "?", "？", "…":
			return interval + LONG_PUNCTUATION_PAUSE
	if character.strip_edges().is_empty() or character == "　":
		return interval * 0.5
	return interval
