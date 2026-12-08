extends Node

@onready var bgm: BGMController = $BGMController
@onready var sfx: SFXController = $SFXController


func set_bus_volume(bus_name: StringName, value: float) -> void:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		return

	var gain := clampf(value, 0.0, 1.0)
	AudioServer.set_bus_mute(bus_index, gain == 0.0)
	if gain > 0.0:
		AudioServer.set_bus_volume_db(bus_index, linear_to_db(gain))
