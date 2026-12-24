extends Node2D

## 主游戏场景控制器：有边界竞技场、4类细分小怪、4阶段Boss（甘奈/甜花/双子/制作人）、放クラ4人支援

const ENEMY_SCENE: PackedScene = preload("res://scenes/enemy.tscn")
const CRATE_SCENE: PackedScene = preload("res://scenes/crate.tscn")
const EnemyScript = preload("res://scripts/enemy.gd")
const MAX_ENEMIES: int = 160
const MAX_CRATES: int = 5

# 4 阶段 Boss 登场时间（秒）：甘奈 -> 甜花 -> 甘奈&甜花双子 -> 制作人（P）
const BOSS_STAGE_TIMES: Array[float] = [55.0, 110.0, 165.0, 225.0]

enum GameState { TITLE, PLAYING, LEVEL_UP, PAUSED, ENDED }

var state: GameState = GameState.TITLE
var elapsed_time: float = 0.0
var kill_count: int = 0
var hard_mode: bool = false
var endless_mode: bool = false
var _endless_boss_timer: float = 0.0
var _endless_boss_wave: int = 0

var _spawn_timer: float = 0.7
var _crate_timer: float = 16.0
var _swarm_timer: float = 40.0
var _swarm_idx: int = 0
var _boss_stage: int = 0 # 已触发到第几个阶段 (0..4)
var _active_bosses: Array[Node2D] = []
var _stage_bosses: Dictionary = {} # stage_num -> Array[Node2D]
var _boss_bar_title: String = ""
var _boss_bar_total_max: float = 1.0
var _shake_amount: float = 0.0
var _pending_levelups: int = 0
var _pending_recruits: int = 0
var _lv5_recruited: bool = false
var _stage_recruit_granted: Dictionary = {}

# 制作人 Charming 全场吸引状态
var _charm_boss: Node2D = null
var _charm_timer: float = 0.0
var _charm_fx: Sprite2D = null

@onready var crates_node: Node2D = $Crates
@onready var pickups_node: Node2D = $Pickups
@onready var enemies_node: Node2D = $Enemies
@onready var projectiles_node: Node2D = $Projectiles
@onready var effects_node: Node2D = $Effects
@onready var player: CharacterBody2D = $Player
@onready var hud: CanvasLayer = $HUD


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	EnemyScript.drum_buff_timer = 0.0
	EnemyScript.endless_no_heal_drops = false
	for node in [player, crates_node, pickups_node, enemies_node, projectiles_node, effects_node]:
		node.process_mode = Node.PROCESS_MODE_PAUSABLE

	player.weapon_manager.setup(player, projectiles_node)
	player.support_manager.setup(player, projectiles_node, effects_node)

	player.hp_changed.connect(hud.update_hp)
	player.exp_changed.connect(hud.update_exp)
	player.leveled_up.connect(_on_player_leveled_up)
	player.hurt_triggered.connect(func() -> void: _shake_amount = maxf(_shake_amount, 9.0))
	player.died.connect(_on_player_died)
	player.dash_state_changed.connect(hud.update_dash)
	player.ult_state_changed.connect(hud.update_ult)
	player.ultimate_triggered.connect(_on_player_ultimate)
	player.bomb_triggered.connect(_on_bomb_blast)
	player.weapon_manager.loadout_changed.connect(_sync_loadout_hud)

	hud.start_game_requested.connect(_on_start_game)
	hud.upgrade_selected.connect(_on_upgrade_selected)
	hud.restart_requested.connect(_on_restart)
	hud.return_to_base_requested.connect(_on_return_to_base)
	hud.resume_requested.connect(_on_resume)
	hud.continue_endless_requested.connect(_on_continue_endless)
	hud.difficulty_toggled.connect(func(is_hard: bool) -> void:
		hard_mode = is_hard
		GameData.selected_hard_mode = is_hard
	)

	hard_mode = GameData.selected_hard_mode
	hud.set_difficulty_ui(hard_mode)

	_sync_loadout_hud()
	hud.update_hp(player.hp, player.max_hp)
	hud.update_exp(player.current_exp, player.exp_to_next, player.level)
	hud.update_timer(0.0)
	hud.update_kills(0)

	_spawn_crate(Vector2(260, -140))
	_spawn_crate(Vector2(-280, 160))

	if GameData.auto_start_run:
		GameData.auto_start_run = false
		hud.hide_title_overlay()
		state = GameState.PLAYING
		get_tree().paused = false
	else:
		get_tree().paused = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if state == GameState.PLAYING:
				state = GameState.PAUSED
				get_tree().paused = true
				hud.set_pause_visible(true)
			elif state == GameState.PAUSED:
				_on_resume()
		elif event.keycode == KEY_M:
			AudioManager.toggle_muted()
		elif event.keycode == KEY_F2:
			hud.toggle_crt()
		elif event.keycode == KEY_B and state == GameState.PLAYING:
			if endless_mode:
				_spawn_endless_boss()
			elif _boss_stage < 4:
				_trigger_next_boss_stage()
		elif event.keycode == KEY_R and state == GameState.ENDED:
			_on_restart()


