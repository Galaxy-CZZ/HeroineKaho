extends Node2D

## 放クラ 4 位支援伙伴管理器：实体徽章伴飞果穗身边，定时发动专属支援技

signal support_triggered(text: String)

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/projectile.tscn")

var supports: Dictionary = {}   # support_id -> level (1..3)
var _cooldowns: Dictionary = {}
var _max_cooldowns: Dictionary = {}
var _sprites: Dictionary = {}   # support_id -> Sprite2D
var _orbit_time: float = 0.0

var _player: Node2D
var _projectiles_node: Node2D
var _effects_node: Node2D


func setup(player_ref: Node2D, projectiles_node: Node2D, effects_node: Node2D) -> void:
	_player = player_ref
	_projectiles_node = projectiles_node
	_effects_node = effects_node
	supports.clear()
	_cooldowns.clear()
	_max_cooldowns.clear()
	for s in _sprites.values():
		if is_instance_valid(s):
			s.queue_free()
	_sprites.clear()


func add_or_upgrade(support_id: String) -> void:
	if not GameData.SUPPORTS.has(support_id):
		return
	var cur: int = int(supports.get(support_id, 0))
	supports[support_id] = mini(cur + 1, int(GameData.SUPPORTS[support_id]["max_level"]))
	if not _cooldowns.has(support_id):
		_cooldowns[support_id] = 1.2 # 刚招募很快发动一次，让玩家立刻感受到支援！
		_max_cooldowns[support_id] = 1.2
	if not _sprites.has(support_id):
		var sp := Sprite2D.new()
		var data: Dictionary = GameData.SUPPORTS[support_id]
		if ResourceLoader.exists(data["icon"]):
			sp.texture = load(data["icon"])
		sp.scale = Vector2(0.46, 0.46)
		sp.z_index = 6
		add_child(sp)
		_sprites[support_id] = sp


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _player.get("is_dead"):
		return

	_orbit_time += delta * 1.85
	var ids: Array = supports.keys()
	var n: int = ids.size()
	for i in range(n):
		var sid: String = ids[i]
		# 伴飞环绕位置
		if _sprites.has(sid) and is_instance_valid(_sprites[sid]):
			var ang: float = _orbit_time + TAU * float(i) / float(max(n, 1))
			var sp: Sprite2D = _sprites[sid]
			sp.position = Vector2(cos(ang) * 66.0, sin(ang) * 48.0 - 16.0)
			sp.position.y += sin(_orbit_time * 3.0 + i) * 4.0

		# 支援技能冷却
		_cooldowns[sid] = float(_cooldowns.get(sid, 0.0)) - delta
		if _cooldowns[sid] <= 0.0:
			var lvl: int = int(supports[sid])
			var base_cd: float = float(GameData.SUPPORTS[sid]["cooldown"])
			var next_cd: float = maxf(2.4, base_cd * pow(0.86, lvl - 1))
			_cooldowns[sid] = next_cd
			_max_cooldowns[sid] = next_cd
			_activate_support(sid, lvl)


func get_cooldown_ratios() -> Dictionary:
	var res: Dictionary = {}
	for sid in supports.keys():
		var max_cd: float = maxf(float(_max_cooldowns.get(sid, 1.0)), 0.01)
		var left: float = clampf(float(_cooldowns.get(sid, 0.0)), 0.0, max_cd)
		res[sid] = 1.0 - (left / max_cd)
	return res


