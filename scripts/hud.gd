extends CanvasLayer

## 日系特摄英雄风 HUD：标题页、血条/经验条、Boss 血条、升级三选一、暂停与结算

signal start_game_requested()
signal upgrade_selected(choice: Dictionary)
signal restart_requested()
signal resume_requested()

var _root: Control
var _exp_bar: ProgressBar
var _lvl_label: Label
var _timer_label: Label
var _kill_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _weapon_bar: HBoxContainer

var _boss_box: VBoxContainer
var _boss_name_label: Label
var _boss_hp_bar: ProgressBar
var _warning_label: Label
var _warning_timer: float = 0.0

var _title_overlay: ColorRect
var _levelup_overlay: ColorRect
var _cards_box: HBoxContainer
var _pause_overlay: ColorRect
var _end_overlay: ColorRect
var _end_title: Label
var _end_stats: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _process(delta: float) -> void:
	if _warning_timer > 0.0:
		_warning_timer -= delta
		_warning_label.visible = true
		_warning_label.modulate.a = 0.55 + 0.45 * absf(sin(_warning_timer * 10.0))
		if _warning_timer <= 0.0:
			_warning_label.visible = false


func _make_panel_style(bg: Color, border: Color, radius: int = 12, border_w: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _make_bar_style(col: Color, radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	return sb


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 顶部经验条
	_exp_bar = ProgressBar.new()
	_exp_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_exp_bar.offset_bottom = 22
	_exp_bar.show_percentage = false
	_exp_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.12, 0.12, 0.18, 0.88), 0))
	_exp_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.28, 0.78, 1.0, 1.0), 0))
	_root.add_child(_exp_bar)

	_lvl_label = Label.new()
	_lvl_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_lvl_label.offset_left = -150
	_lvl_label.offset_right = -14
	_lvl_label.offset_top = 0
	_lvl_label.offset_bottom = 22
	_lvl_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lvl_label.add_theme_font_size_override("font_size", 15)
	_lvl_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_lvl_label.add_theme_constant_override("outline_size", 4)
	_lvl_label.text = "LV. 1"
	_root.add_child(_lvl_label)

	# 左上角状态盒（果穗血条 + 武器栏）
	var top_left := VBoxContainer.new()
	top_left.position = Vector2(18, 34)
	top_left.add_theme_constant_override("separation", 8)
	_root.add_child(top_left)

	var hp_panel := PanelContainer.new()
	hp_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.12, 0.10, 0.16, 0.82), Color(0.95, 0.28, 0.34), 10, 2))
	top_left.add_child(hp_panel)

	var hp_vbox := VBoxContainer.new()
	hp_vbox.custom_minimum_size = Vector2(240, 0)
	hp_panel.add_child(hp_vbox)

	_hp_label = Label.new()
	_hp_label.text = "小宫果穗  HP 100 / 100"
	_hp_label.add_theme_font_size_override("font_size", 15)
	hp_vbox.add_child(_hp_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(240, 16)
	_hp_bar.show_percentage = false
	_hp_bar.value = 100.0
	_hp_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.2, 0.12, 0.15), 5))
	_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.95, 0.25, 0.34), 5))
	hp_vbox.add_child(_hp_bar)

	_weapon_bar = HBoxContainer.new()
	_weapon_bar.add_theme_constant_override("separation", 6)
	top_left.add_child(_weapon_bar)

	# 顶部中央计时器 & 击杀数
	var top_center := VBoxContainer.new()
	top_center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_center.offset_left = -110
	top_center.offset_right = 110
	top_center.offset_top = 30
	top_center.alignment = BoxContainer.ALIGNMENT_CENTER
	_root.add_child(top_center)

	_timer_label = Label.new()
	_timer_label.text = "00:00"
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 30)
	_timer_label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.12))
	_timer_label.add_theme_constant_override("outline_size", 6)
	top_center.add_child(_timer_label)

	_kill_label = Label.new()
	_kill_label.text = "击倒: 0"
	_kill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kill_label.add_theme_font_size_override("font_size", 16)
	_kill_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_kill_label.add_theme_constant_override("outline_size", 4)
	top_center.add_child(_kill_label)

	# Boss 专属血条
	_boss_box = VBoxContainer.new()
	_boss_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_box.offset_left = -260
	_boss_box.offset_right = 260
	_boss_box.offset_top = 98
	_boss_box.visible = false
	_root.add_child(_boss_box)

	_boss_name_label = Label.new()
	_boss_name_label.text = "制作人（P）· 终极特训"
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name_label.add_theme_font_size_override("font_size", 18)
	_boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
	_boss_name_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_boss_name_label.add_theme_constant_override("outline_size", 5)
	_boss_box.add_child(_boss_name_label)

	_boss_hp_bar = ProgressBar.new()
	_boss_hp_bar.custom_minimum_size = Vector2(520, 20)
	_boss_hp_bar.show_percentage = false
	_boss_hp_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.15, 0.08, 0.12, 0.9), 6))
	_boss_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(1.0, 0.35, 0.20, 1.0), 6))
	_boss_box.add_child(_boss_hp_bar)

	# Boss 警告横幅
	_warning_label = Label.new()
	_warning_label.set_anchors_preset(Control.PRESET_CENTER)
	_warning_label.offset_left = -360
	_warning_label.offset_right = 360
	_warning_label.offset_top = -120
	_warning_label.offset_bottom = -60
	_warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warning_label.add_theme_font_size_override("font_size", 32)
	_warning_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.28))
	_warning_label.add_theme_color_override("font_outline_color", Color.WHITE)
	_warning_label.add_theme_constant_override("outline_size", 7)
	_warning_label.text = "WARNING! 制作人（P）发起终极特训！"
	_warning_label.visible = false
	_root.add_child(_warning_label)

	_build_title_overlay()
	_build_levelup_overlay()
	_build_pause_overlay()
	_build_end_overlay()


