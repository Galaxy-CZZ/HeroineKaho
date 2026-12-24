extends Node2D

## Justice V 武器管理器：5种英雄武器自动攻击、升级与超武进化

signal loadout_changed()

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/projectile.tscn")

var weapons: Dictionary = {}   # weapon_id -> level (1..5)
var evolved: Dictionary = {}   # weapon_id -> bool
var passives: Dictionary = {}  # passive_id -> level (1..5)

var _cooldowns: Dictionary = {}
var _scythe_nodes: Array[Area2D] = []
var _player: Node2D
var _projectiles_container: Node2D


func setup(player_ref: Node2D, projectiles_node: Node2D) -> void:
	_player = player_ref
	_projectiles_container = projectiles_node
	weapons.clear()
	evolved.clear()
	passives.clear()
	_cooldowns.clear()
	_clear_scythes()
	# 开局赠送 Lv.1 正义之剑
	weapons["sword"] = 1
	_cooldowns["sword"] = 0.25
	loadout_changed.emit()


func _clear_scythes() -> void:
	for s in _scythe_nodes:
		if is_instance_valid(s):
			s.queue_free()
	_scythe_nodes.clear()


func _rebuild_scythes() -> void:
	_clear_scythes()
	if not weapons.has("scythe") or _player == null or _projectiles_container == null:
		return
	var lvl: int = int(weapons["scythe"])
	var is_evolved: bool = bool(evolved.get("scythe", false))
	var data: Dictionary = GameData.WEAPONS["scythe"]
	var dmg: float = float(data["base_damage"]) * (1.0 + (lvl - 1) * 0.26) * (1.55 if is_evolved else 1.0) * _player.get_damage_mult()
	var count: int = _scythe_count(lvl, is_evolved)
	var radius: float = 104.0 + lvl * 8.0 + (20.0 if is_evolved else 0.0)
	var ang_speed: float = 7.0 if is_evolved else (3.1 + lvl * 0.5)
	var col: Color = data["hero_color"]
	for i in range(count):
		var start_angle: float = TAU * float(i) / float(count)
		var p: Area2D = PROJECTILE_SCENE.instantiate()
		_projectiles_container.add_child(p)
		p.configure({
			"mode": p.Mode.ORBIT,
			"is_permanent": true,
			"texture": "res://assets/sprites/weapon_scythe.png",
			"damage": dmg,
			"pierce": 999,
			"scale": 0.74 if not is_evolved else 0.94,
			"radius": 34.0,
			"spin_speed": 12.0 if is_evolved else 9.5,
			"orbit_center": _player,
			"orbit_radius": radius,
			"orbit_angle": start_angle,
			"orbit_angular_speed": ang_speed,
			"color": col,
			"tint": Color(1.0, 0.90, 0.65) if is_evolved else Color.WHITE,
			"knockback": 150.0,
		})
		_scythe_nodes.append(p)
	AudioManager.play_sfx("scythe", -7.0, 1.0)


func _scythe_count(lvl: int, is_evolved: bool) -> int:
	if is_evolved:
		return 7
	var counts: Array[int] = [0, 2, 2, 3, 4, 5]
	return counts[clampi(lvl, 1, 5)]


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _player.get("is_dead"):
		return
	if _projectiles_container == null or not is_instance_valid(_projectiles_container):
		return

	# 常驻长镰实时同步果穗的伤害倍率（如腰带/大招觉醒/夏叶 Buff）
	if weapons.has("scythe"):
		var lvl: int = int(weapons["scythe"])
		var is_evo: bool = bool(evolved.get("scythe", false))
		var live_dmg: float = float(GameData.WEAPONS["scythe"]["base_damage"]) * (1.0 + (lvl - 1) * 0.26) * (1.55 if is_evo else 1.0) * _player.get_damage_mult()
		for s in _scythe_nodes:
			if is_instance_valid(s):
				s.damage = live_dmg

	var cd_mult: float = _player.get_cooldown_mult()
	for wid in weapons.keys():
		if wid == "scythe":
			continue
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


func _speed_tier(spd: float, is_angular: bool = false) -> String:
	if is_angular:
		if spd < 4.5:
			return "中速"
		elif spd < 5.6:
			return "高速"
		return "极速"
	if spd < 460.0:
		return "中速"
	elif spd < 660.0:
		return "高速"
	return "极速"


func _range_tier(wid: String, val: float) -> String:
	match wid:
		"sword":
			if val < 1.0:
				return "小"
			elif val < 1.18:
				return "中"
			elif val < 1.4:
				return "大"
			return "超大"
		"scythe":
			if val < 125.0:
				return "近"
			elif val < 140.0:
				return "中"
			elif val < 160.0:
				return "广"
			return "超广"
		"rod":
			if val < 1.35:
				return "中"
			elif val < 1.7:
				return "大"
			return "超大"
	return "中"