func _process(delta: float) -> void:
	if _shake_amount > 0.1 and is_instance_valid(player):
		player.camera.offset = Vector2(randf_range(-_shake_amount, _shake_amount), randf_range(-_shake_amount, _shake_amount))
		_shake_amount = lerpf(_shake_amount, 0.0, 12.0 * delta)
	elif is_instance_valid(player):
		player.camera.offset = Vector2.ZERO

	# 更新甜花关灯聚光灯的果穗屏幕坐标
	if is_instance_valid(player):
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		if vp_size.x > 1.0 and vp_size.y > 1.0:
			var screen_pos: Vector2 = player.get_global_transform_with_canvas().origin
			hud.update_spotlight_uv(screen_pos / vp_size, vp_size.x / vp_size.y)

	if state != GameState.PLAYING:
		return

	elapsed_time += delta
	hud.update_timer(elapsed_time)
	hud.update_support_cooldowns(player.support_manager.get_cooldown_ratios())

	# 甘奈击鼓加速 Buff 计时
	if EnemyScript.drum_buff_timer > 0.0:
		EnemyScript.drum_buff_timer = maxf(0.0, EnemyScript.drum_buff_timer - delta)

	# 制作人 Charming 吸引处理
	if _charm_timer > 0.0:
		_charm_timer -= delta
		if _charm_boss != null and is_instance_valid(_charm_boss) and not _charm_boss.get("is_dead"):
			var center: Vector2 = _charm_boss.global_position
			if _charm_fx != null and is_instance_valid(_charm_fx):
				_charm_fx.global_position = center
				_charm_fx.rotation += 2.2 * delta
			# 吸引果穗
			var to_boss: Vector2 = center - player.global_position
			if to_boss.length() > 42.0:
				player.apply_external_force(to_boss.normalized() * (1350.0 * delta))
			# 吸引场上小怪
			for e in get_tree().get_nodes_in_group("enemies"):
				if e == _charm_boss or not is_instance_valid(e) or e.get("is_dead") or e.get("is_boss"):
					continue
				if e.has_method("apply_external_force"):
					var ed: Vector2 = center - e.global_position
					if ed.length() > 36.0:
						e.apply_external_force(ed.normalized() * (980.0 * delta))
			# 吸引所有经验/掉落物
			for pk in get_tree().get_nodes_in_group("pickups"):
				if is_instance_valid(pk):
					var pd: Vector2 = center - pk.global_position
					if pd.length() > 24.0:
						pk.global_position += pd.normalized() * 240.0 * delta
		else:
			_charm_timer = 0.0
		if _charm_timer <= 0.0 and _charm_fx != null and is_instance_valid(_charm_fx):
			_charm_fx.queue_free()
			_charm_fx = null

	# 定时刷新 283 应援补给箱
	_crate_timer -= delta
	if _crate_timer <= 0.0:
		_crate_timer = 18.0
		if crates_node.get_child_count() < MAX_CRATES:
			var half: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(120.0, 120.0)
			_spawn_crate(Vector2(randf_range(-half.x, half.x), randf_range(-half.y, half.y)))

	# 每 40 秒触发一次特色怪潮
	_swarm_timer -= delta
	if _swarm_timer <= 0.0:
		_swarm_timer = 40.0
		_trigger_swarm_wave()

	# 4 阶段 Boss 自动触发 / 无限模式高频 Boss 循环
	if endless_mode:
		_endless_boss_timer -= delta
		if _endless_boss_timer <= 0.0:
			_endless_boss_timer = 42.0
			_spawn_endless_boss()
	elif _boss_stage < BOSS_STAGE_TIMES.size() and elapsed_time >= BOSS_STAGE_TIMES[_boss_stage]:
		_trigger_next_boss_stage()

	# 4 类细分小怪波次刷怪
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		var hard_rate: float = 0.78 if hard_mode else 1.0
		var interval: float = maxf(0.24, (0.92 - elapsed_time * 0.0038) * hard_rate)
		_spawn_timer = interval
		var batch: int = 3 if elapsed_time < 45.0 else (5 if elapsed_time < 120.0 else 7)
		if hard_mode:
			batch += 1
		for i in range(batch):
			if enemies_node.get_child_count() >= MAX_ENEMIES:
				break
			_spawn_enemy(_pick_minion_type())


