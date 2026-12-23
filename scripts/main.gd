extends Node2D

## 主游戏场景控制器：有边界竞技场、3分钟波次、283补给箱、果穗大招冲击波与制作人 Boss

const ENEMY_SCENE: PackedScene = preload("res://scenes/enemy.tscn")
const CRATE_SCENE: PackedScene = preload("res://scenes/crate.tscn")
const MAX_ENEMIES: int = 120
const MAX_CRATES: int = 5
const BOSS_SPAWN_TIME: float = 150.0 # 2分30秒登场

enum GameState { TITLE, PLAYING, LEVEL_UP, PAUSED, ENDED }

var state: GameState = GameState.TITLE
var elapsed_time: float = 0.0
var kill_count: int = 0

var _spawn_timer: float = 0.8
var _crate_timer: float = 16.0
var _elite1_spawned: bool = false
var _elite2_spawned: bool = false
var _boss_spawned: bool = false
var _shake_amount: float = 0.0
var _pending_levelups: int = 0

@onready var crates_node: Node2D = $Crates
@onready var pickups_node: Node2D = $Pickups
@onready var enemies_node: Node2D = $Enemies
@onready var projectiles_node: Node2D = $Projectiles
@onready var effects_node: Node2D = $Effects
@onready var player: CharacterBody2D = $Player
@onready var hud: CanvasLayer = $HUD


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for node in [player, crates_node, pickups_node, enemies_node, projectiles_node, effects_node]:
		node.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.weapon_manager.setup(player, projectiles_node)

	player.hp_changed.connect(hud.update_hp)
	player.exp_changed.connect(hud.update_exp)
	player.leveled_up.connect(_on_player_leveled_up)
	player.hurt_triggered.connect(func() -> void: _shake_amount = maxf(_shake_amount, 9.0))
	player.died.connect(_on_player_died)
	player.dash_state_changed.connect(hud.update_dash)
	player.ult_state_changed.connect(hud.update_ult)
	player.ultimate_triggered.connect(_on_player_ultimate)
	player.bomb_triggered.connect(_on_bomb_blast)
	player.weapon_manager.loadout_changed.connect(_sync_weapon_hud)

	hud.start_game_requested.connect(_on_start_game)
	hud.upgrade_selected.connect(_on_upgrade_selected)
	hud.restart_requested.connect(_on_restart)
	hud.resume_requested.connect(_on_resume)

	_sync_weapon_hud()
	hud.update_hp(player.hp, player.max_hp)
	hud.update_exp(player.current_exp, player.exp_to_next, player.level)
	hud.update_timer(0.0)
	hud.update_kills(0)

	# 开局先放 2 个 283 应援补给箱在附近
	_spawn_crate(Vector2(260, -140))
	_spawn_crate(Vector2(-280, 160))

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
		elif event.keycode == KEY_B and state == GameState.PLAYING and not _boss_spawned:
			_spawn_boss()
		elif event.keycode == KEY_R and state == GameState.ENDED:
			_on_restart()


func _process(delta: float) -> void:
	if _shake_amount > 0.1 and is_instance_valid(player):
		player.camera.offset = Vector2(randf_range(-_shake_amount, _shake_amount), randf_range(-_shake_amount, _shake_amount))
		_shake_amount = lerpf(_shake_amount, 0.0, 12.0 * delta)
	elif is_instance_valid(player):
		player.camera.offset = Vector2.ZERO

	if state != GameState.PLAYING:
		return

	elapsed_time += delta
	hud.update_timer(elapsed_time)

	# 定时刷新 283 应援补给箱
	_crate_timer -= delta
	if _crate_timer <= 0.0:
		_crate_timer = 18.0
		if crates_node.get_child_count() < MAX_CRATES:
			var half: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(120.0, 120.0)
			_spawn_crate(Vector2(randf_range(-half.x, half.x), randf_range(-half.y, half.y)))

	# 定时精英与制作人 Boss
	if not _elite1_spawned and elapsed_time >= 55.0:
		_elite1_spawned = true
		_spawn_enemy("elite_debitaro")
	if not _elite2_spawned and elapsed_time >= 110.0:
		_elite2_spawned = true
		_spawn_enemy("elite_debitaro")
		_spawn_enemy("elite_debitaro")
	if not _boss_spawned and elapsed_time >= BOSS_SPAWN_TIME:
		_spawn_boss()

	# 常规波次刷怪
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		var interval: float = maxf(0.32, 1.05 - elapsed_time * 0.0045)
		_spawn_timer = interval
		var batch: int = 2 if elapsed_time < 45.0 else (3 if elapsed_time < 105.0 else 4)
		for i in range(batch):
			if enemies_node.get_child_count() >= MAX_ENEMIES:
				break
			var eid: String = "debitaro"
			if elapsed_time >= 35.0 and randf() < 0.45:
				eid = "minion"
			_spawn_enemy(eid)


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
	# 若果穗贴在角落，从场地另一侧安全刷出
	var fallback := Vector2(randf_range(-limit.x, limit.x), randf_range(-limit.y, limit.y))
	if fallback.distance_to(player.global_position) < 420.0:
		fallback = -player.global_position.normalized() * 520.0
		fallback.x = clampf(fallback.x, -limit.x, limit.x)
		fallback.y = clampf(fallback.y, -limit.y, limit.y)
	return fallback


