extends Node2D

enum State { READY, ROPE_CUT, FALLING, IMPACT, COOLDOWN, RESET }

@export var release_delay := 0.14
@export var impact_hold := 0.45
@export var cooldown := 2.3
@export var reset_duration := 0.32
@onready var rock := $Rock
@onready var cable: Line2D = $Cable
@onready var landing_mark: Polygon2D = $LandingMark
@onready var timer: Timer = $Timer

var state := State.READY

func _ready() -> void:
	$Tie.cut.connect(cut)
	rock.landed.connect(_on_impact)
	timer.timeout.connect(_advance)
	landing_mark.hide()


func cut() -> void:
	if state != State.READY:
		return
	state = State.ROPE_CUT
	cable.hide()
	landing_mark.show()
	timer.start(maxf(release_delay, 0.001))


func _on_impact() -> void:
	state = State.IMPACT
	rock.modulate = Color(1.0, 0.63, 0.42)
	timer.start(maxf(impact_hold, 0.001))


func _advance() -> void:
	match state:
		State.ROPE_CUT:
			state = State.FALLING
			rock.fall()
		State.IMPACT:
			state = State.COOLDOWN
			landing_mark.hide()
			timer.start(maxf(cooldown, 0.001))
		State.COOLDOWN:
			state = State.RESET
			rock.reset()
			rock.modulate = Color(1, 1, 1, 0.4)
			cable.show()
			timer.start(maxf(reset_duration, 0.001))
		State.RESET:
			rock.modulate = Color.WHITE
			state = State.READY