func _calc_weapon_stats(wid: String, lvl: int, is_evolved: bool) -> Dictionary:
	var data: Dictionary = GameData.WEAPONS[wid]
	var dmg: int = int(round(float(data["base_damage"]) * (1.0 + (lvl - 1) * 0.26) * (1.55 if is_evolved else 1.0)))
	var cd: float = float(data["base_cooldown"]) * pow(0.93, lvl - 1) * (0.78 if is_evolved else 1.0)
	var cnt: int = 1
	var pierce_str: String = "1"
	var spd_tier: String = ""
	var rng_tier: String = ""
	var dur: float = 0.0
	match wid:
		"sword":
			cnt = 2 if (lvl >= 4 or is_evolved) else 1
			pierce_str = str(3 + lvl + (4 if is_evolved else 0))
			spd_tier = _speed_tier(500.0 if is_evolved else 430.0)
			rng_tier = _range_tier("sword", (0.85 + lvl * 0.08) * (1.35 if is_evolved else 1.0))
		"blaster":
			cnt = 1 + int(lvl / 2) + (2 if is_evolved else 0)
			pierce_str = str((3 if is_evolved else 1) + (1 if lvl >= 4 else 0))
			spd_tier = _speed_tier(720.0)
		"dagger":
			cnt = 1 + lvl + (3 if is_evolved else 0)
			pierce_str = str(2 + (2 if is_evolved else 0))
			spd_tier = _speed_tier(640.0)
		"scythe":
			cnt = _scythe_count(lvl, is_evolved)
			pierce_str = "无限"
			spd_tier = _speed_tier(7.0 if is_evolved else (3.1 + lvl * 0.5), true)
			rng_tier = _range_tier("scythe", 104.0 + lvl * 8.0 + (20.0 if is_evolved else 0.0))
		"rod":
			cnt = 1 + int(lvl / 2) + (2 if is_evolved else 0)
			pierce_str = "范围"
			rng_tier = _range_tier("rod", (1.1 + lvl * 0.1) * (1.35 if is_evolved else 1.0))
	return {
		"dmg": dmg,
		"cd": cd,
		"cnt": cnt,
		"pierce": pierce_str,
		"spd": spd_tier,
		"rng": rng_tier,
		"dur": dur,
	}


func _format_weapon_desc(wid: String, cur_lvl: int, next_lvl: int, is_evo: bool) -> String:
	var data: Dictionary = GameData.WEAPONS[wid]
	var nxt: Dictionary = _calc_weapon_stats(wid, next_lvl, is_evo)
	if cur_lvl == 0:
		var lines: Array[String] = [data["desc"]]
		if wid == "scythe":
			lines.append("常驻环绕 | 伤害 %d | 数量 %d" % [nxt["dmg"], nxt["cnt"]])
			lines.append("转速 %s | 范围 %s" % [nxt["spd"], nxt["rng"]])
		else:
			lines.append("伤害 %d | 冷却 %.2fs" % [nxt["dmg"], nxt["cd"]])
			var detail: Array[String] = ["数量 %d" % nxt["cnt"], "穿透 %s" % nxt["pierce"]]
			if nxt["spd"] != "":
				detail.append("弹速 %s" % nxt["spd"])
			if nxt["rng"] != "":
				detail.append("范围 %s" % nxt["rng"])
			if nxt["dur"] > 0.0:
				detail.append("持续 %.1fs" % nxt["dur"])
			lines.append(" | ".join(detail))
		return "\n".join(lines)

	var cur: Dictionary = _calc_weapon_stats(wid, cur_lvl, false)
	var changes: Array[String] = []
	changes.append("伤害 %d→%d" % [cur["dmg"], nxt["dmg"]])
	if wid != "scythe":
		changes.append("冷却 %.2fs→%.2fs" % [cur["cd"], nxt["cd"]])
	if cur["cnt"] != nxt["cnt"]:
		changes.append("数量 %d→%d" % [cur["cnt"], nxt["cnt"]])
	if cur["pierce"] != nxt["pierce"]:
		changes.append("穿透 %s→%s" % [cur["pierce"], nxt["pierce"]])
	if cur["spd"] != nxt["spd"] and nxt["spd"] != "":
		var spd_lbl: String = "转速" if wid == "scythe" else "弹速"
		changes.append("%s %s→%s" % [spd_lbl, cur["spd"], nxt["spd"]])
	elif wid == "scythe":
		changes.append("转速 提升")
	if cur["rng"] != nxt["rng"] and nxt["rng"] != "":
		changes.append("范围 %s→%s" % [cur["rng"], nxt["rng"]])
	if cur["dur"] != nxt["dur"] and nxt["dur"] > 0.0:
		changes.append("持续 %.1fs→%.1fs" % [cur["dur"], nxt["dur"]])
	var head: String = data["evolved_desc"] if is_evo else data["desc"]
	return head + "\n" + " | ".join(changes)


