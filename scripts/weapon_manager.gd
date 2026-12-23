extends Node2D

## Justice V 武器管理器：5种英雄武器自动攻击、升级与超武进化

signal loadout_changed()

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/projectile.tscn")

var weapons: Dictionary = {}   # weapon_id -> level (1..5)
var evolved: Dictionary = {}   # weapon_id -> bool
var passives: Dictionary = {}  # passive_id -> level (1..5)

var _cooldowns: Dictionary = {}
var _player: Node2D
var _projectiles_container: Node2D


func setup(player_ref: Node2D, projectiles_node: Node2D) -> void:
	_player = player_ref
	_projectiles_container = projectiles_node
	weapons.clear()
	evolved.clear()
	passives.clear()
	_cooldowns.clear()
	# 开局赠送 Lv.1 正义之剑
	weapons["sword"] = 1
	_cooldowns["sword"] = 0.25
	loadout_changed.emit()


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _player.get("is_dead"):
		return
	if _projectiles_container == null or not is_instance_valid(_projectiles_container):
		return

	var cd_mult: float = _player.get_cooldown_mult()
	for wid in weapons.keys():
		_cooldowns[wid] = float(_cooldowns.get(wid, 0.0)) - delta
		if _cooldowns[wid] <= 0.0:
			var base_cd: float = _fire_weapon(wid, int(weapons[wid]), bool(evolved.get(wid, false)))
			_cooldowns[wid] = maxf(0.18, base_cd * cd_mult)


func _fire_weapon(wid: String, lvl: int, is_evolved: bool) -> float:
	var data: Dictionary = GameData.WEAPONS[wid]
	var dmg_mult: float = _player.get_damage_mult()
	var dmg: float = float(data["base_damage"]) * (1.0 + (lvl - 1) * 0.26) * (1.55 if is_evolved else 1.0) * dmg_mult
	var cd: float = float(data["base_cooldown"]) * pow(0.93, lvl - 1) * (0.78 if is_evolved else 1.0)
	var col: Color = data["hero_color"]

	match wid:
		"sword":
			_fire_sword(lvl, is_evolved, dmg, col)
		"blaster":
			_fire_blaster(lvl, is_evolved, dmg, col)
		"dagger":
			_fire_dagger(lvl, is_evolved, dmg, col)
		"scythe":
			_fire_scythe(lvl, is_evolved, dmg, col)
		"rod":
			_fire_rod(lvl, is_evolved, dmg, col)

	AudioManager.play_sfx(wid, -9.0, randf_range(0.95, 1.06))
	return cd


func _fire_sword(lvl: int, is_evolved: bool, dmg: float, col: Color) -> void:
	var target: Node2D = _find_nearest_enemy(520.0)
	var dir: Vector2 = _player.facing_dir
	if target != null:
		dir = (target.global_position - _player.global_position).normalized()
	var count: int = 2 if (lvl >= 4 or is_evolved) else 1
	for i in range(count):
		var shot_dir: Vector2 = dir if i == 0 else -dir
		var p: Area2D = PROJECTILE_SCENE.instantiate()
		_projectiles_container.add_child(p)
		p.global_position = _player.global_position + shot_dir * 26.0
		p.configure({
			"mode": p.Mode.LINEAR,
			"texture": "res://assets/sprites/proj_slash.png",
			"damage": dmg,
			"speed": 430.0 if not is_evolved else 500.0,
			"direction": shot_dir,
			"pierce": 3 + lvl + (4 if is_evolved else 0),
			"lifetime": 0.42 if not is_evolved else 0.55,
			"scale": (0.85 + lvl * 0.08) * (1.35 if is_evolved else 1.0),
			"radius": 44.0,
			"color": col,
			"tint": Color(1.0, 0.92, 0.72) if is_evolved else Color.WHITE,
			"knockback": 180.0,
		})