func _trigger_swarm_wave() -> void:
	_swarm_idx = (_swarm_idx + 1) % 3
	AudioManager.play_sfx("boss_warn", -7.0, 1.35)
	var lim: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(45.0, 45.0)
	match _swarm_idx:
		1:
			hud.show_ult_banner("★ 怪潮警报！卓帕卡布拉高速突袭群！ ★")
			var count: int = 14 if hard_mode else 11
			for i in range(count):
				if enemies_node.get_child_count() >= MAX_ENEMIES:
					break
				var ang: float = TAU * float(i) / float(count)
				var pos: Vector2 = player.global_position + Vector2.from_angle(ang) * 520.0
				pos.x = clampf(pos.x, -lim.x, lim.x)
				pos.y = clampf(pos.y, -lim.y, lim.y)
				_spawn_enemy_at("chupacabra", pos)
		2:
			hud.show_ult_banner("★ 怪潮警报！自爆德比与射线包围网！ ★")
			for i in range(10):
				if enemies_node.get_child_count() >= MAX_ENEMIES:
					break
				var ang: float = TAU * float(i) / 10.0
				var pos: Vector2 = player.global_position + Vector2.from_angle(ang) * 480.0
				pos.x = clampf(pos.x, -lim.x, lim.x)
				pos.y = clampf(pos.y, -lim.y, lim.y)
				_spawn_enemy_at("bomb_debitaro" if i % 3 != 0 else "ranged_grunt", pos)
		0:
			hud.show_ult_banner("★ 怪潮警报！狂热粉丝暴走 + 巨型德比！ ★")
			_spawn_enemy("elite_debitaro")
			for i in range(12):
				if enemies_node.get_child_count() >= MAX_ENEMIES:
					break
				_spawn_enemy("minion")


func _pick_minion_type() -> String:
	var r: float = randf()
	if elapsed_time < 25.0:
		return "debitaro" if r < 0.75 else "minion"
	elif elapsed_time < 45.0:
		if r < 0.45:
			return "debitaro"
		elif r < 0.72:
			return "minion"
		else:
			return "chupacabra"
	elif elapsed_time < 65.0:
		if r < 0.32:
			return "debitaro"
		elif r < 0.56:
			return "minion"
		elif r < 0.78:
			return "chupacabra"
		else:
			return "ranged_grunt"
	else:
		if r < 0.24:
			return "debitaro"
		elif r < 0.44:
			return "minion"
		elif r < 0.66:
			return "chupacabra"
		elif r < 0.84:
			return "ranged_grunt"
		else:
			return "bomb_debitaro"


