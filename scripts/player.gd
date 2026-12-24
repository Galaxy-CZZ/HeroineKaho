extends CharacterBody2D

## 小宫果穗主角控制器：移动、边界限制、Q版弹跳、闪避冲刺、絶対正義大招、被动属性

signal hp_changed(current_hp: float, max_hp: float)
signal exp_changed(current_exp: int, exp_to_next: int, level: int)
signal leveled_up(new_level: int)
signal hurt_triggered()
signal died()
signal dash_state_changed(cooldown_left: float, max_cooldown: float)
signal ult_state_changed(charge: float, max_charge: float, awakening_left: float)
signal ultimate_triggered(pos: Vector2, damage: float)
signal bomb_triggered(pos: Vector2, damage: float)

const DASH_DURATION: float = 0.20
const DASH_COOLDOWN: float = 2.6
const DASH_SPEED_MULT: float = 3.1
const ULT_MAX_CHARGE: float = 100.0
const ULT_AWAKEN_DURATION: float = 5.0

var max_hp: float = 100.0
var hp: float = 100.0
var base_speed: float = 235.0
var base_pickup_radius: float = 115.0

var level: int = 1
var current_exp: int = 0
var exp_to_next: int = 60

var damage_mult: float = 1.0
var cooldown_mult: float = 1.0
var move_speed_mult: float = 1.0
var pickup_radius_mult: float = 1.0

var facing_dir: Vector2 = Vector2.RIGHT
var is_dead: bool = false

var _invuln_timer: float = 0.0
var _flash_timer: float = 0.0
var _walk_time: float = 0.0
var _pickup_shape: CircleShape2D

# 主动技能 1：英雄闪避冲刺 (Shift / 右键)
var _dash_timer: float = 0.0
var _dash_cd: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _ghost_timer: float = 0.0
var _dash_hit_ids: Dictionary = {}

# 主动技能 2：果穗大招「絶対正義 EVERY DAY!!」 (Space / E)
var _ult_charge: float = 35.0 # 开局预充 35% 方便玩家更快体验
var _awaken_timer: float = 0.0

# 外部力场（甘奈飓风推力 / 制作人 Charming 吸引）、定身控制与夏叶支援 Buff
var _external_vel: Vector2 = Vector2.ZERO
var _root_timer: float = 0.0
var _root_immune_timer: float = 0.0
var _root_label: Label = null
var _natsuha_buff_timer: float = 0.0
var _natsuha_dmg_bonus: float = 0.0

@onready var visual: Node2D = $Visual
@onready var sprite: Sprite2D = $Visual/Sprite2D
@onready var pickup_area: Area2D = $PickupArea
@onready var pickup_col: CollisionShape2D = $PickupArea/CollisionShape2D
@onready var weapon_manager: Node2D = $WeaponManager
@onready var support_manager: Node2D = $SupportManager
@onready var camera: Camera2D = $Camera2D


