class_name SFXCue
extends Resource

@export var streams: Array[AudioStream] = []
## Exclude the last played stream when another variant is available.
@export var avoid_immediate_repeat := false
@export_enum("SFX", "UI") var bus := "SFX"
@export var volume_db := 0.0
@export_range(0.01, 4.0, 0.01) var pitch_min := 1.0
@export_range(0.01, 4.0, 0.01) var pitch_max := 1.0
