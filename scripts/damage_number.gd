extends Node2D

## 伤害飘字动画

var _velocity: Vector2 = Vector2(0, -68)
var _life: float = 0.58
var _max_life: float = 0.58

@onready var label: Label = $Label


func setup(amount: int, color: Color = Color.WHITE, is_crit: bool = false) -> void:
	if not is_node_ready():
		await ready
	label.text = str(amount)
	label.modulate = color
	_velocity = Vector2(randf_range(-24.0, 24.0), randf_range(-88.0, -62.0))
	if is_crit:
		scale = Vector2(1.35, 1.35)
		label.text = str(amount) + "!"


func _process(delta: float) -> void:
	_life -= delta
	position += _velocity * delta
	_velocity.y += 140.0 * delta
	modulate.a = clampf(_life / _max_life, 0.0, 1.0)
	if _life <= 0.0:
		queue_free()