func _build_title_overlay() -> void:
	_title_overlay = ColorRect.new()
	_title_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_overlay.color = Color(0.08, 0.07, 0.14, 0.72)
	_root.add_child(_title_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.12, 0.22, 0.96), Color(0.98, 0.32, 0.35), 18, 4))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(520, 0)
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "Heroine Kaho · 绝对正义幸存者"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.32))
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "デビ太郎 vs ジャスティスV · 小宫果穗特摄英雄大作战"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color(0.92, 0.92, 0.98))
	vbox.add_child(sub)

	var tips := Label.new()
	tips.text = "操作说明：\nWASD / 方向键：移动果穗（武器自动释放）\n收集经验宝石升级 Justice V 武器，满级+对应被动可触发★超武进化★！\nESC：暂停    M：静音    B：直接召唤制作人 Boss 试玩"
	tips.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tips.add_theme_font_size_override("font_size", 15)
	tips.add_theme_color_override("font_color", Color(0.84, 0.88, 0.95))
	vbox.add_child(tips)

	var btn := Button.new()
	btn.text = "★ 开始出击！ ★"
	btn.custom_minimum_size = Vector2(240, 52)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 22)
	btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.92, 0.24, 0.30), Color(1.0, 0.88, 0.35), 12, 3))
	btn.add_theme_stylebox_override("hover", _make_panel_style(Color(1.0, 0.34, 0.38), Color.WHITE, 12, 3))
	btn.pressed.connect(func() -> void:
		_title_overlay.visible = false
		start_game_requested.emit()
	)
	vbox.add_child(btn)


func _build_levelup_overlay() -> void:
	_levelup_overlay = ColorRect.new()
	_levelup_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_levelup_overlay.color = Color(0.05, 0.05, 0.12, 0.72)
	_levelup_overlay.visible = false
	_root.add_child(_levelup_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_levelup_overlay.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)

	var header := Label.new()
	header.text = "★ 升级！选择一项正义强化 ★"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 28)
	header.add_theme_color_override("font_color", Color(1.0, 0.90, 0.35))
	header.add_theme_color_override("font_outline_color", Color.BLACK)
	header.add_theme_constant_override("outline_size", 6)
	vbox.add_child(header)

	_cards_box = HBoxContainer.new()
	_cards_box.add_theme_constant_override("separation", 18)
	_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(_cards_box)


func _build_pause_overlay() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.color = Color(0.05, 0.05, 0.10, 0.65)
	_pause_overlay.visible = false
	_root.add_child(_pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.12, 0.20, 0.95), Color(1.0, 0.62, 0.22), 16, 3))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(280, 0)
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var lbl := Label.new()
	lbl.text = "游戏暂停"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 26)
	vbox.add_child(lbl)

	var resume_btn := Button.new()
	resume_btn.text = "继续战斗"
	resume_btn.custom_minimum_size = Vector2(200, 44)
	resume_btn.pressed.connect(func() -> void:
		_pause_overlay.visible = false
		resume_requested.emit()
	)
	vbox.add_child(resume_btn)

	var restart_btn := Button.new()
	restart_btn.text = "重新开始"
	restart_btn.custom_minimum_size = Vector2(200, 44)
	restart_btn.pressed.connect(func() -> void:
		restart_requested.emit()
	)
	vbox.add_child(restart_btn)


func _build_end_overlay() -> void:
	_end_overlay = ColorRect.new()
	_end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.color = Color(0.06, 0.05, 0.12, 0.78)
	_end_overlay.visible = false
	_root.add_child(_end_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.12, 0.22, 0.96), Color(1.0, 0.82, 0.28), 18, 4))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(420, 0)
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	_end_title = Label.new()
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.add_theme_font_size_override("font_size", 32)
	vbox.add_child(_end_title)

	_end_stats = Label.new()
	_end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_stats.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_end_stats)

	var btn := Button.new()
	btn.text = "再来一局 (R)"
	btn.custom_minimum_size = Vector2(220, 48)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.92, 0.24, 0.30), Color(1.0, 0.88, 0.35), 10, 3))
	btn.pressed.connect(func() -> void:
		restart_requested.emit()
	)
	vbox.add_child(btn)


