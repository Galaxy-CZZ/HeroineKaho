extends StaticBody2D

## 地图可破坏「283 应援箱」：武器打碎后随机掉落全图吸铁石 / 回血饭团 / 清屏炸弹

const PICKUP_SCENE: PackedScene = preload("res://scenes/pickup.tscn")

var hp: float = 35.0
var is_dead: bool = false
var _pickups_node: Node2D = null
var _flash_timer: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	add_to_group("enemies") # 让所有武器投射物可以直接击碎补给箱


func setup(pickups_node: Node2D) -> void:
	_pickups_node = pickups_node


func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			sprite.modulate = Color.WHITE


func take_damage(amount: float, _knockback_vec: Vector2 = Vector2.ZERO, _color: Color = Color.WHITE) -> void:
	if is_dead:
		return
	hp -= amount
	_flash_timer = 0.08
	sprite.modulate = Color(2.2, 2.2, 2.2)
	AudioManager.play_sfx("hit", -10.0, 1.35)
	if hp <= 0.0:
		is_dead = true
		_drop_reward()
		queue_free()


func _drop_reward() -> void:
	if _pickups_node == null or not is_instance_valid(_pickups_node):
		return
	var p: Area2D = PICKUP_SCENE.instantiate()
	_pickups_node.add_child(p)
	p.global_position = global_position
	var r: float = randf()
	if r < 0.40:
		# 40% 全图吸铁石
		p.setup(2, 1)
	elif r < 0.78:
		# 38% 回血饭团
		p.setup(1, 30)
	else:
		# 22% 清屏特摄炸弹
		p.setup(3, 180)
