extends Node

## 静态配置表：Justice V 武器、被动道具、放クラ4人支援、4类细分小怪与4阶段Boss

const ARENA_HALF_SIZE: Vector2 = Vector2(1200.0, 900.0)
const RECORDS_PATH: String = "user://records.cfg"

# 跨场景重载状态：区分「再次训练（直接开打）」与「回到正义V基地（主菜单）」
var auto_start_run: bool = false
var selected_hard_mode: bool = false


func save_run_record(victory: bool, hard_mode: bool, elapsed: float, kills: int, level: int, endless_wave: int) -> void:
	var records: Array = load_run_records()
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var date_str: String = "%02d-%02d %02d:%02d" % [dt.get("month", 1), dt.get("day", 1), dt.get("hour", 0), dt.get("minute", 0)]
	var tag: String = "通关" if (victory and endless_wave == 0) else (("无限%d波" % endless_wave) if endless_wave > 0 else "训练结束")
	records.append({
		"tag": tag,
		"victory": victory or endless_wave > 0,
		"hard": hard_mode,
		"elapsed": elapsed,
		"kills": kills,
		"level": level,
		"endless_wave": endless_wave,
		"date": date_str,
	})
	records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a.get("endless_wave", 0)) * 100000 + (50000 if bool(a.get("victory", false)) else 0) + int(a.get("kills", 0))
		var sb: int = int(b.get("endless_wave", 0)) * 100000 + (50000 if bool(b.get("victory", false)) else 0) + int(b.get("kills", 0))
		if sa != sb:
			return sa > sb
		return float(a.get("elapsed", 0.0)) > float(b.get("elapsed", 0.0))
	)
	if records.size() > 20:
		records.resize(20)
	var cfg := ConfigFile.new()
	cfg.set_value("leaderboard", "records", records)
	cfg.save(RECORDS_PATH)


func load_run_records() -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(RECORDS_PATH) == OK:
		var data = cfg.get_value("leaderboard", "records", [])
		if data is Array:
			return data
	return []

const WEAPONS: Dictionary = {
	"sword": {
		"id": "sword",
		"name": "正义之剑",
		"hero_color": Color(0.95, 0.22, 0.25),
		"icon": "res://assets/sprites/weapon_sword.png",
		"desc": "向最近敌人挥出穿透红莲剑气",
		"max_level": 5,
		"evolve_passive": "belt",
		"evolved_name": "绝对正义·烈焰圣剑",
		"evolved_desc": "双倍宽幅烈焰剑气，横扫一切邪恶！",
		"base_damage": 22.0,
		"base_cooldown": 1.05,
		"base_speed": 420.0,
		"base_pierce": 3,
		"base_scale": 1.15,
	},
	"blaster": {
		"id": "blaster",
		"name": "正义射线枪",
		"hero_color": Color(0.20, 0.62, 1.0),
		"icon": "res://assets/sprites/weapon_blaster.png",
		"desc": "连射高速追踪激光束打击敌人",
		"max_level": 5,
		"evolve_passive": "drink",
		"evolved_name": "绝对正义·超能光子炮",
		"evolved_desc": "高频贯穿光子连射，激光如暴雨般倾泻！",
		"base_damage": 16.0,
		"base_cooldown": 0.78,
		"base_speed": 680.0,
		"base_pierce": 1,
		"base_scale": 1.0,
	},
	"dagger": {
		"id": "dagger",
		"name": "正义双匕首",
		"hero_color": Color(0.18, 0.85, 0.42),
		"icon": "res://assets/sprites/weapon_dagger.png",
		"desc": "朝鼠标方向投掷高速翡翠双匕首",
		"max_level": 5,
		"evolve_passive": "shoes",
		"evolved_name": "绝对正义·疾风千刃",
		"evolved_desc": "扇形齐射多柄贯穿翡翠飞刃！",
		"base_damage": 14.0,
		"base_cooldown": 0.65,
		"base_speed": 620.0,
		"base_pierce": 2,
		"base_scale": 0.95,
	},
	"scythe": {
		"id": "scythe",
		"name": "正义长镰",
		"hero_color": Color(1.0, 0.78, 0.16),
		"icon": "res://assets/sprites/weapon_scythe.png",
		"desc": "召唤橙色长镰环绕果穗旋转护身",
		"max_level": 5,
		"evolve_passive": "cape",
		"evolved_name": "绝对正义·飓风斩魔轮",
		"evolved_desc": "永动高速旋转镰刀阵，近身即碎！",
		"base_damage": 10.0,
		"base_cooldown": 3.4,
		"base_speed": 4.2,
		"base_pierce": 999,
		"base_scale": 1.15,
	},
	"rod": {
		"id": "rod",
		"name": "正义星杖",
		"hero_color": Color(1.0, 0.42, 0.78),
		"icon": "res://assets/sprites/weapon_rod.png",
		"desc": "随机在敌人头顶降下星光范围爆破",
		"max_level": 5,
		"evolve_passive": "magnet",
		"evolved_name": "绝对正义·闪耀星爆",
		"evolved_desc": "连续召唤超大范围粉色正义星爆！",
		"base_damage": 34.0,
		"base_cooldown": 1.85,
		"base_speed": 0.0,
		"base_pierce": 999,
		"base_scale": 1.35,
	},
}