func _trigger_next_boss_stage() -> void:
	_boss_stage += 1
	AudioManager.play_sfx("boss_warn", -3.0)
	_shake_amount = 14.0

	match _boss_stage:
		1:
			_spawn_stage_bosses(["boss_amana"], "阶段 Boss 1 · 大崎甘奈", "WARNING! 大崎甘奈携飓风与退堂鼓登场！", 0.58)
		2:
			_spawn_stage_bosses(["boss_tenka"], "阶段 Boss 2 · 大崎甜花", "WARNING! 大崎甜花降临！小心关灯与德比军团！", 0.58)
		3:
			_spawn_stage_bosses(["boss_amana", "boss_tenka"], "阶段 Boss 3 · 甘奈 & 甜花 双子合体！", "WARNING! 大崎双子联手出击！！", 1.0)
		4:
			_spawn_stage_bosses(["boss_producer"], "最终 Boss · 制作人（P）终极特训！", "WARNING! 制作人（P）发起终极特训！！", 1.0)


func _spawn_stage_bosses(boss_ids: Array[String], bar_title: String, warn_text: String, hp_mult: float = 1.0) -> void:
	_boss_bar_title = bar_title
	var stage_list: Array[Node2D] = []
	var lim: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(65.0, 65.0)
	var base_ang: float = randf() * TAU
	var n: int = boss_ids.size()
	for i in range(n):
		var bid: String = boss_ids[i]
		var spawn_pos: Vector2
		if n >= 2:
			# 双子等复数 Boss 从果穗正反两头（相隔 180°）夹击登场，不再叠在一起
			var ang: float = base_ang + TAU * float(i) / float(n)
			spawn_pos = player.global_position + Vector2.from_angle(ang) * 560.0
			spawn_pos.x = clampf(spawn_pos.x, -lim.x, lim.x)
			spawn_pos.y = clampf(spawn_pos.y, -lim.y, lim.y)
		else:
			spawn_pos = _pick_arena_spawn_pos()
		var b: Node2D = _spawn_enemy_at(bid, spawn_pos)
		if hp_mult != 1.0:
			b.max_hp *= hp_mult
			b.hp = b.max_hp
			if b.has_method("_update_hp_bar"):
				b._update_hp_bar()
		b.boss_hp_changed.connect(_on_boss_hp_changed)
		b.boss_special_event.connect(_on_boss_special_event)
		_active_bosses.append(b)
		stage_list.append(b)
	_stage_bosses[_boss_stage] = stage_list

	_recalc_boss_bar(true, warn_text)


func _recalc_boss_bar(show_warn: bool = false, warn_text: String = "") -> void:
	var alive: Array[Node2D] = []
	var cur_sum: float = 0.0
	var max_sum: float = 0.0
	for b in _active_bosses:
		if is_instance_valid(b) and not b.get("is_dead"):
			alive.append(b)
			cur_sum += maxf(0.0, float(b.hp))
			max_sum += float(b.max_hp)
	_active_bosses = alive
	if alive.is_empty():
		hud.update_boss_hp(0.0, 1.0)
		return
	if show_warn:
		_boss_bar_total_max = maxf(max_sum, 1.0)
		hud.show_boss_bar(_boss_bar_title, _boss_bar_total_max, warn_text)
	hud.update_boss_hp(cur_sum, maxf(_boss_bar_total_max, max_sum))


func _on_boss_hp_changed(_boss: Node2D, _cur: float, _max: float) -> void:
	_recalc_boss_bar(false)


