extends Node2D

@onready var hazard_detector: Area2D = $HazardDetector


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	for fs in get_children():
		if fs.is_in_group('falling_spikes'):
			hazard_detector.body_entered.connect(fs.fall)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