func _fire_blaster(lvl: int, is_evolved: bool, dmg: float, col: Color) -> void:
	var shots: int = 1 + int(lvl / 2) + (2 if is_evolved else 0)
	var enemies: Array[Node2D] = _get_sorted_enemies(640.0)
	for i in range(shots):
		var dir: Vector2 = _player.facing_dir
		if i < enemies.size():
			dir = (enemies[i].global_position - _player.global_position).normalized()
		elif enemies.size() > 0:
			dir = (enemies[0].global_position - _player.global_position).normalized().rotated(randf_range(-0.18, 0.18))
		else:
			dir = _player.facing_dir.rotated((i - (shots - 1) * 0.5) * 0.16)
		var p: Area2D = PROJECTILE_SCENE.instantiate()
		_projectiles_container.add_child(p)
		p.global_position = _player.global_position + dir * 20.0
		p.configure({
			"mode": p.Mode.LINEAR,
			"texture": "res://assets/sprites/proj_laser.png",
			"damage": dmg,
			"speed": 720.0,
			"direction": dir,
			"pierce": (3 if is_evolved else 1) + (1 if lvl >= 4 else 0),
			"lifetime": 1.35,
			"scale": 1.15 if is_evolved else 0.95,
			"radius": 18.0,
			"color": col,
			"tint": Color(0.75, 0.98, 1.0) if is_evolved else Color.WHITE,
			"knockback": 90.0,
		})


func _fire_dagger(lvl: int, is_evolved: bool, dmg: float, col: Color) -> void:
	var count: int = 1 + lvl + (3 if is_evolved else 0)
	var to_mouse: Vector2 = _player.get_global_mouse_position() - _player.global_position
	var base_dir: Vector2 = to_mouse.normalized() if to_mouse.length_squared() > 4.0 else _player.facing_dir
	var spread: float = 0.16
	for i in range(count):
		var offset: float = (i - (count - 1) * 0.5) * spread
		var dir: Vector2 = base_dir.rotated(offset)
		var p: Area2D = PROJECTILE_SCENE.instantiate()
		_projectiles_container.add_child(p)
		p.global_position = _player.global_position + dir * 18.0
		p.configure({
			"mode": p.Mode.LINEAR,
			"texture": "res://assets/sprites/weapon_dagger.png",
			"damage": dmg,
			"speed": 640.0,
			"direction": dir,
			"pierce": 2 + (2 if is_evolved else 0),
			"lifetime": 1.15,
			"scale": 0.58 if not is_evolved else 0.72,
			"radius": 20.0,
			"angle_offset": PI * 0.25,
			"color": col,
			"knockback": 85.0,
		})


func _fire_scythe(lvl: int, is_evolved: bool, dmg: float, col: Color) -> void:
	var count: int = 1 + int((lvl + 1) / 2) + (2 if is_evolved else 0)
	var dur: float = 3.2 if is_evolved else (2.1 + lvl * 0.18)
	var radius: float = 105.0 + lvl * 8.0 + (22.0 if is_evolved else 0.0)
	var ang_speed: float = 6.0 if is_evolved else (3.9 + lvl * 0.25)
	for i in range(count):
		var start_angle: float = TAU * float(i) / float(count)
		var p: Area2D = PROJECTILE_SCENE.instantiate()
		_projectiles_container.add_child(p)
		p.configure({
			"mode": p.Mode.ORBIT,
			"texture": "res://assets/sprites/weapon_scythe.png",
			"damage": dmg,
			"pierce": 999,
			"lifetime": dur,
			"scale": 0.72 if not is_evolved else 0.92,
			"radius": 34.0,
			"spin_speed": 11.0,
			"orbit_center": _player,
			"orbit_radius": radius,
			"orbit_angle": start_angle,
			"orbit_angular_speed": ang_speed,
			"color": col,
			"knockback": 150.0,
		})


func _fire_rod(lvl: int, is_evolved: bool, dmg: float, col: Color) -> void:
	var strikes: int = 1 + int(lvl / 2) + (2 if is_evolved else 0)
	var enemies: Array[Node2D] = _get_sorted_enemies(540.0)
	enemies.shuffle()
	for i in range(strikes):
		var pos: Vector2
		if i < enemies.size():
			pos = enemies[i].global_position
		else:
			var ang: float = randf() * TAU
			pos = _player.global_position + Vector2.from_angle(ang) * randf_range(120.0, 320.0)
		var p: Area2D = PROJECTILE_SCENE.instantiate()
		_projectiles_container.add_child(p)
		p.global_position = pos
		p.configure({
			"mode": p.Mode.AOE_BURST,
			"texture": "res://assets/sprites/proj_star.png",
			"damage": dmg,
			"pierce": 999,
			"lifetime": 0.45,
			"scale": (1.1 + lvl * 0.1) * (1.35 if is_evolved else 1.0),
			"radius": 58.0,
			"color": col,
			"knockback": 160.0,
		})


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


