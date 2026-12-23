extends CharacterBody2D

## 通用敌人控制器：4类细分小怪（普通/高速卓帕卡布拉/远程射线/自爆德比）+ 甘奈/甜花/制作人 Boss AI

signal died(enemy: Node2D)
signal boss_hp_changed(enemy: Node2D, current_hp: float, max_hp: float)
signal boss_special_event(event_name: String, payload: Dictionary)

const PICKUP_SCENE: PackedScene = preload("res://scenes/pickup.tscn")
const DAMAGE_NUM_SCENE: PackedScene = preload("res://scenes/damage_number.tscn")
const PROJECTILE_SCENE: PackedScene = preload("res://scenes/projectile.tscn")

# 甘奈「击鼓应援」全局小怪加速 Buff & 无限模式禁小怪掉回血开关
static var drum_buff_timer: float = 0.0
static var endless_no_heal_drops: bool = false

var enemy_id: String = "debitaro"
var enemy_name: String = "小德比太郎"
var behavior: String = "normal"
var max_hp: float = 30.0
var hp: float = 30.0
var move_speed: float = 95.0
var contact_damage: float = 8.0
var exp_reward: int = 10
var is_elite: bool = false
var is_boss: bool = false
var is_shiny: bool = false
var is_dead: bool = false

var _player: Node2D = null
var _pickups_node: Node2D = null
var _effects_node: Node2D = null
var _projectiles_node: Node2D = null
var _difficulty: float = 1.0
var _sprite_path: String = "res://assets/sprites/debitaro.png"
var _base_scale: float = 1.0

var _knockback_vel: Vector2 = Vector2.ZERO
var _external_vel: Vector2 = Vector2.ZERO
var _flash_timer: float = 0.0
var _contact_cd: float = 0.0
var _hop_time: float = 0.0
var _slow_timer: float = 0.0
var _slow_mult: float = 1.0

# 远程小怪 & 自爆小怪状态
var _ranged_cd: float = 1.8
var _fuse_active: bool = false
var _fuse_timer: float = 0.80

# Boss 技能状态
var _boss_skill_timer: float = 2.8
var _boss_skill_idx: int = 0
var _teleport_pending: bool = false
var _teleport_timer: float = 0.0
var _teleport_target: Vector2 = Vector2.ZERO
var _charm_timer: float = 0.0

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
	behavior = data.get("behavior", "normal")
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


func make_shiny_elite() -> void:
	is_shiny = true
	is_elite = true
	max_hp *= 2.8
	hp = max_hp
	move_speed *= 1.22
	contact_damage *= 1.35
	exp_reward = maxi(exp_reward * 3, 45)
	_base_scale *= 1.42
	scale = Vector2(_base_scale, _base_scale)
	hp_bar_bg.visible = true
	_update_hp_bar()


func apply_slow(mult: float, duration: float) -> void:
	_slow_mult = minf(_slow_mult, mult) if _slow_timer > 0.0 else mult
	_slow_timer = maxf(_slow_timer, duration)


func apply_external_force(force: Vector2) -> void:
	if is_boss:
		return
	_external_vel += force


func _draw() -> void:
	# 自爆德比炸弹红色预警圈
	if _fuse_active and not is_dead:
		var prog: float = 1.0 - clampf(_fuse_timer / 0.80, 0.0, 1.0)
		var r: float = 115.0 / maxf(_base_scale, 0.1)
		draw_circle(Vector2.ZERO, r * prog, Color(1.0, 0.22, 0.22, 0.28))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 36, Color(1.0, 0.30, 0.25, 0.92), 3.0)