const PASSIVES: Dictionary = {
	"belt": {
		"id": "belt",
		"name": "HCG 英雄腰带",
		"icon": "res://assets/sprites/passive_belt.png",
		"color": Color(0.95, 0.22, 0.25),
		"desc": "全体武器伤害 +8%（Lv.3可进化正义之剑）",
		"max_level": 5,
		"stat": "damage_mult",
		"per_level": 0.08,
	},
	"drink": {
		"id": "drink",
		"name": "放クラ能量饮料",
		"icon": "res://assets/sprites/passive_drink.png",
		"color": Color(0.20, 0.62, 1.0),
		"desc": "武器冷却缩减 -10%（Lv.3可进化正义射线枪）",
		"max_level": 5,
		"stat": "cooldown_mult",
		"per_level": -0.10,
	},
	"shoes": {
		"id": "shoes",
		"name": "英雄疾风靴",
		"icon": "res://assets/sprites/passive_shoes.png",
		"color": Color(0.18, 0.85, 0.42),
		"desc": "果穗移动速度 +12%（Lv.3可进化正义双匕首）",
		"max_level": 5,
		"stat": "move_speed_mult",
		"per_level": 0.12,
	},
	"cape": {
		"id": "cape",
		"name": "正义红白披风",
		"icon": "res://assets/sprites/passive_cape.png",
		"color": Color(1.0, 0.78, 0.16),
		"desc": "最大生命值 +25 并回复生命（Lv.3可进化正义长镰）",
		"max_level": 5,
		"stat": "max_hp",
		"per_level": 25.0,
	},
	"magnet": {
		"id": "magnet",
		"name": "283 制作人名片夹",
		"icon": "res://assets/sprites/passive_magnet.png",
		"color": Color(1.0, 0.42, 0.78),
		"desc": "经验吸取范围 +35%（Lv.3可进化正义星杖）",
		"max_level": 5,
		"stat": "pickup_radius_mult",
		"per_level": 0.35,
	},
}

## 放クラ 4 位支援伙伴
const SUPPORTS: Dictionary = {
	"chiyoko": {
		"id": "chiyoko",
		"name": "支援·樱粉",
		"short_tag": "回血/震波",
		"icon": "res://assets/sprites/support_chiyoko.png",
		"color": Color(0.95, 0.42, 0.72),
		"desc": "伴随作战：每13秒投喂巧克力回复生命并释放粉色冲击波",
		"max_level": 3,
		"cooldown": 13.0,
	},
	"juri": {
		"id": "juri",
		"name": "支援·耀金",
		"short_tag": "烈焰击退",
		"icon": "res://assets/sprites/support_juri.png",
		"color": Color(1.0, 0.80, 0.22),
		"desc": "伴随作战：每9.5秒发动高伤金色烈焰突击并强力击退敌人",
		"max_level": 3,
		"cooldown": 9.5,
	},
	"rinze": {
		"id": "rinze",
		"name": "支援·绀青",
		"short_tag": "弹幕减速",
		"icon": "res://assets/sprites/support_rinze.png",
		"color": Color(0.28, 0.56, 0.96),
		"desc": "伴随作战：每10.5秒发射和风冰蓝弹幕并大幅减速周围敌人",
		"max_level": 3,
		"cooldown": 10.5,
	},
	"natsuha": {
		"id": "natsuha",
		"name": "支援·翡翠",
		"short_tag": "增伤/攻速",
		"icon": "res://assets/sprites/support_natsuha.png",
		"color": Color(0.20, 0.78, 0.44),
		"desc": "伴随作战：每12秒赋予果穗攻速/增伤特训 Buff 并横扫近敌",
		"max_level": 3,
		"cooldown": 12.0,
	},
}