func _activate_support(sid: String, lvl: int) -> void:
	var dmg_mult: float = _player.get_damage_mult()
	var origin: Vector2 = _player.global_position
	if _sprites.has(sid) and is_instance_valid(_sprites[sid]):
		var sp: Sprite2D = _sprites[sid] as Sprite2D
		origin = sp.global_position
		# 发动技能时小弹一下
		var tw: Tween = sp.create_tween()
		tw.tween_property(sp, "scale", Vector2(0.60, 0.60), 0.12)
		tw.tween_property(sp, "scale", Vector2(0.46, 0.46), 0.18)

	match sid:
		"chiyoko":
			# 园田智代子：回血 + 粉色甜蜜冲击波
			var heal_amt: float = 8.0 + lvl * 2.0
			_player.heal(heal_amt)
			AudioManager.play_sfx("heal", -7.0, 1.1)
			_spawn_ring_fx(_player.global_position, 1.8 + lvl * 0.25, Color(1.0, 0.48, 0.78, 0.9))
			var dmg: float = (26.0 + lvl * 12.0) * dmg_mult
			_aoe_hit(_player.global_position, 190.0 + lvl * 25.0, dmg, 180.0, Color(1.0, 0.55, 0.82), 0.0)

		"juri":
			# 西城树里：向最近敌人发射高伤金色烈焰冲击波并强击退
			var target: Node2D = _find_nearest_enemy(560.0)
			var dir: Vector2 = _player.facing_dir
			if target != null:
				dir = (target.global_position - origin).normalized()
			var count: int = 1 if lvl < 3 else 2
			for i in range(count):
				var shot_dir: Vector2 = dir.rotated((i - (count - 1) * 0.5) * 0.22)
				var p: Area2D = PROJECTILE_SCENE.instantiate()
				_projectiles_node.add_child(p)
				p.global_position = origin
				p.configure({
					"mode": p.Mode.LINEAR,
					"texture": "res://assets/sprites/proj_slash.png",
					"damage": (42.0 + lvl * 18.0) * dmg_mult,
					"speed": 560.0,
					"direction": shot_dir,
					"pierce": 5 + lvl,
					"lifetime": 0.65,
					"scale": 1.1 + lvl * 0.12,
					"radius": 44.0,
					"color": Color(1.0, 0.85, 0.22),
					"tint": Color(1.0, 0.88, 0.30),
					"knockback": 320.0,
				})
			AudioManager.play_sfx("sword", -6.0, 0.88)

		"rinze":
			# 杜野凛世：发射和风冰蓝扇形弹幕并大幅减速周围敌人 45%
			var target: Node2D = _find_nearest_enemy(560.0)
			var base_dir: Vector2 = _player.facing_dir
			if target != null:
				base_dir = (target.global_position - origin).normalized()
			var count: int = 2 + lvl
			for i in range(count):
				var shot_dir: Vector2 = base_dir.rotated((i - (count - 1) * 0.5) * 0.26)
				var p: Area2D = PROJECTILE_SCENE.instantiate()
				_projectiles_node.add_child(p)
				p.global_position = origin
				p.configure({
					"mode": p.Mode.LINEAR,
					"texture": "res://assets/sprites/proj_laser.png",
					"damage": (20.0 + lvl * 10.0) * dmg_mult,
					"speed": 520.0,
					"direction": shot_dir,
					"pierce": 3,
					"lifetime": 1.1,
					"scale": 1.05,
					"radius": 22.0,
					"color": Color(0.35, 0.72, 1.0),
					"tint": Color(0.45, 0.78, 1.0),
					"knockback": 80.0,
				})
			_spawn_ring_fx(_player.global_position, 2.2, Color(0.35, 0.72, 1.0, 0.75))
			_aoe_hit(_player.global_position, 270.0 + lvl * 30.0, (12.0 + lvl * 6.0) * dmg_mult, 60.0, Color(0.45, 0.82, 1.0), 3.5 + lvl * 0.5)
			AudioManager.play_sfx("rod", -8.0, 1.25)

		"natsuha":
			# 有栖川夏叶：赋予果穗绿光增伤/攻速特训 Buff + 横扫近身敌人
			if _player.has_method("apply_natsuha_buff"):
				_player.apply_natsuha_buff(3.2 + lvl * 0.6, 0.25 + lvl * 0.08)
			_spawn_ring_fx(_player.global_position, 2.0, Color(0.28, 0.92, 0.52, 0.85))
			_aoe_hit(_player.global_position, 210.0 + lvl * 20.0, (28.0 + lvl * 12.0) * dmg_mult, 240.0, Color(0.30, 0.92, 0.55), 0.0)
			AudioManager.play_sfx("scythe", -7.0, 1.15)


func _aoe_hit(center: Vector2, radius: float, damage: float, kb: float, col: Color, slow_dur: float) -> void:
	var r2: float = radius * radius
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or e.get("is_dead"):
			continue
		if e.global_position.distance_squared_to(center) <= r2:
			if e.has_method("take_damage"):
				var dir: Vector2 = (e.global_position - center).normalized()
				e.take_damage(damage, dir * kb, col)
			if slow_dur > 0.0 and e.has_method("apply_slow"):
				e.apply_slow(0.55, slow_dur)


func _spawn_ring_fx(pos: Vector2, target_s: float, tint: Color) -> void:
	if _effects_node == null or not is_instance_valid(_effects_node):
		return
	var fx := Sprite2D.new()
	fx.texture = load("res://assets/sprites/fx_ult_ring.png")
	fx.global_position = pos
	fx.scale = Vector2(0.25, 0.25)
	fx.modulate = tint
	fx.z_index = 4
	_effects_node.add_child(fx)
	var tw := fx.create_tween().set_parallel(true)
	tw.tween_property(fx, "scale", Vector2(target_s, target_s), 0.32).set_ease(Tween.EASE_OUT)
	tw.tween_property(fx, "modulate:a", 0.0, 0.35)
	tw.chain().tween_callback(fx.queue_free)


func _find_nearest_enemy(max_dist: float) -> Node2D:
	var best: Node2D = null
	var best_d2: float = max_dist * max_dist
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or e.get("is_dead"):
			continue
		var d2: float = _player.global_position.distance_squared_to(e.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best = e
	return best