func _physics_process(delta: float) -> void:
	if is_dead or _player == null or not is_instance_valid(_player):
		return

	if _slow_timer > 0.0:
		_slow_timer -= delta
		if _slow_timer <= 0.0:
			_slow_mult = 1.0

	if _contact_cd > 0.0:
		_contact_cd -= delta

	# 颜色状态（受击闪白 > 自爆闪烁 > 制作人 Charming > 凛世减速蓝 > 甘奈击鼓金）
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			sprite.modulate = Color.WHITE
	elif _fuse_active:
		sprite.modulate = Color(1.6, 0.35, 0.35) if int(_fuse_timer * 20.0) % 2 == 0 else Color(1.5, 1.3, 0.5)
	elif _charm_timer > 0.0:
		sprite.modulate = Color(1.25, 1.05, 0.72)
	elif _slow_timer > 0.0:
		sprite.modulate = Color(0.62, 0.84, 1.25)
	elif not is_boss and drum_buff_timer > 0.0:
		sprite.modulate = Color(1.22, 1.05, 0.68)
	elif is_shiny:
		var glow: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.015)
		sprite.modulate = Color(1.25 + 0.25 * glow, 1.08 + 0.22 * glow, 0.72 + 0.35 * glow)
	else:
		sprite.modulate = Color.WHITE

	var to_player: Vector2 = _player.global_position - global_position
	var dist: float = to_player.length()
	var dir: Vector2 = to_player / maxf(dist, 0.001)

	var drum_mult: float = 1.45 if (not is_boss and drum_buff_timer > 0.0) else 1.0
	var cur_speed: float = move_speed * _slow_mult * drum_mult
	var move_vel: Vector2 = dir * cur_speed

	# 分化行为 AI
	match behavior:
		"fast":
			# 卓帕卡布拉：高速蛇形扑击！
			var perp := Vector2(-dir.y, dir.x)
			move_vel = (dir + perp * sin(_hop_time * 0.9) * 0.42).normalized() * cur_speed
		"ranged":
			# 特摄射线怪人：保持 270~320px 距离停步射击
			if dist < 240.0:
				move_vel = -dir * (cur_speed * 0.65)
			elif dist <= 320.0:
				move_vel = Vector2.ZERO
			_ranged_cd -= delta * drum_mult
			if _ranged_cd <= 0.0 and dist <= 460.0:
				_ranged_cd = 2.45
				_fire_enemy_orb(dir, 260.0, 10.0)
		"bomber":
			# 自爆德比炸弹：靠近到 95px 内开始引信倒计时
			if not _fuse_active and dist <= 95.0:
				_fuse_active = true
				_fuse_timer = 0.80
				AudioManager.play_sfx("boss_warn", -12.0, 1.8)
			if _fuse_active:
				move_vel = Vector2.ZERO
				_fuse_timer -= delta
				var swell: float = 1.0 + (0.80 - _fuse_timer) * 0.45
				visual.scale = Vector2(swell, swell)
				queue_redraw()
				if _fuse_timer <= 0.0:
					_explode_self()
					return
		"boss_amana":
			_process_amana_ai(delta, dir)
		"boss_tenka":
			_process_tenka_ai(delta, dir)
		"boss_producer":
			_process_producer_ai(delta, dir)
			if _charm_timer > 0.0:
				move_vel = dir * (cur_speed * 0.25)

	var sep: Vector2 = _compute_separation()
	_knockback_vel = _knockback_vel.lerp(Vector2.ZERO, 10.0 * delta)
	_external_vel = _external_vel.lerp(Vector2.ZERO, 8.0 * delta)
	velocity = move_vel + sep + _knockback_vel + _external_vel
	move_and_slide()

	var limit: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(28.0, 28.0)
	global_position.x = clampf(global_position.x, -limit.x, limit.x)
	global_position.y = clampf(global_position.y, -limit.y, limit.y)

	if absf(dir.x) > 0.05:
		sprite.flip_h = dir.x > 0.0
	_hop_time += delta * (14.0 if behavior == "fast" else (8.5 if is_boss else 11.0))
	visual.position.y = -absf(sin(_hop_time)) * (8.0 if behavior == "fast" else 6.0)
	visual.rotation = sin(_hop_time) * 0.08

	if _contact_cd <= 0.0 and not _fuse_active:
		for body in hitbox.get_overlapping_bodies():
			if body.is_in_group("player") and body.has_method("take_damage"):
				body.take_damage(contact_damage)
				_contact_cd = 0.55
				break