func _ready() -> void:
	add_to_group("player")
	if pickup_col.shape is CircleShape2D:
		_pickup_shape = pickup_col.shape.duplicate() as CircleShape2D
		pickup_col.shape = _pickup_shape
		_pickup_shape.radius = base_pickup_radius
	pickup_area.area_entered.connect(_on_pickup_area_entered)

	# 镜头限制在地图围栏附近，不露出边界外空白
	var half: Vector2 = GameData.ARENA_HALF_SIZE + Vector2(140.0, 140.0)
	camera.limit_left = int(-half.x)
	camera.limit_right = int(half.x)
	camera.limit_top = int(-half.y)
	camera.limit_bottom = int(half.y)

	# 制作人名片定身提示字
	_root_label = Label.new()
	_root_label.text = "名片定身！(Shift挣脱)"
	_root_label.position = Vector2(-88, -86)
	_root_label.add_theme_font_size_override("font_size", 15)
	_root_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.30))
	_root_label.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.12))
	_root_label.add_theme_constant_override("outline_size", 4)
	_root_label.visible = false
	_root_label.z_index = 25
	add_child(_root_label)

	hp_changed.emit(hp, max_hp)
	exp_changed.emit(current_exp, exp_to_next, level)
	dash_state_changed.emit(0.0, DASH_COOLDOWN)
	ult_state_changed.emit(_ult_charge, ULT_MAX_CHARGE, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if is_dead or get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SHIFT:
			_try_dash()
		elif event.keycode == KEY_SPACE or event.keycode == KEY_E:
			_try_ultimate()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_try_dash()


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if _invuln_timer > 0.0:
		_invuln_timer -= delta

	# 冲刺冷却更新
	if _dash_cd > 0.0:
		_dash_cd = maxf(0.0, _dash_cd - delta)
		dash_state_changed.emit(_dash_cd, DASH_COOLDOWN)

	# 大招充能与觉醒状态更新
	if _awaken_timer > 0.0:
		_awaken_timer = maxf(0.0, _awaken_timer - delta)
		ult_state_changed.emit(_ult_charge, ULT_MAX_CHARGE, _awaken_timer)
	elif _ult_charge < ULT_MAX_CHARGE:
		_ult_charge = minf(ULT_MAX_CHARGE, _ult_charge + 2.5 * delta)
		ult_state_changed.emit(_ult_charge, ULT_MAX_CHARGE, 0.0)

	if _natsuha_buff_timer > 0.0:
		_natsuha_buff_timer = maxf(0.0, _natsuha_buff_timer - delta)
	if _root_immune_timer > 0.0:
		_root_immune_timer = maxf(0.0, _root_immune_timer - delta)
	if _root_timer > 0.0:
		_root_timer = maxf(0.0, _root_timer - delta)
		if _root_label != null:
			_root_label.visible = _root_timer > 0.0
		if _root_timer <= 0.0:
			_root_immune_timer = 2.5

	# 受击闪烁 / 名片定身 / 觉醒金色光环 / 夏叶绿光特训 Buff
	if _flash_timer > 0.0:
		_flash_timer -= delta
		sprite.modulate = Color(1.0, 0.38, 0.38) if int(_flash_timer * 24.0) % 2 == 0 else Color(1.6, 1.6, 1.6)
		if _flash_timer <= 0.0:
			sprite.modulate = Color.WHITE
	elif _root_timer > 0.0:
		sprite.modulate = Color(1.0, 0.94, 0.55)
	elif _awaken_timer > 0.0:
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.018)
		sprite.modulate = Color(1.0 + 0.25 * pulse, 0.95 + 0.15 * pulse, 0.72 + 0.2 * pulse)
	elif _natsuha_buff_timer > 0.0:
		sprite.modulate = Color(0.84, 1.15, 0.90)
	else:
		sprite.modulate = Color.WHITE

	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_vec.length_squared() > 0.01:
		facing_dir = input_vec.normalized()
		if absf(input_vec.x) > 0.05:
			sprite.flip_h = input_vec.x < 0.0

	var awaken_speed_bonus: float = 1.35 if _awaken_timer > 0.0 else 1.0
	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity = _dash_dir * (base_speed * move_speed_mult * DASH_SPEED_MULT)
		_ghost_timer -= delta
		if _ghost_timer <= 0.0:
			_ghost_timer = 0.055
			_spawn_dash_ghost()
		_apply_dash_path_damage()
	elif _root_timer > 0.0:
		# 被制作人名片定身时无法自主移动（但仍可能受外力吸引，按 Shift 可挣脱）
		velocity = _external_vel
	else:
		velocity = input_vec * (base_speed * move_speed_mult * awaken_speed_bonus) + _external_vel

	_external_vel = _external_vel.lerp(Vector2.ZERO, 9.0 * delta)
	move_and_slide()

	# 强制限制果穗在地图围栏边界内
	var limit: Vector2 = GameData.ARENA_HALF_SIZE - Vector2(30.0, 30.0)
	global_position.x = clampf(global_position.x, -limit.x, limit.x)
	global_position.y = clampf(global_position.y, -limit.y, limit.y)

	# Q版二头身弹跳程序动画
	if _dash_timer > 0.0:
		visual.rotation = 0.22 if not sprite.flip_h else -0.22
		visual.scale = Vector2(1.16, 0.88)
	elif input_vec.length_squared() > 0.01:
		_walk_time += delta * (16.5 if _awaken_timer > 0.0 else 13.5)
		var bounce: float = absf(sin(_walk_time))
		visual.position.y = -bounce * 9.0
		visual.rotation = sin(_walk_time) * 0.09
		visual.scale = Vector2(1.0 + (1.0 - bounce) * 0.06, 1.0 + bounce * 0.07)
	else:
		_walk_time += delta * 3.2
		visual.position.y = lerpf(visual.position.y, sin(_walk_time) * 1.8, 12.0 * delta)
		visual.rotation = lerpf(visual.rotation, 0.0, 14.0 * delta)
		visual.scale = visual.scale.lerp(Vector2.ONE, 12.0 * delta)


func _try_dash() -> void:
	if _dash_cd > 0.0 or _dash_timer > 0.0:
		return
	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	_dash_dir = input_vec.normalized() if input_vec.length_squared() > 0.01 else facing_dir
	_dash_timer = DASH_DURATION
	_dash_cd = DASH_COOLDOWN
	_dash_hit_ids.clear()
	# 冲刺可立刻挣脱制作人名片定身！
	if _root_timer > 0.0:
		_root_timer = 0.0
		_root_immune_timer = 2.0
		if _root_label != null:
			_root_label.visible = false
	_invuln_timer = maxf(_invuln_timer, DASH_DURATION + 0.08)
	_ghost_timer = 0.0
	AudioManager.play_sfx("dagger", -6.0, 1.35)
	dash_state_changed.emit(_dash_cd, DASH_COOLDOWN)


func _apply_dash_path_damage() -> void:
	var dmg: float = 12.0 * get_damage_mult()
	var r2: float = 52.0 * 52.0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or e.get("is_dead") or not e.has_method("take_damage"):
			continue
		var eid: int = e.get_instance_id()
		if _dash_hit_ids.has(eid):
			continue
		if global_position.distance_squared_to(e.global_position) <= r2:
			_dash_hit_ids[eid] = true
			e.take_damage(dmg, _dash_dir * 165.0, Color(1.0, 0.58, 0.35))


