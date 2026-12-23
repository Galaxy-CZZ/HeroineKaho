extends Area2D

## 掉落物：经验宝石、回血饭团、全图吸铁石、特摄清屏炸弹

enum PickupType { EXP, HEAL, MAGNET, BOMB }

@export var pickup_type: PickupType = PickupType.EXP
@export var value: int = 10

var _target: Node2D = null
var _pull_speed: float = 120.0
var _bob_time: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	add_to_group("pickups")
	_bob_time = randf() * TAU
	_apply_visual()


func setup(p_type: int, p_value: int) -> void:
	pickup_type = p_type as PickupType
	value = p_value
	if is_node_ready():
		_apply_visual()


func _apply_visual() -> void:
	if pickup_type == PickupType.HEAL:
		var tex := load("res://assets/sprites/pickup_heal.png")
		if tex:
			sprite.texture = tex
		sprite.modulate = Color.WHITE
		sprite.scale = Vector2(0.88, 0.88)
	elif pickup_type == PickupType.MAGNET:
		var tex := load("res://assets/sprites/pickup_magnet.png")
		if tex:
			sprite.texture = tex
		sprite.modulate = Color.WHITE
		sprite.scale = Vector2(0.95, 0.95)
	elif pickup_type == PickupType.BOMB:
		var tex := load("res://assets/sprites/pickup_bomb.png")
		if tex:
			sprite.texture = tex
		sprite.modulate = Color.WHITE
		sprite.scale = Vector2(0.95, 0.95)
	else:
		var tex := load("res://assets/sprites/pickup_exp.png")
		if tex:
			sprite.texture = tex
		if value >= 60:
			sprite.modulate = Color(1.0, 0.35, 0.65)
			sprite.scale = Vector2(1.05, 1.05)
		elif value >= 20:
			sprite.modulate = Color(0.35, 0.95, 0.55)
			sprite.scale = Vector2(0.85, 0.85)
		else:
			sprite.modulate = Color(0.35, 0.80, 1.0)
			sprite.scale = Vector2(0.72, 0.72)


func attract_to(player: Node2D) -> void:
	_target = player


func _physics_process(delta: float) -> void:
	_bob_time += delta * 5.0
	sprite.position.y = sin(_bob_time) * 3.0

	if _target != null and is_instance_valid(_target):
		_pull_speed = minf(_pull_speed + 980.0 * delta, 780.0)
		var dir: Vector2 = (_target.global_position - global_position).normalized()
		global_position += dir * _pull_speed * delta
		if global_position.distance_squared_to(_target.global_position) < 26.0 * 26.0:
			_collect(_target)


func _collect(player: Node2D) -> void:
	if pickup_type == PickupType.HEAL:
		if player.has_method("heal"):
			player.heal(float(value))
		AudioManager.play_sfx("heal", -5.0)
	elif pickup_type == PickupType.MAGNET:
		for item in get_tree().get_nodes_in_group("pickups"):
			if item != self and is_instance_valid(item) and item.get("pickup_type") == PickupType.EXP:
				item.attract_to(player)
		AudioManager.play_sfx("levelup", -6.0, 1.25)
	elif pickup_type == PickupType.BOMB:
		if player.has_method("trigger_bomb_blast"):
			player.trigger_bomb_blast(float(value))
		AudioManager.play_sfx("boss_warn", -5.0, 1.4)
	else:
		if player.has_method("add_exp"):
			player.add_exp(value)
		AudioManager.play_exp_pickup()
	queue_free()
