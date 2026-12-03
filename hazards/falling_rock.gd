extends CharacterBody2D

@export_range(1.0, 2000.0, 1.0, "or_greater", "suffix:px/s") var fall_speed := 480.0

@onready var _hitbox_shape: CollisionShape2D = $Hitbox/CollisionShape2D

var _has_landed := false


func _ready() -> void:
	set_physics_process(false)


## Connect a trigger signal such as body_entered to release this rock.
func fall(_trigger: Variant = null) -> void:
	if _has_landed or is_physics_processing():
		return
	_hitbox_shape.set_deferred(&"disabled", false)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if move_and_collide(Vector2.DOWN * fall_speed * delta) != null:
		_has_landed = true
		set_physics_process(false)
		get_tree().create_timer(0.5, false, true).timeout.connect(queue_free)