func update_hp(cur: float, max_val: float) -> void:
	_hp_bar.max_value = max_val
	_hp_bar.value = cur
	_hp_label.text = "小宫果穗  HP %d / %d" % [int(ceilf(cur)), int(ceilf(max_val))]


func update_exp(cur: int, needed: int, lvl: int) -> void:
	_exp_bar.max_value = maxf(float(needed), 1.0)
	_exp_bar.value = float(cur)
	_lvl_label.text = "LV. %d" % lvl


func update_timer(seconds: float) -> void:
	var mins: int = int(seconds) / 60
	var secs: int = int(seconds) % 60
	_timer_label.text = "%02d:%02d" % [mins, secs]


func update_kills(kills: int) -> void:
	_kill_label.text = "击倒: %d" % kills


func update_weapons(weapons: Dictionary, evolved: Dictionary) -> void:
	for child in _weapon_bar.get_children():
		child.queue_free()
	for wid in weapons.keys():
		var data: Dictionary = GameData.WEAPONS[wid]
		var is_evo: bool = bool(evolved.get(wid, false))
		var slot := PanelContainer.new()
		slot.add_theme_stylebox_override(
			"panel",
			_make_panel_style(
				Color(0.16, 0.14, 0.24, 0.88),
				Color(1.0, 0.85, 0.22) if is_evo else data["hero_color"],
				8,
				2
			)
		)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		slot.add_child(hb)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(28, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if ResourceLoader.exists(data["icon"]):
			icon.texture = load(data["icon"])
		hb.add_child(icon)

		var lbl := Label.new()
		lbl.text = "★" if is_evo else ("Lv%d" % int(weapons[wid]))
		lbl.add_theme_font_size_override("font_size", 13)
		hb.add_child(lbl)

		_weapon_bar.add_child(slot)


func show_boss_bar(boss_name: String, max_hp: float) -> void:
	_boss_name_label.text = boss_name
	_boss_hp_bar.max_value = max_hp
	_boss_hp_bar.value = max_hp
	_boss_box.visible = true
	_warning_timer = 2.6


func update_boss_hp(cur: float, max_hp: float) -> void:
	_boss_hp_bar.max_value = max_hp
	_boss_hp_bar.value = cur
	if cur <= 0.0:
		_boss_box.visible = false


func show_upgrade_choices(choices: Array[Dictionary]) -> void:
	for child in _cards_box.get_children():
		child.queue_free()

	for choice in choices:
		var is_evo: bool = bool(choice.get("is_evolve", false))
		var border_col: Color = Color(1.0, 0.85, 0.22) if is_evo else choice.get("color", Color.WHITE)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(240, 260)
		btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.15, 0.13, 0.24, 0.96), border_col, 14, 4 if is_evo else 3))
		btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.24, 0.20, 0.36, 0.98), Color.WHITE, 14, 4))

		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.offset_left = 14
		vb.offset_right = -14
		vb.offset_top = 14
		vb.offset_bottom = -14
		vb.add_theme_constant_override("separation", 8)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(vb)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(68, 68)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ipath: String = choice.get("icon", "")
		if ResourceLoader.exists(ipath):
			icon.texture = load(ipath)
		vb.add_child(icon)

		var t_lbl := Label.new()
		t_lbl.text = choice.get("title", "")
		t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t_lbl.add_theme_font_size_override("font_size", 19)
		t_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.35) if is_evo else Color.WHITE)
		t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(t_lbl)

		var s_lbl := Label.new()
		s_lbl.text = choice.get("subtitle", "")
		s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s_lbl.add_theme_font_size_override("font_size", 14)
		s_lbl.add_theme_color_override("font_color", border_col)
		s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(s_lbl)

		var d_lbl := Label.new()
		d_lbl.text = choice.get("desc", "")
		d_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.add_theme_font_size_override("font_size", 14)
		d_lbl.add_theme_color_override("font_color", Color(0.86, 0.88, 0.94))
		d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(d_lbl)

		var captured_choice: Dictionary = choice
		btn.pressed.connect(func() -> void:
			_levelup_overlay.visible = false
			upgrade_selected.emit(captured_choice)
		)
		_cards_box.add_child(btn)

	_levelup_overlay.visible = true


func set_pause_visible(vis: bool) -> void:
	_pause_overlay.visible = vis


func show_end_screen(victory: bool, elapsed: float, kills: int, level: int) -> void:
	var mins: int = int(elapsed) / 60
	var secs: int = int(elapsed) % 60
	if victory:
		_end_title.text = "★ 绝对正义 · 胜利通关！ ★"
		_end_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28))
	else:
		_end_title.text = "特训失败… 下次一定赢！"
		_end_title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.45))

	_end_stats.text = "战斗时长：%02d:%02d\n击倒敌人：%d\n最终等级：LV.%d" % [mins, secs, kills, level]
	_end_overlay.visible = true