func _fire_enemy_orb(dir: Vector2, spd: float, dmg: float) -> void:
	if _projectiles_node == null or not is_instance_valid(_projectiles_node):
		return
	var p: Area2D = PROJECTILE_SCENE.instantiate()
	_projectiles_node.add_child(p)
	p.global_position = global_position + dir * 24.0
	p.configure({
		"mode": p.Mode.ENEMY_SHOT,
		"texture": "res://assets/sprites/proj_dark_orb.png",
		"damage": dmg,
		"speed": spd,
		"direction": dir,
		"lifetime": 3.0,
		"scale": 0.95,
		"radius": 14.0,
		"spin_speed": 5.0,
	})
	AudioManager.play_sfx("blaster", -12.0, 0.72)


func _explode_self() -> void:
	is_dead = true
	AudioManager.play_sfx("sword", -4.0, 0.55)
	if _effects_node != null and is_instance_valid(_effects_node):
		var fx := Sprite2D.new()
		fx.texture = load("res://assets/sprites/fx_ult_ring.png")
		fx.global_position = global_position
		fx.scale = Vector2(0.3, 0.3)
		fx.modulate = Color(1.0, 0.35, 0.25, 0.95)
		fx.z_index = 8
		_effects_node.add_child(fx)
		var tw := fx.create_tween().set_parallel(true)
		tw.tween_property(fx, "scale", Vector2(1.15, 1.15), 0.26)
		tw.tween_property(fx, "modulate:a", 0.0, 0.28)
		tw.chain().tween_callback(fx.queue_free)
	if _player != null and is_instance_valid(_player):
		if _player.global_position.distance_to(global_position) <= 120.0:
			_player.take_damage(contact_damage)
			if _player.has_method("apply_external_force"):
				var push: Vector2 = (_player.global_position - global_position).normalized() * 340.0
				_player.apply_external_force(push)
	died.emit(self)
	queue_free()


func _process_amana_ai(delta: float, dir: Vector2) -> void:
	_boss_skill_timer -= delta
	if _boss_skill_timer > 0.0:
		return
	_boss_skill_timer = 3.4
	_boss_skill_idx = (_boss_skill_idx + 1) % 2

	if _boss_skill_idx == 1:
		# 甘奈技能 1：掀起飓风（3道旋转粉白龙卷风，击中推飞果穗并造成伤害）
		if _projectiles_node != null and is_instance_valid(_projectiles_node):
			for i in range(-1, 2):
				var shot_dir: Vector2 = dir.rotated(i * 0.32)
				var p: Area2D = PROJECTILE_SCENE.instantiate()
				_projectiles_node.add_child(p)
				p.global_position = global_position + shot_dir * 38.0
				p.configure({
					"mode": p.Mode.ENEMY_SHOT,
					"texture": "res://assets/sprites/fx_tornado.png",
					"damage": 14.0,
					"speed": 275.0,
					"direction": shot_dir,
					"lifetime": 3.4,
					"scale": 1.2,
					"radius": 34.0,
					"is_tornado": true,
					"wind_push": 420.0,
				})
		AudioManager.play_sfx("scythe", -4.0, 0.78)
		boss_special_event.emit("banner", {"text": "★ 甘奈掀起粉色飓风！ ★"})
	else:
		# 甘奈技能 2：击鼓应援（全场小怪移速与攻速 +45% 持续 5 秒！）
		drum_buff_timer = 5.0
		AudioManager.play_sfx("boss_warn", -6.0, 1.25)
		boss_special_event.emit("amana_drum", {"pos": global_position})


