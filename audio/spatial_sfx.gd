extends AudioStreamPlayer2D

@export var event: StringName

@onready var _sfx: SFXController = get_node("/root/AudioManager/SFXController")


func play_event() -> void:
	_sfx.play_event_on(event, self)
