class_name CutsceneData
extends Resource

@export var stream: VideoStream
@export var sound: AudioStream
@export var subtitles: PackedStringArray
@export var dialogue: DialogueData
@export_range(0.0, 60.0, 0.1, "or_greater", "suffix:s") var dialogue_time := 0.0
## Positions on the video timeline in seconds.
@export var pause_points: PackedFloat64Array