## 4 类细分能力小怪 + 精英 + 4 阶段 Boss
const ENEMIES: Dictionary = {
	"debitaro": {
		"id": "debitaro",
		"name": "小德比太郎",
		"sprite": "res://assets/sprites/debitaro.png",
		"behavior": "normal",
		"max_hp": 32.0,
		"speed": 92.0,
		"damage": 8.0,
		"exp": 10,
		"scale": 1.0,
		"is_elite": false,
		"is_boss": false,
	},
	"minion": {
		"id": "minion",
		"name": "狂热粉丝",
		"sprite": "res://assets/sprites/minion.png",
		"behavior": "normal",
		"max_hp": 52.0,
		"speed": 108.0,
		"damage": 10.0,
		"exp": 16,
		"scale": 1.05,
		"is_elite": false,
		"is_boss": false,
	},
	"chupacabra": {
		"id": "chupacabra",
		"name": "卓帕卡布拉",
		"sprite": "res://assets/sprites/chupacabra.png",
		"behavior": "fast",
		"max_hp": 26.0,
		"speed": 176.0,
		"damage": 9.0,
		"exp": 18,
		"scale": 0.95,
		"is_elite": false,
		"is_boss": false,
	},
	"ranged_grunt": {
		"id": "ranged_grunt",
		"name": "特摄射线怪人",
		"sprite": "res://assets/sprites/ranged_grunt.png",
		"behavior": "ranged",
		"max_hp": 42.0,
		"speed": 88.0,
		"damage": 8.0,
		"exp": 22,
		"scale": 1.02,
		"is_elite": false,
		"is_boss": false,
	},
	"bomb_debitaro": {
		"id": "bomb_debitaro",
		"name": "自爆德比炸弹",
		"sprite": "res://assets/sprites/bomb_debitaro.png",
		"behavior": "bomber",
		"max_hp": 36.0,
		"speed": 130.0,
		"damage": 22.0,
		"exp": 24,
		"scale": 1.0,
		"is_elite": false,
		"is_boss": false,
	},
	"elite_debitaro": {
		"id": "elite_debitaro",
		"name": "巨型德比太郎",
		"sprite": "res://assets/sprites/debitaro.png",
		"behavior": "normal",
		"max_hp": 320.0,
		"speed": 84.0,
		"damage": 16.0,
		"exp": 85,
		"scale": 1.75,
		"is_elite": true,
		"is_boss": false,
	},
	"boss_amana": {
		"id": "boss_amana",
		"name": "大崎甘奈 · 飓风与退堂鼓",
		"sprite": "res://assets/sprites/boss_amana.png",
		"behavior": "boss_amana",
		"max_hp": 1850.0,
		"speed": 106.0,
		"damage": 16.0,
		"exp": 180,
		"scale": 1.55,
		"is_elite": false,
		"is_boss": true,
	},
	"boss_tenka": {
		"id": "boss_tenka",
		"name": "大崎甜花 · 暗夜关灯与德比军团",
		"sprite": "res://assets/sprites/boss_tenka.png",
		"behavior": "boss_tenka",
		"max_hp": 2050.0,
		"speed": 98.0,
		"damage": 16.0,
		"exp": 200,
		"scale": 1.55,
		"is_elite": false,
		"is_boss": true,
	},
	"boss_producer": {
		"id": "boss_producer",
		"name": "制作人（P）· 终极特训",
		"sprite": "res://assets/sprites/producer.png",
		"behavior": "boss_producer",
		"max_hp": 7500.0,
		"speed": 114.0,
		"damage": 20.0,
		"exp": 500,
		"scale": 1.65,
		"is_elite": false,
		"is_boss": true,
	},
}