func _on_boss_special_event(event_name: String, payload: Dictionary) -> void:
	match event_name:
		"banner":
			hud.show_ult_banner(payload.get("text", ""))
		"amana_drum":
			_shake_amount = maxf(_shake_amount, 8.0)
			_spawn_shockwave_fx(payload.get("pos", Vector2.ZERO), 3.2, Color(1.0, 0.85, 0.30, 0.85))
			hud.show_ult_banner("♪ 甘奈打退堂鼓了！全场小怪狂暴加速！ ♪")
		"tenka_lights_out":
			var dur: float = float(payload.get("duration", 6.0))
			hud.trigger_lights_out(dur)
			hud.show_ult_banner("★ 甜花关灯了！视野大幅受限！ ★")
		"tenka_summon":
			var pos: Vector2 = payload.get("pos", player.global_position)
			hud.show_ult_banner("★ 甜花召唤了闪光精英德比大军！ ★")
			var total_summons: int = 12
			for i in range(total_summons):
				if enemies_node.get_child_count() >= MAX_ENEMIES + 14:
					break
				var ang: float = TAU * float(i) / float(total_summons)
				var rad: float = 95.0 if i < 6 else 145.0
				var spawn_p: Vector2 = pos + Vector2.from_angle(ang) * rad
				var lim: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(40.0, 40.0)
				spawn_p.x = clampf(spawn_p.x, -lim.x, lim.x)
				spawn_p.y = clampf(spawn_p.y, -lim.y, lim.y)
				var sid: String = "bomb_debitaro" if (i == 1 or i == 7) else "debitaro"
				var minion: Node2D = _spawn_enemy_at(sid, spawn_p)
				# 其中 2 只升级为全身金光闪烁的「闪光精英德比太郎」
				if i == 0 or i == 6:
					minion.make_shiny_elite()
		"producer_teleport_warn":
			var tpos: Vector2 = payload.get("pos", player.global_position)
			hud.show_ult_banner("★ 制作人预判瞬移拦截！ ★")
			_spawn_shockwave_fx(tpos, 1.15, Color(1.0, 0.22, 0.25, 0.95))
		"producer_charm":
			_charm_boss = payload.get("boss", null)
			_charm_timer = float(payload.get("duration", 3.0))
			hud.show_ult_banner("★ 制作人发动 Charming！全员被吸向身旁！ ★")
			if _charm_fx != null and is_instance_valid(_charm_fx):
				_charm_fx.queue_free()
			_charm_fx = Sprite2D.new()
			_charm_fx.texture = load("res://assets/sprites/fx_charm_ring.png")
			_charm_fx.scale = Vector2(2.1, 2.1)
			_charm_fx.z_index = 2
			effects_node.add_child(_charm_fx)


func _spawn_crate(pos: Vector2) -> void:
	var c: StaticBody2D = CRATE_SCENE.instantiate()
	crates_node.add_child(c)
	c.global_position = pos
	c.setup(pickups_node)


func _pick_arena_spawn_pos() -> Vector2:
	var limit: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(45.0, 45.0)
	for _attempt in range(8):
		var angle: float = randf() * TAU
		var dist: float = randf_range(500.0, 660.0)
		var pos: Vector2 = player.global_position + Vector2.from_angle(angle) * dist
		if absf(pos.x) <= limit.x and absf(pos.y) <= limit.y:
			return pos
	var fallback := Vector2(randf_range(-limit.x, limit.x), randf_range(-limit.y, limit.y))
	if fallback.distance_to(player.global_position) < 420.0:
		fallback = -player.global_position.normalized() * 520.0
		fallback.x = clampf(fallback.x, -limit.x, limit.x)
		fallback.y = clampf(fallback.y, -limit.y, limit.y)
	return fallback


func _spawn_enemy(enemy_id: String) -> Node2D:
	return _spawn_enemy_at(enemy_id, _pick_arena_spawn_pos())


func _spawn_enemy_at(enemy_id: String, pos: Vector2) -> Node2D:
	var e: CharacterBody2D = ENEMY_SCENE.instantiate()
	e.global_position = pos
	var time_scale: float = 1.0 + elapsed_time / 145.0
	var is_boss_id: bool = bool(GameData.ENEMIES.get(enemy_id, {}).get("is_boss", false))
	var lvl_bonus: float = 0.0
	if not is_boss_id and is_instance_valid(player):
		# 改为温和加法成长（每级 +4.5%），避免与时间曲线叠乘导致后期小怪血量爆炸
		lvl_bonus = maxf(0.0, float(player.level - 1)) * 0.045
	var diff: float = (time_scale + lvl_bonus) * (1.28 if hard_mode else 1.0)
	if endless_mode and not is_boss_id:
		# 无限模式下小怪血量按波次指数陡增（每波 ×1.28），确保后期压迫感持续拉高
		var wave_scale: float = pow(1.28, float(maxi(_endless_boss_wave, 1)))
		diff *= wave_scale
	enemies_node.add_child(e)
	e.setup(enemy_id, player, diff, pickups_node, effects_node, projectiles_node)
	if hard_mode:
		e.contact_damage *= 1.25
	if endless_mode and _endless_boss_wave > 0:
		e.contact_damage *= (1.0 + _endless_boss_wave * 0.22)
	e.died.connect(_on_enemy_died)
	return e


