extends RigidBody2D

const MIN_HIT_SPEED := 40.0

## Signed horizontal speed at release. Set to zero to let the slope start the roll.
@export_range(-2000.0, 2000.0, 1.0, "suffix:px/s") var initial_speed := 280.0

@onready var _hitbox_shape: CollisionShape2D = $Hitbox/CollisionShape2D
@onready var _shape: CircleShape2D = $CollisionShape2D.shape

var _released := false


func _ready() -> void:
	set_physics_process(false)


## Connect a trigger signal such as body_entered to release this rock.
func roll(_trigger: Variant = null) -> void:
	if _released:
		return
	_released = true
	_start_rolling.call_deferred()


func _start_rolling() -> void:
	freeze = false
	sleeping = false
	linear_velocity = Vector2(initial_speed, 0.0)
	angular_velocity = initial_speed / _shape.radius
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	var stopped := linear_velocity.length_squared() < MIN_HIT_SPEED * MIN_HIT_SPEED
	if _hitbox_shape.disabled != stopped:
		_hitbox_shape.disabled = stopped
