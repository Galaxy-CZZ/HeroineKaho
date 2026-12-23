extends Node2D

## 主游戏场景控制器：游戏流程、3分钟波次刷怪、精英与制作人 Boss、镜头震动

const ENEMY_SCENE: PackedScene = preload("res://scenes/enemy.tscn")
const MAX_ENEMIES: int = 120
const BOSS_SPAWN_TIME: float = 150.0 # 2分30秒登场（Demo 紧凑节奏）

enum GameState { TITLE, PLAYING, LEVEL_UP, PAUSED, ENDED }

var state: GameState = GameState.TITLE
var elapsed_time: float = 0.0
var kill_count: int = 0

var _spawn_timer: float = 0.8
var _elite1_spawned: bool = false
var _elite2_spawned: bool = false
var _boss_spawned: bool = false
var _shake_amount: float = 0.0
var _pending_levelups: int = 0

@onready var pickups_node: Node2D = $Pickups
@onready var enemies_node: Node2D = $Enemies
@onready var projectiles_node: Node2D = $Projectiles
@onready var effects_node: Node2D = $Effects
@onready var player: CharacterBody2D = $Player
@onready var hud: CanvasLayer = $HUD


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for node in [player, pickups_node, enemies_node, projectiles_node, effects_node]:
		node.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.weapon_manager.setup(player, projectiles_node)

	player.hp_changed.connect(hud.update_hp)
	player.exp_changed.connect(hud.update_exp)
	player.leveled_up.connect(_on_player_leveled_up)
	player.hurt_triggered.connect(func() -> void: _shake_amount = maxf(_shake_amount, 9.0))
	player.died.connect(_on_player_died)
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

	# 标题页时暂停世界逻辑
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
		elif event.keycode == KEY_B and state == GameState.PLAYING and not _boss_spawned:
			_spawn_boss()
		elif event.keycode == KEY_R and state == GameState.ENDED:
			_on_restart()


func _process(delta: float) -> void:
	# 镜头微震
	if _shake_amount > 0.1 and is_instance_valid(player):
		player.camera.offset = Vector2(randf_range(-_shake_amount, _shake_amount), randf_range(-_shake_amount, _shake_amount))
		_shake_amount = lerpf(_shake_amount, 0.0, 12.0 * delta)
	elif is_instance_valid(player):
		player.camera.offset = Vector2.ZERO

	if state != GameState.PLAYING:
		return

	elapsed_time += delta
	hud.update_timer(elapsed_time)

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


func _spawn_enemy(enemy_id: String) -> Node2D:
	var e: CharacterBody2D = ENEMY_SCENE.instantiate()
	var angle: float = randf() * TAU
	var dist: float = randf_range(520.0, 680.0)
	e.global_position = player.global_position + Vector2.from_angle(angle) * dist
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


func _on_enemy_died(enemy: Node2D) -> void:
	kill_count += 1
	hud.update_kills(kill_count)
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
	hud.update_weapons(player.weapon_manager.weapons, player.weapon_manager.evolved)