func _on_player_ultimate(pos: Vector2, damage: float) -> void:
	_shake_amount = 16.0
	hud.show_ult_banner("★ 絶対正義 EVERY DAY!! ★")
	_spawn_shockwave_fx(pos, 3.6, Color(1.0, 0.92, 0.45))

	for proj in projectiles_node.get_children():
		if is_instance_valid(proj) and proj.get("mode") == 3:
			proj.queue_free()

	var radius2: float = 460.0 * 460.0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or e.get("is_dead") or not e.has_method("take_damage"):
			continue
		if e.global_position.distance_squared_to(pos) <= radius2:
			var kb: Vector2 = (e.global_position - pos).normalized() * 320.0
			e.take_damage(damage, kb, Color(1.0, 0.85, 0.22))


func _on_bomb_blast(pos: Vector2, damage: float) -> void:
	_shake_amount = 14.0
	hud.show_ult_banner("★ 特摄爆破！全屏清场！ ★")
	_spawn_shockwave_fx(pos, 4.4, Color(1.0, 0.48, 0.35))
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or e.get("is_dead") or not e.has_method("take_damage"):
			continue
		if e.global_position.distance_squared_to(pos) <= 680.0 * 680.0:
			var kb: Vector2 = (e.global_position - pos).normalized() * 260.0
			e.take_damage(damage, kb, Color(1.0, 0.42, 0.30))


func _spawn_shockwave_fx(pos: Vector2, target_scale: float, tint: Color) -> void:
	var fx := Sprite2D.new()
	fx.texture = load("res://assets/sprites/fx_ult_ring.png")
	fx.global_position = pos
	fx.scale = Vector2(0.3, 0.3)
	fx.modulate = tint
	fx.z_index = 8
	effects_node.add_child(fx)
	var tw := fx.create_tween().set_parallel(true)
	tw.tween_property(fx, "scale", Vector2(target_scale, target_scale), 0.38).set_ease(Tween.EASE_OUT)
	tw.tween_property(fx, "rotation", PI * 0.65, 0.38)
	tw.tween_property(fx, "modulate:a", 0.0, 0.42)
	tw.chain().tween_callback(fx.queue_free)


func _spawn_endless_boss() -> void:
	_endless_boss_wave += 1
	AudioManager.play_sfx("boss_warn", -3.0)
	_shake_amount = 14.0
	var hp_mult: float = 1.0 + _endless_boss_wave * 0.45
	var cycle: int = (_endless_boss_wave - 1) % 4
	match cycle:
		0:
			_spawn_stage_bosses(["boss_amana"], "无限第 %d 波 · 大崎甘奈" % _endless_boss_wave, "WARNING! 无限第 %d 波：大崎甘奈强化登场！" % _endless_boss_wave, hp_mult)
		1:
			_spawn_stage_bosses(["boss_tenka"], "无限第 %d 波 · 大崎甜花" % _endless_boss_wave, "WARNING! 无限第 %d 波：大崎甜花强化登场！" % _endless_boss_wave, hp_mult)
		2:
			_spawn_stage_bosses(["boss_amana", "boss_tenka"], "无限第 %d 波 · 大崎双子" % _endless_boss_wave, "WARNING! 无限第 %d 波：大崎双子合体来袭！" % _endless_boss_wave, hp_mult)
		3:
			_spawn_stage_bosses(["boss_producer"], "无限第 %d 波 · 制作人（P）" % _endless_boss_wave, "WARNING! 无限第 %d 波：终极制作人再临！" % _endless_boss_wave, hp_mult)


func _on_continue_endless() -> void:
	endless_mode = true
	EnemyScript.endless_no_heal_drops = true
	_endless_boss_timer = 18.0
	state = GameState.PLAYING
	get_tree().paused = false
	player.heal(player.max_hp * 0.4)
	hud.show_ult_banner("★ 无限模式开启！小怪不再掉落回血！ ★")


