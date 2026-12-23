extends CharacterBody2D

## 通用敌人控制器：小德比太郎、特摄杂兵、巨型德比太郎精英、制作人（P）Boss

signal died(enemy: Node2D)
signal boss_hp_changed(current_hp: float, max_hp: float)

const PICKUP_SCENE: PackedScene = preload("res://scenes/pickup.tscn")
const DAMAGE_NUM_SCENE: PackedScene = preload("res://scenes/damage_number.tscn")
const PROJECTILE_SCENE: PackedScene = preload("res://scenes/projectile.tscn")

var enemy_id: String = "debitaro"
var enemy_name: String = "小德比太郎"
var max_hp: float = 30.0
var hp: float = 30.0
var move_speed: float = 95.0
var contact_damage: float = 8.0
var exp_reward: int = 10
var is_elite: bool = false
var is_boss: bool = false
var is_dead: bool = false

var _player: Node2D = null
var _pickups_node: Node2D = null
var _effects_node: Node2D = null
var _projectiles_node: Node2D = null
var _difficulty: float = 1.0
var _sprite_path: String = "res://assets/sprites/debitaro.png"
var _base_scale: float = 1.0

var _knockback_vel: Vector2 = Vector2.ZERO
var _flash_timer: float = 0.0
var _contact_cd: float = 0.0
var _hop_time: float = 0.0

# Boss AI
var _boss_skill_timer: float = 3.2
var _boss_skill_toggle: bool = false
var _boss_dash_timer: float = 0.0
var _boss_dash_dir: Vector2 = Vector2.ZERO

@onready var visual: Node2D = $Visual
@onready var sprite: Sprite2D = $Visual/Sprite2D
@onready var hitbox: Area2D = $Hitbox
@onready var hp_bar_bg: ColorRect = $HpBarBg
@onready var hp_bar_fill: ColorRect = $HpBarBg/HpBarFill


func _ready() -> void:
	add_to_group("enemies")
	_hop_time = randf() * TAU
	_apply_config()


func setup(
	p_enemy_id: String,
	player_ref: Node2D,
	difficulty_mult: float,
	pickups_node: Node2D,
	effects_node: Node2D,
	projectiles_node: Node2D
) -> void:
	enemy_id = p_enemy_id
	_player = player_ref
	_difficulty = difficulty_mult
	_pickups_node = pickups_node
	_effects_node = effects_node
	_projectiles_node = projectiles_node
	if is_node_ready():
		_apply_config()


func _apply_config() -> void:
	var data: Dictionary = GameData.ENEMIES.get(enemy_id, GameData.ENEMIES["debitaro"])
	enemy_name = data["name"]
	_sprite_path = data["sprite"]
	max_hp = float(data["max_hp"]) * _difficulty
	hp = max_hp
	move_speed = float(data["speed"])
	contact_damage = float(data["damage"])
	exp_reward = int(data["exp"])
	_base_scale = float(data["scale"])
	is_elite = bool(data["is_elite"])
	is_boss = bool(data["is_boss"])

	if ResourceLoader.exists(_sprite_path):
		sprite.texture = load(_sprite_path)
	scale = Vector2(_base_scale, _base_scale)
	hp_bar_bg.visible = is_elite or is_boss
	_update_hp_bar()


func _physics_process(delta: float) -> void:
	if is_dead or _player == null or not is_instance_valid(_player):
		return

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			sprite.modulate = Color.WHITE

	if _contact_cd > 0.0:
		_contact_cd -= delta

	# 追击方向
	var to_player: Vector2 = _player.global_position - global_position
	var dist: float = to_player.length()
	var dir: Vector2 = to_player / maxf(dist, 0.001)

	# 制作人 Boss 专属技能（名片扇形弹幕 / 日程表冲刺）
	if is_boss:
		_process_boss_ai(delta, dir)

	var move_vel: Vector2
	if _boss_dash_timer > 0.0:
		_boss_dash_timer -= delta
		move_vel = _boss_dash_dir * (move_speed * 2.9)
	else:
		move_vel = dir * move_speed

	# 轻量级软分离，防止小怪完全叠成一个点
	var sep: Vector2 = _compute_separation()
	_knockback_vel = _knockback_vel.lerp(Vector2.ZERO, 10.0 * delta)
	velocity = move_vel + sep + _knockback_vel
	move_and_slide()

	var limit: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(24.0, 24.0)
	global_position.x = clampf(global_position.x, -limit.x, limit.x)
	global_position.y = clampf(global_position.y, -limit.y, limit.y)

	# Q版弹跳与朝向（原图小怪朝左，向右走时 flip_h = true）
	if absf(dir.x) > 0.05:
		sprite.flip_h = dir.x > 0.0
	_hop_time += delta * (11.0 if not is_boss else 8.5)
	visual.position.y = -absf(sin(_hop_time)) * 6.5
	visual.rotation = sin(_hop_time) * 0.08

	# 接触玩家伤害判定
	if _contact_cd <= 0.0:
		for body in hitbox.get_overlapping_bodies():
			if body.is_in_group("player") and body.has_method("take_damage"):
				body.take_damage(contact_damage)
				_contact_cd = 0.55
				break