func _process_tenka_ai(delta: float, _dir: Vector2) -> void:
	_boss_skill_timer -= delta
	if _boss_skill_timer > 0.0:
		return
	_boss_skill_timer = 4.3
	_boss_skill_idx = (_boss_skill_idx + 1) % 2

	if _boss_skill_idx == 1:
		# 甜花技能 1：关灯限制视野（持续 6 秒！）
		AudioManager.play_sfx("rod", -4.0, 0.55)
		boss_special_event.emit("tenka_lights_out", {"duration": 6.0})
	else:
		# 甜花技能 2：召唤大量德比太郎！
		AudioManager.play_sfx("levelup", -6.0, 0.72)
		boss_special_event.emit("tenka_summon", {"pos": global_position})


func _process_producer_ai(delta: float, dir: Vector2) -> void:
	if _charm_timer > 0.0:
		_charm_timer -= delta

	if _teleport_pending:
		_teleport_timer -= delta
		if _teleport_timer <= 0.0:
			_teleport_pending = false
			global_position = _teleport_target
			_flash_timer = 0.20
			sprite.modulate = Color(2.0, 2.0, 1.2)
			AudioManager.play_sfx("dagger", -4.0, 0.65)
		return

	_boss_skill_timer -= delta
	if _boss_skill_timer > 0.0:
		return
	_boss_skill_timer = 3.0
	_boss_skill_idx = (_boss_skill_idx + 1) % 3

	match _boss_skill_idx:
		0:
			# 制作人技能 1：预判瞬移到果穗前进路径正前方（带 0.5s 红色落点预警）
			var aim_dir: Vector2 = _player.facing_dir if _player.get("facing_dir") != null else -dir
			var target: Vector2 = _player.global_position + aim_dir.normalized() * 175.0
			var lim: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(60.0, 60.0)
			target.x = clampf(target.x, -lim.x, lim.x)
			target.y = clampf(target.y, -lim.y, lim.y)
			_teleport_target = target
			_teleport_pending = true
			_teleport_timer = 0.50
			boss_special_event.emit("producer_teleport_warn", {"pos": target})
		1:
			# 制作人技能 2：发射 7 张名片扇形弹幕
			if _projectiles_node != null and is_instance_valid(_projectiles_node):
				for i in range(-3, 4):
					var shot_dir: Vector2 = dir.rotated(i * 0.19)
					var p: Area2D = PROJECTILE_SCENE.instantiate()
					_projectiles_node.add_child(p)
					p.global_position = global_position + shot_dir * 32.0
					p.configure({
						"mode": p.Mode.ENEMY_SHOT,
						"texture": "res://assets/sprites/proj_card.png",
						"damage": 12.0,
						"speed": 310.0,
						"direction": shot_dir,
						"lifetime": 3.0,
						"scale": 1.15,
						"radius": 16.0,
						"spin_speed": 9.0,
						"root_duration": 1.1,
					})
			AudioManager.play_sfx("dagger", -4.0, 0.78)
		2:
			# 制作人技能 3：发动 Charming，将果穗、小怪和经验全部吸向自己身边！
			_charm_timer = 3.0
			AudioManager.play_sfx("rod", -3.0, 0.92)
			boss_special_event.emit("producer_charm", {"boss": self, "duration": 3.0})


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
	_knockback_vel = knockback_vec * (0.14 if is_boss else (0.45 if is_elite else 1.0))

	AudioManager.play_sfx("hit", -11.0, randf_range(0.92, 1.12))
	_spawn_damage_number(final_dmg, color)
	_update_hp_bar()
	if is_boss:
		boss_hp_changed.emit(self, maxf(0.0, hp), max_hp)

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

	var can_drop_heal: bool = is_boss or (not endless_no_heal_drops and (is_elite or randf() < 0.01))
	if can_drop_heal:
		var heal_item: Area2D = PICKUP_SCENE.instantiate()
		_pickups_node.add_child(heal_item)
		heal_item.global_position = global_position + Vector2(18.0, -8.0)
		heal_item.setup(1, 30 if is_boss else 25)
