class_name DialogueTypewriter
extends RichTextLabel

enum Speed { SLOW, NORMAL, FAST }

const CHARACTERS_PER_SECOND := [12.0, 24.0, 42.0]
const SOUND_INTERVAL := 0.11

var speed: Speed = Speed.NORMAL
var _parsed_text := ""
var _reveal_progress := 0.0
var _sound_cooldown := 0.0


func _ready() -> void:
	visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	set_process(false)


func reveal(message: String) -> void:
	text = message
	_parsed_text = get_parsed_text()
	_reveal_progress = 0.0
	_sound_cooldown = 0.0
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
	_sound_cooldown -= delta
	_reveal_progress += delta * CHARACTERS_PER_SECOND[speed]
	var count := mini(floori(_reveal_progress), _parsed_text.length())
	var newly_visible := _parsed_text.substr(visible_characters, count - visible_characters)
	visible_characters = count
	if _sound_cooldown <= 0.0 and not newly_visible.strip_edges().is_empty():
		AudioManager.sfx.play_event(&"dialogue_type")
		_sound_cooldown = SOUND_INTERVAL
	if not is_revealing():
		finish_reveal()