func _on_enemy_died(enemy: Node2D) -> void:
	kill_count += 1
	hud.update_kills(kill_count)
	player.add_ult_charge(3.5)
	if enemy.get("is_boss"):
		_recalc_boss_bar(false)
		if not endless_mode and enemy.get("enemy_id") == "boss_producer" and state == GameState.PLAYING:
			state = GameState.ENDED
			get_tree().paused = true
			AudioManager.play_sfx("victory", -3.0)
			GameData.save_run_record(true, hard_mode, elapsed_time, kill_count, player.level, 0)
			hud.show_end_screen(true, elapsed_time, kill_count, player.level, 0)
		elif endless_mode:
			if _active_bosses.is_empty():
				player.heal(25.0)
				hud.show_ult_banner("★ 无限 Boss 击破！准备迎接下一波！ ★")
		else:
			# 按各阶段独立检查：即使多组 Boss 重叠登场，每清完一组都会补发对应的放クラ招募奖励！
			for stage_num in _stage_bosses.keys():
				var s: int = int(stage_num)
				if s < 1 or s > 3 or _stage_recruit_granted.has(s):
					continue
				var list: Array = _stage_bosses[s]
				var all_dead: bool = true
				for b in list:
					if is_instance_valid(b) and not b.get("is_dead"):
						all_dead = false
						break
				if all_dead:
					_stage_recruit_granted[s] = true
					_queue_support_recruit()


func _on_player_leveled_up(new_level: int) -> void:
	if state == GameState.ENDED:
		return
	_pending_levelups += 1
	if not _lv5_recruited and new_level >= 5:
		_lv5_recruited = true
		_pending_recruits += 1
	if state == GameState.PLAYING:
		_open_next_modal()


func _queue_support_recruit() -> void:
	if state == GameState.ENDED:
		return
	var avail: Array[Dictionary] = player.weapon_manager.get_recruit_choices(3)
	if avail.is_empty():
		return
	_pending_recruits += 1
	if state == GameState.PLAYING:
		_open_next_modal()


func _open_next_modal() -> void:
	if _pending_recruits > 0:
		var recruits: Array[Dictionary] = player.weapon_manager.get_recruit_choices(3)
		_pending_recruits -= 1
		if not recruits.is_empty():
			state = GameState.LEVEL_UP
			get_tree().paused = true
			hud.show_upgrade_choices(recruits, "★ 放クラ伙伴赶来支援！招募一位队友 ★")
			return
	if _pending_levelups > 0:
		_pending_levelups -= 1
		state = GameState.LEVEL_UP
		get_tree().paused = true
		var choices: Array[Dictionary] = player.weapon_manager.get_upgrade_choices(3)
		hud.show_upgrade_choices(choices, "★ 升级！选择一项正义强化 ★")
		return
	state = GameState.PLAYING
	get_tree().paused = false


func _on_upgrade_selected(choice: Dictionary) -> void:
	player.weapon_manager.apply_choice(choice)
	_open_next_modal()


func _on_player_died() -> void:
	state = GameState.ENDED
	get_tree().paused = true
	GameData.save_run_record(false, hard_mode, elapsed_time, kill_count, player.level, _endless_boss_wave)
	hud.show_end_screen(false, elapsed_time, kill_count, player.level, _endless_boss_wave)


func _on_start_game() -> void:
	state = GameState.PLAYING
	get_tree().paused = false


func _on_resume() -> void:
	hud.set_pause_visible(false)
	state = GameState.PLAYING
	get_tree().paused = false


func _on_restart() -> void:
	GameData.auto_start_run = true
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_return_to_base() -> void:
	GameData.auto_start_run = false
	get_tree().paused = false
	get_tree().reload_current_scene()


func _sync_loadout_hud() -> void:
	hud.update_loadout(
		player.weapon_manager.weapons,
		player.weapon_manager.evolved,
		player.weapon_manager.passives,
		player.support_manager.supports
	)