func _format_passive_desc(pid: String, cur_lvl: int, next_lvl: int) -> String:
	var data: Dictionary = GameData.PASSIVES[pid]
	var stat_name: String = data["stat"]
	var per: float = float(data["per_level"])
	var evo_hint: String = ""
	for wid in GameData.WEAPONS.keys():
		if GameData.WEAPONS[wid]["evolve_passive"] == pid:
			evo_hint = "升至 Lv.3 可进化「%s」" % GameData.WEAPONS[wid]["name"]
			break
	var line: String = ""
	match stat_name:
		"damage_mult":
			line = "伤害 +%d%%" % int(round(per * 100)) if cur_lvl == 0 else "伤害 +%d%%→+%d%%" % [int(round(cur_lvl * per * 100)), int(round(next_lvl * per * 100))]
		"cooldown_mult":
			line = "冷却 -%d%%" % int(round(absf(per) * 100)) if cur_lvl == 0 else "冷却 -%d%%→-%d%%" % [int(round(cur_lvl * absf(per) * 100)), int(round(next_lvl * absf(per) * 100))]
		"move_speed_mult":
			line = "移速 +%d%%" % int(round(per * 100)) if cur_lvl == 0 else "移速 +%d%%→+%d%%" % [int(round(cur_lvl * per * 100)), int(round(next_lvl * per * 100))]
		"max_hp":
			line = "血量上限 +%d（同步回血）" % int(per) if cur_lvl == 0 else "血量上限 +%d→+%d（回%d血）" % [int(cur_lvl * per), int(next_lvl * per), int(per)]
		"pickup_radius_mult":
			var tiers: Array[String] = ["基础", "小幅", "中幅", "大幅", "超大", "极大"]
			line = "吸取范围 提升至%s" % tiers[mini(next_lvl, 5)] if cur_lvl == 0 else "吸取范围 %s→%s" % [tiers[mini(cur_lvl, 5)], tiers[mini(next_lvl, 5)]]
	return line + ("\n" + evo_hint if evo_hint != "" else "")


func _format_support_desc(sid: String, cur_lvl: int, next_lvl: int) -> String:
	var base_cd: float = float(GameData.SUPPORTS[sid]["cooldown"])
	var cd_cur: float = base_cd * pow(0.86, max(cur_lvl - 1, 0))
	var cd_nxt: float = base_cd * pow(0.86, next_lvl - 1)
	var rng_tiers: Array[String] = ["", "中", "大", "超大"]
	if cur_lvl == 0:
		match sid:
			"chiyoko":
				return "投喂巧克力回血并释放冲击波\n回复 10 | 伤害 38 | 冷却 %.1fs | 范围 中" % cd_nxt
			"juri":
				return "向最近敌人发动强击退烈焰波\n伤害 60 | 数量 1 | 穿透 6 | 冷却 %.1fs" % cd_nxt
			"rinze":
				return "发射冰蓝弹幕并减速周围敌人45%%\n弹幕伤 30 | 数量 3 | 减速 4.0s | 冷却 %.1fs" % cd_nxt
			"natsuha":
				return "赋予果穗增伤/攻速并横扫近敌\n增伤 +33%% | 持续 3.8s | 伤害 40 | 冷却 %.1fs" % cd_nxt
	else:
		match sid:
			"chiyoko":
				return "投喂巧克力回血并释放冲击波\n回复 %d→%d | 伤害 %d→%d\n冷却 %.1fs→%.1fs | 范围 %s→%s" % [8 + cur_lvl * 2, 8 + next_lvl * 2, 26 + cur_lvl * 12, 26 + next_lvl * 12, cd_cur, cd_nxt, rng_tiers[cur_lvl], rng_tiers[next_lvl]]
			"juri":
				var c1: int = 2 if cur_lvl == 3 else 1
				var c2: int = 2 if next_lvl == 3 else 1
				var cnt_str: String = (" | 数量 %d→%d" % [c1, c2]) if c1 != c2 else ""
				return "向最近敌人发动强击退烈焰波\n伤害 %d→%d | 穿透 %d→%d%s\n冷却 %.1fs→%.1fs" % [42 + cur_lvl * 18, 42 + next_lvl * 18, 5 + cur_lvl, 5 + next_lvl, cnt_str, cd_cur, cd_nxt]
			"rinze":
				return "发射冰蓝弹幕并减速周围敌人45%%\n弹幕伤 %d→%d | 数量 %d→%d\n减速 %.1fs→%.1fs | 冷却 %.1fs→%.1fs | 范围 %s→%s" % [20 + cur_lvl * 10, 20 + next_lvl * 10, 2 + cur_lvl, 2 + next_lvl, 3.5 + cur_lvl * 0.5, 3.5 + next_lvl * 0.5, cd_cur, cd_nxt, rng_tiers[cur_lvl], rng_tiers[next_lvl]]
			"natsuha":
				return "赋予果穗增伤/攻速并横扫近敌\n增伤 +%d%%→+%d%% | 持续 %.1fs→%.1fs\n伤害 %d→%d | 冷却 %.1fs→%.1fs" % [int((0.25 + cur_lvl * 0.08) * 100), int((0.25 + next_lvl * 0.08) * 100), 3.2 + cur_lvl * 0.6, 3.2 + next_lvl * 0.6, 28 + cur_lvl * 12, 28 + next_lvl * 12, cd_cur, cd_nxt]
	return GameData.SUPPORTS[sid]["desc"]