func _process_boss_ai(delta: float, dir_to_player: Vector2) -> void:
	_boss_skill_timer -= delta
	if _boss_skill_timer > 0.0:
		return
	_boss_skill_timer = 3.4
	_boss_skill_toggle = not _boss_skill_toggle

	if _boss_skill_toggle:
		# 技能 1：撒出 5 张制作人名片扇形弹幕
		if _projectiles_node != null and is_instance_valid(_projectiles_node):
			for i in range(-2, 3):
				var shot_dir: Vector2 = dir_to_player.rotated(i * 0.22)
				var p: Area2D = PROJECTILE_SCENE.instantiate()
				_projectiles_node.add_child(p)
				p.global_position = global_position + shot_dir * 32.0
				p.configure({
					"mode": p.Mode.ENEMY_SHOT,
					"texture": "res://assets/sprites/proj_card.png",
					"damage": 14.0,
					"speed": 300.0,
					"direction": shot_dir,
					"lifetime": 3.0,
					"scale": 1.15,
					"radius": 16.0,
					"spin_speed": 8.0,
				})
			AudioManager.play_sfx("dagger", -5.0, 0.78)
	else:
		# 技能 2：日程表高速冲刺
		_boss_dash_dir = dir_to_player
		_boss_dash_timer = 0.55
		sprite.modulate = Color(1.3, 0.85, 0.45)
		_flash_timer = 0.45
		AudioManager.play_sfx("sword", -5.0, 0.7)


func _compute_separation() -> Vector2:
	var push: Vector2 = Vector2.ZERO
	var checked: int = 0
	var min_d2: float = 34.0 * 34.0
	for other in get_tree().get_nodes_in_group("enemies"):
		if other == self or not is_instance_valid(other):
			continue
		var diff: Vector2 = global_position - other.global_position
		var d2: float = diff.length_squared()
		if d2 > 0.01 and d2 < min_d2:
			push += diff.normalized() * 68.0
			checked += 1
			if checked >= 4:
				break
	return push


func take_damage(amount: float, knockback_vec: Vector2, color: Color = Color.WHITE) -> void:
	if is_dead:
		return
	var final_dmg: int = maxi(1, int(round(amount)))
	hp -= float(final_dmg)
	_flash_timer = 0.1
	sprite.modulate = Color(2.4, 2.4, 2.4)
	_knockback_vel = knockback_vec * (0.18 if is_boss else (0.45 if is_elite else 1.0))

	AudioManager.play_sfx("hit", -11.0, randf_range(0.92, 1.12))
	_spawn_damage_number(final_dmg, color)
	_update_hp_bar()
	if is_boss:
		boss_hp_changed.emit(maxf(0.0, hp), max_hp)

	if hp <= 0.0:
		_die()


func _update_hp_bar() -> void:
	if not hp_bar_bg.visible:
		return
	var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	hp_bar_fill.size.x = 56.0 * ratio


func _spawn_damage_number(amount: int, color: Color) -> void:
	if _effects_node == null or not is_instance_valid(_effects_node):
		return
	var num: Node2D = DAMAGE_NUM_SCENE.instantiate()
	_effects_node.add_child(num)
	num.global_position = global_position + Vector2(randf_range(-14.0, 14.0), -26.0)
	num.setup(amount, color, amount >= 40)


func _die() -> void:
	is_dead = true
	_drop_loot()
	died.emit(self)
	queue_free()


func _drop_loot() -> void:
	if _pickups_node == null or not is_instance_valid(_pickups_node):
		return
	var gem: Area2D = PICKUP_SCENE.instantiate()
	_pickups_node.add_child(gem)
	gem.global_position = global_position
	gem.setup(0, exp_reward)

	# 精英怪必掉回血饭团，普通怪 4% 概率掉落
	if is_elite or randf() < 0.04:
		var heal_item: Area2D = PICKUP_SCENE.instantiate()
		_pickups_node.add_child(heal_item)
		heal_item.global_position = global_position + Vector2(18.0, -8.0)
		heal_item.setup(1, 25)