func _get_sorted_enemies(max_dist: float) -> Array[Node2D]:
	var max_d2: float = max_dist * max_dist
	var arr: Array[Node2D] = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or e.get("is_dead"):
			continue
		if _player.global_position.distance_squared_to(e.global_position) <= max_d2:
			arr.append(e)
	arr.sort_custom(func(a: Node2D, b: Node2D) -> bool:
		return _player.global_position.distance_squared_to(a.global_position) < _player.global_position.distance_squared_to(b.global_position)
	)
	return arr


func get_upgrade_choices(count: int = 3) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []

	# 1. 优先检查超武进化
	for wid in weapons.keys():
		var data: Dictionary = GameData.WEAPONS[wid]
		var req_passive: String = data["evolve_passive"]
		if int(weapons[wid]) >= int(data["max_level"]) and not bool(evolved.get(wid, false)) and passives.has(req_passive):
			pool.append({
				"type": "evolve",
				"id": wid,
				"title": data["evolved_name"],
				"subtitle": "★ 超武进化 ★",
				"desc": data["evolved_desc"],
				"icon": data["icon"],
				"color": Color(1.0, 0.82, 0.22),
				"is_evolve": true,
			})

	# 2. 武器新解锁或升级
	for wid in GameData.WEAPONS.keys():
		var data: Dictionary = GameData.WEAPONS[wid]
		var cur_lvl: int = int(weapons.get(wid, 0))
		if cur_lvl < int(data["max_level"]):
			pool.append({
				"type": "weapon",
				"id": wid,
				"title": data["name"],
				"subtitle": "新武器！" if cur_lvl == 0 else ("Lv.%d → Lv.%d" % [cur_lvl, cur_lvl + 1]),
				"desc": data["desc"],
				"icon": data["icon"],
				"color": data["hero_color"],
				"is_evolve": false,
			})

	# 3. 被动道具新解锁或升级
	for pid in GameData.PASSIVES.keys():
		var data: Dictionary = GameData.PASSIVES[pid]
		var cur_lvl: int = int(passives.get(pid, 0))
		if cur_lvl < int(data["max_level"]):
			pool.append({
				"type": "passive",
				"id": pid,
				"title": data["name"],
				"subtitle": "新被动" if cur_lvl == 0 else ("Lv.%d → Lv.%d" % [cur_lvl, cur_lvl + 1]),
				"desc": data["desc"],
				"icon": data.get("icon", "res://assets/sprites/pickup_exp.png"),
				"color": Color(0.98, 0.62, 0.25),
				"is_evolve": false,
			})

	# 超武放最前，其余随机打乱
	var evolves: Array[Dictionary] = []
	var normals: Array[Dictionary] = []
	for item in pool:
		if item["is_evolve"]:
			evolves.append(item)
		else:
			normals.append(item)
	normals.shuffle()

	var result: Array[Dictionary] = []
	for item in evolves:
		if result.size() < count:
			result.append(item)
	for item in normals:
		if result.size() < count:
			result.append(item)

	while result.size() < count:
		result.append({
			"type": "heal",
			"id": "bento",
			"title": "放クラ特制便当",
			"subtitle": "紧急补给",
			"desc": "立即回复 30 点生命值！",
			"icon": "res://assets/sprites/pickup_heal.png",
			"color": Color(0.32, 0.85, 0.48),
			"is_evolve": false,
		})

	return result


func apply_choice(choice: Dictionary) -> void:
	var ctype: String = choice.get("type", "")
	var cid: String = choice.get("id", "")
	match ctype:
		"evolve":
			evolved[cid] = true
			_cooldowns[cid] = 0.05
		"weapon":
			weapons[cid] = int(weapons.get(cid, 0)) + 1
			if not _cooldowns.has(cid):
				_cooldowns[cid] = 0.1
		"passive":
			passives[cid] = int(passives.get(cid, 0)) + 1
			_player.apply_passive(cid)
		"heal":
			_player.heal(30.0)
			AudioManager.play_sfx("heal", -5.0)
	loadout_changed.emit()