func get_upgrade_choices(count: int = 3) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []

	# 1. 优先检查超武进化（需武器满级 Lv.5 + 对应被动 >= Lv.3）
	for wid in weapons.keys():
		var data: Dictionary = GameData.WEAPONS[wid]
		var req_passive: String = data["evolve_passive"]
		var cur_lvl: int = int(weapons[wid])
		if cur_lvl >= int(data["max_level"]) and not bool(evolved.get(wid, false)) and int(passives.get(req_passive, 0)) >= 3:
			pool.append({
				"type": "evolve",
				"id": wid,
				"title": data["evolved_name"],
				"subtitle": "★ 超武进化 ★",
				"desc": _format_weapon_desc(wid, cur_lvl, cur_lvl, true),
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
				"desc": _format_weapon_desc(wid, cur_lvl, cur_lvl + 1, false),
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
				"desc": _format_passive_desc(pid, cur_lvl, cur_lvl + 1),
				"icon": data.get("icon", "res://assets/sprites/pickup_exp.png"),
				"color": data.get("color", Color(0.98, 0.62, 0.25)),
				"is_evolve": false,
			})

	# 4. 已招募的放クラ队友可作为稀有升级卡出现（新队友仅通过 Lv.5 与击败阶段 Boss 专属招募！）
	var sup_dict: Dictionary = _player.support_manager.supports if (_player != null and _player.get("support_manager") != null) else {}
	for sid in sup_dict.keys():
		var sdata: Dictionary = GameData.SUPPORTS[sid]
		var cur_lvl: int = int(sup_dict[sid])
		if cur_lvl < int(sdata["max_level"]) and randf() < 0.35:
			pool.append({
				"type": "support",
				"id": sid,
				"title": sdata["name"],
				"subtitle": "★ 支援强化 Lv.%d → Lv.%d" % [cur_lvl, cur_lvl + 1],
				"desc": _format_support_desc(sid, cur_lvl, cur_lvl + 1),
				"icon": sdata["icon"],
				"color": sdata["color"],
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


func get_recruit_choices(count: int = 3) -> Array[Dictionary]:
	# 专属放クラ伙伴招募池：只从尚未招募的队友里选
	var sup_dict: Dictionary = _player.support_manager.supports if (_player != null and _player.get("support_manager") != null) else {}
	var pool: Array[Dictionary] = []
	for sid in GameData.SUPPORTS.keys():
		if not sup_dict.has(sid):
			var sdata: Dictionary = GameData.SUPPORTS[sid]
			pool.append({
				"type": "support",
				"id": sid,
				"title": sdata["name"],
				"subtitle": "★ 放クラ伙伴前来支援！ ★",
				"desc": _format_support_desc(sid, 0, 1),
				"icon": sdata["icon"],
				"color": sdata["color"],
				"is_evolve": true,
			})
	pool.shuffle()
	var result: Array[Dictionary] = []
	for item in pool:
		if result.size() < count:
			result.append(item)
	return result


func apply_choice(choice: Dictionary) -> void:
	var ctype: String = choice.get("type", "")
	var cid: String = choice.get("id", "")
	match ctype:
		"evolve":
			evolved[cid] = true
			if cid == "scythe":
				_rebuild_scythes()
			else:
				_cooldowns[cid] = 0.05
		"weapon":
			weapons[cid] = int(weapons.get(cid, 0)) + 1
			if cid == "scythe":
				_rebuild_scythes()
			elif not _cooldowns.has(cid):
				_cooldowns[cid] = 0.1
		"passive":
			passives[cid] = int(passives.get(cid, 0)) + 1
			_player.apply_passive(cid)
		"support":
			if _player.get("support_manager") != null:
				_player.support_manager.add_or_upgrade(cid)
		"heal":
			_player.heal(30.0)
			AudioManager.play_sfx("heal", -5.0)
	loadout_changed.emit()