func _spawn_dash_ghost() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = sprite.texture
	ghost.flip_h = sprite.flip_h
	ghost.scale = sprite.scale
	ghost.global_position = sprite.global_position
	ghost.modulate = Color(1.0, 0.85, 0.45, 0.55) if _awaken_timer > 0.0 else Color(1.0, 0.55, 0.60, 0.50)
	ghost.z_index = 4
	parent_node.add_child(ghost)
	var tw := ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tw.tween_callback(ghost.queue_free)


func _try_ultimate() -> void:
	if _ult_charge < ULT_MAX_CHARGE or _awaken_timer > 0.0:
		return
	_ult_charge = 0.0
	_awaken_timer = ULT_AWAKEN_DURATION
	_invuln_timer = maxf(_invuln_timer, 1.0)
	AudioManager.play_sfx("levelup", -2.0, 1.15)
	AudioManager.play_sfx("rod", -3.0, 0.85)
	ult_state_changed.emit(_ult_charge, ULT_MAX_CHARGE, _awaken_timer)
	ultimate_triggered.emit(global_position, 125.0 * damage_mult)


func add_ult_charge(amount: float) -> void:
	if is_dead or _awaken_timer > 0.0:
		return
	_ult_charge = minf(ULT_MAX_CHARGE, _ult_charge + amount)
	ult_state_changed.emit(_ult_charge, ULT_MAX_CHARGE, 0.0)


func trigger_bomb_blast(damage: float) -> void:
	bomb_triggered.emit(global_position, damage * damage_mult)


func _on_pickup_area_entered(area: Area2D) -> void:
	if is_dead:
		return
	if area.has_method("attract_to"):
		area.attract_to(self)


func take_damage(amount: float) -> void:
	if is_dead or _invuln_timer > 0.0:
		return
	hp = maxf(0.0, hp - amount)
	_invuln_timer = 0.45
	_flash_timer = 0.35
	AudioManager.play_sfx("hurt", -4.0)
	hp_changed.emit(hp, max_hp)
	hurt_triggered.emit()
	if hp <= 0.0:
		is_dead = true
		visual.rotation = -0.35
		sprite.modulate = Color(0.65, 0.65, 0.72)
		died.emit()


func heal(amount: float) -> void:
	if is_dead:
		return
	hp = minf(max_hp, hp + amount)
	hp_changed.emit(hp, max_hp)


func add_exp(amount: int) -> void:
	if is_dead:
		return
	current_exp += amount
	var leveled: bool = false
	while current_exp >= exp_to_next:
		current_exp -= exp_to_next
		level += 1
		var base_req: float = 60.0 + (level - 1) * 38.0 + pow(level - 1, 1.45) * 12.0
		if level >= 50:
			var over: float = float(level - 49)
			base_req += over * 320.0 + pow(over, 1.9) * 220.0
		exp_to_next = int(round(base_req))
		leveled = true
		leveled_up.emit(level)
	if leveled:
		AudioManager.play_sfx("levelup", -4.0)
	exp_changed.emit(current_exp, exp_to_next, level)


func apply_passive(passive_id: String) -> void:
	if not GameData.PASSIVES.has(passive_id):
		return
	var data: Dictionary = GameData.PASSIVES[passive_id]
	var stat_name: String = data["stat"]
	var val: float = float(data["per_level"])
	match stat_name:
		"damage_mult":
			damage_mult += val
		"cooldown_mult":
			cooldown_mult = maxf(0.35, cooldown_mult + val)
		"move_speed_mult":
			move_speed_mult += val
		"max_hp":
			max_hp += val
			hp = minf(max_hp, hp + val)
			hp_changed.emit(hp, max_hp)
		"pickup_radius_mult":
			pickup_radius_mult += val
			if _pickup_shape != null:
				_pickup_shape.radius = base_pickup_radius * pickup_radius_mult


func apply_root(duration: float) -> void:
	if is_dead or _dash_timer > 0.0 or _root_immune_timer > 0.0:
		return
	_root_timer = maxf(_root_timer, duration)
	if _root_label != null:
		_root_label.visible = true


func apply_external_force(force: Vector2) -> void:
	if is_dead or _dash_timer > 0.0:
		return
	_external_vel += force


func apply_natsuha_buff(duration: float, dmg_bonus: float) -> void:
	_natsuha_buff_timer = maxf(_natsuha_buff_timer, duration)
	_natsuha_dmg_bonus = maxf(_natsuha_dmg_bonus, dmg_bonus)


func get_damage_mult() -> float:
	var m: float = damage_mult * (1.25 if _awaken_timer > 0.0 else 1.0)
	if _natsuha_buff_timer > 0.0:
		m *= (1.0 + _natsuha_dmg_bonus)
	return m


func get_cooldown_mult() -> float:
	var m: float = cooldown_mult * (0.60 if _awaken_timer > 0.0 else 1.0)
	if _natsuha_buff_timer > 0.0:
		m *= 0.82
	return m
