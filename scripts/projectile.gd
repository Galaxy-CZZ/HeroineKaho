extends Area2D

## 通用投射物与技能特效：支持直线穿透、公转护身、范围星爆与 Boss 敌方弹幕

enum Mode { LINEAR, ORBIT, AOE_BURST, ENEMY_SHOT }

var mode: Mode = Mode.LINEAR
var damage: float = 15.0
var speed: float = 500.0
var direction: Vector2 = Vector2.RIGHT
var pierce: int = 1
var lifetime: float = 2.0
var is_permanent: bool = false
var hit_color: Color = Color.WHITE
var spin_speed: float = 0.0
var knockback: float = 130.0
var wind_push: float = 0.0
var root_duration: float = 0.0
var is_tornado: bool = false

# ORBIT 参数
var orbit_center: Node2D = null
var orbit_radius: float = 95.0
var orbit_angle: float = 0.0
var orbit_angular_speed: float = 4.2

# AOE_BURST 参数
var _aoe_triggered: bool = false
var _aoe_max_scale: float = 1.4
var _elapsed: float = 0.0

var _hit_enemies: Dictionary = {} # instance_id -> cooldown or true
var _shape: CircleShape2D

@onready var sprite: Sprite2D = $Sprite2D
@onready var col_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	if col_shape.shape is CircleShape2D:
		_shape = col_shape.shape.duplicate() as CircleShape2D
		col_shape.shape = _shape
	body_entered.connect(_on_body_entered)


func configure(params: Dictionary) -> void:
	if not is_node_ready():
		await ready

	mode = params.get("mode", Mode.LINEAR) as Mode
	damage = float(params.get("damage", 15.0))
	speed = float(params.get("speed", 500.0))
	direction = (params.get("direction", Vector2.RIGHT) as Vector2).normalized()
	pierce = int(params.get("pierce", 1))
	lifetime = float(params.get("lifetime", 2.0))
	is_permanent = bool(params.get("is_permanent", false))
	hit_color = params.get("color", Color.WHITE)
	spin_speed = float(params.get("spin_speed", 0.0))
	knockback = float(params.get("knockback", 130.0))
	wind_push = float(params.get("wind_push", 0.0))
	root_duration = float(params.get("root_duration", 0.0))
	is_tornado = bool(params.get("is_tornado", false))

	var tex_path: String = params.get("texture", "res://assets/sprites/proj_laser.png")
	if ResourceLoader.exists(tex_path):
		sprite.texture = load(tex_path)

	var s: float = float(params.get("scale", 1.0))
	scale = Vector2(s, s)
	sprite.modulate = params.get("tint", Color.WHITE)

	if _shape != null:
		_shape.radius = float(params.get("radius", 20.0))

	if mode == Mode.ENEMY_SHOT:
		collision_layer = 8
		collision_mask = 1
	else:
		collision_layer = 4
		collision_mask = 2

	if mode == Mode.ORBIT:
		orbit_center = params.get("orbit_center", null)
		orbit_radius = float(params.get("orbit_radius", 100.0))
		orbit_angle = float(params.get("orbit_angle", 0.0))
		orbit_angular_speed = float(params.get("orbit_angular_speed", 4.4))
		if orbit_center != null and is_instance_valid(orbit_center):
			global_position = orbit_center.global_position + Vector2.from_angle(orbit_angle) * orbit_radius
	elif mode == Mode.AOE_BURST:
		_aoe_max_scale = s
		scale = Vector2(0.25, 0.25)
	elif is_tornado:
		rotation = 0.0
	else:
		rotation = direction.angle() + float(params.get("angle_offset", 0.0))


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if not is_permanent:
		lifetime -= delta

	if mode == Mode.LINEAR or mode == Mode.ENEMY_SHOT:
		global_position += direction * speed * delta
		if is_tornado:
			# 龙卷风保持直立平移，通过高频左右翻转与微微摇摆模拟真实疾风旋转感
			sprite.flip_h = int(_elapsed * 14.0) % 2 == 0
			sprite.rotation = sin(_elapsed * 16.0) * 0.09
			sprite.scale.x = 1.0 + sin(_elapsed * 22.0) * 0.10
		elif spin_speed != 0.0:
			sprite.rotation += spin_speed * delta
	elif mode == Mode.ORBIT:
		if orbit_center == null or not is_instance_valid(orbit_center):
			queue_free()
			return
		orbit_angle += orbit_angular_speed * delta
		global_position = orbit_center.global_position + Vector2.from_angle(orbit_angle) * orbit_radius
		sprite.rotation += spin_speed * delta
		# 更新每只怪的再命中冷却
		var to_erase: Array = []
		for eid in _hit_enemies:
			_hit_enemies[eid] -= delta
			if _hit_enemies[eid] <= 0.0:
				to_erase.append(eid)
		for eid in to_erase:
			_hit_enemies.erase(eid)
		# 允许仍在接触范围内的敌人被再次切中
		for body in get_overlapping_bodies():
			_try_hit_enemy(body)
	elif mode == Mode.AOE_BURST:
		var t: float = clampf(_elapsed / 0.16, 0.0, 1.0)
		var cur_s: float = lerpf(0.25, _aoe_max_scale, t)
		scale = Vector2(cur_s, cur_s)
		sprite.rotation += 3.5 * delta
		if not _aoe_triggered and _elapsed >= 0.05:
			_aoe_triggered = true
			for body in get_overlapping_bodies():
				_try_hit_enemy(body)
		if lifetime < 0.25:
			modulate.a = clampf(lifetime / 0.25, 0.0, 1.0)

	if not is_permanent and lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if mode == Mode.ENEMY_SHOT:
		if body.is_in_group("player") and body.has_method("take_damage"):
			body.take_damage(damage)
			if wind_push > 0.0 and body.has_method("apply_external_force"):
				body.apply_external_force(direction * wind_push)
			if root_duration > 0.0 and body.has_method("apply_root"):
				body.apply_root(root_duration)
			if wind_push <= 0.0:
				queue_free()
		return

	if mode == Mode.AOE_BURST:
		if _aoe_triggered:
			_try_hit_enemy(body)
		return

	_try_hit_enemy(body)


func _try_hit_enemy(body: Node2D) -> void:
	if not body.is_in_group("enemies") or not body.has_method("take_damage"):
		return
	var eid: int = body.get_instance_id()
	if _hit_enemies.has(eid):
		return

	var kb_dir: Vector2 = direction
	if mode == Mode.ORBIT or mode == Mode.AOE_BURST:
		kb_dir = (body.global_position - global_position).normalized()
		if kb_dir.length_squared() < 0.01:
			kb_dir = Vector2.RIGHT

	body.take_damage(damage, kb_dir * knockback, hit_color)

	if mode == Mode.ORBIT:
		_hit_enemies[eid] = 0.85
	else:
		_hit_enemies[eid] = true
		pierce -= 1
		if pierce <= 0 and mode == Mode.LINEAR:
			queue_free()