func _spawn_enemy(enemy_id: String) -> Node2D:
	var e: CharacterBody2D = ENEMY_SCENE.instantiate()
	e.global_position = _pick_arena_spawn_pos()
	var diff: float = 1.0 + elapsed_time / 120.0
	enemies_node.add_child(e)
	e.setup(enemy_id, player, diff, pickups_node, effects_node, projectiles_node)
	e.died.connect(_on_enemy_died)
	return e


func _spawn_boss() -> void:
	_boss_spawned = true
	AudioManager.play_sfx("boss_warn", -3.0)
	_shake_amount = 14.0
	var boss: Node2D = _spawn_enemy("boss_producer")
	hud.show_boss_bar(boss.enemy_name, boss.max_hp)
	boss.boss_hp_changed.connect(hud.update_boss_hp)


func _on_player_ultimate(pos: Vector2, damage: float) -> void:
	_shake_amount = 16.0
	hud.show_ult_banner("★ 絶対正義 EVERY DAY!! ★")
	_spawn_shockwave_fx(pos, 3.6, Color(1.0, 0.92, 0.45))

	# 清除场上敌方弹幕
	for proj in projectiles_node.get_children():
		if is_instance_valid(proj) and proj.get("mode") == 3: # Mode.ENEMY_SHOT
			proj.queue_free()

	# 对大范围内敌人造成巨额伤害与强击退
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


func _on_enemy_died(enemy: Node2D) -> void:
	kill_count += 1
	hud.update_kills(kill_count)
	player.add_ult_charge(4.0)
	if enemy.get("is_boss") and state == GameState.PLAYING:
		state = GameState.ENDED
		get_tree().paused = true
		AudioManager.play_sfx("victory", -3.0)
		hud.show_end_screen(true, elapsed_time, kill_count, player.level)


func _on_player_leveled_up(_new_level: int) -> void:
	if state == GameState.ENDED:
		return
	_pending_levelups += 1
	if state == GameState.PLAYING:
		_open_next_levelup()


func _open_next_levelup() -> void:
	if _pending_levelups <= 0:
		state = GameState.PLAYING
		get_tree().paused = false
		return
	_pending_levelups -= 1
	state = GameState.LEVEL_UP
	get_tree().paused = true
	var choices: Array[Dictionary] = player.weapon_manager.get_upgrade_choices(3)
	hud.show_upgrade_choices(choices)


func _on_upgrade_selected(choice: Dictionary) -> void:
	player.weapon_manager.apply_choice(choice)
	_open_next_levelup()


func _on_player_died() -> void:
	state = GameState.ENDED
	get_tree().paused = true
	hud.show_end_screen(false, elapsed_time, kill_count, player.level)


func _on_start_game() -> void:
	state = GameState.PLAYING
	get_tree().paused = false


func _on_resume() -> void:
	hud.set_pause_visible(false)
	state = GameState.PLAYING
	get_tree().paused = false


func _on_restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _sync_weapon_hud() -> void:
	hud.update_loadout(
		player.weapon_manager.weapons,
		player.weapon_manager.evolved,
		player.weapon_manager.passives
	)
