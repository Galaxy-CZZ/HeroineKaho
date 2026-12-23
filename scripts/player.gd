extends CharacterBody2D

## 小宫果穗主角控制器：移动、Q版弹跳动画、血量、经验吸附与被动属性

signal hp_changed(current_hp: float, max_hp: float)
signal exp_changed(current_exp: int, exp_to_next: int, level: int)
signal leveled_up(new_level: int)
signal hurt_triggered()
signal died()

var max_hp: float = 100.0
var hp: float = 100.0
var base_speed: float = 235.0
var base_pickup_radius: float = 115.0

var level: int = 1
var current_exp: int = 0
var exp_to_next: int = 40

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

@onready var visual: Node2D = $Visual
@onready var sprite: Sprite2D = $Visual/Sprite2D
@onready var pickup_area: Area2D = $PickupArea
@onready var pickup_col: CollisionShape2D = $PickupArea/CollisionShape2D
@onready var weapon_manager: Node2D = $WeaponManager
@onready var camera: Camera2D = $Camera2D


func _ready() -> void:
	add_to_group("player")
	if pickup_col.shape is CircleShape2D:
		_pickup_shape = pickup_col.shape.duplicate() as CircleShape2D
		pickup_col.shape = _pickup_shape
		_pickup_shape.radius = base_pickup_radius
	pickup_area.area_entered.connect(_on_pickup_area_entered)
	hp_changed.emit(hp, max_hp)
	exp_changed.emit(current_exp, exp_to_next, level)


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if _invuln_timer > 0.0:
		_invuln_timer -= delta
	if _flash_timer > 0.0:
		_flash_timer -= delta
		sprite.modulate = Color(1.0, 0.38, 0.38) if int(_flash_timer * 24.0) % 2 == 0 else Color(1.6, 1.6, 1.6)
		if _flash_timer <= 0.0:
			sprite.modulate = Color.WHITE

	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var move_speed: float = base_speed * move_speed_mult
	velocity = input_vec * move_speed
	move_and_slide()

	if input_vec.length_squared() > 0.01:
		facing_dir = input_vec.normalized()
		if absf(input_vec.x) > 0.05:
			sprite.flip_h = input_vec.x < 0.0
		_walk_time += delta * 13.5
		var bounce: float = absf(sin(_walk_time))
		visual.position.y = -bounce * 9.0
		visual.rotation = sin(_walk_time) * 0.09
		visual.scale = Vector2(1.0 + (1.0 - bounce) * 0.06, 1.0 + bounce * 0.07)
	else:
		_walk_time += delta * 3.2
		visual.position.y = lerpf(visual.position.y, sin(_walk_time) * 1.8, 12.0 * delta)
		visual.rotation = lerpf(visual.rotation, 0.0, 14.0 * delta)
		visual.scale = visual.scale.lerp(Vector2.ONE, 12.0 * delta)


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
		exp_to_next = int(round(40.0 + (level - 1) * 26.0 + pow(level - 1, 1.35) * 8.0))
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


func get_damage_mult() -> float:
	return damage_mult


func get_cooldown_mult() -> float:
	return cooldown_mult
