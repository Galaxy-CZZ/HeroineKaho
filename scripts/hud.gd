extends CanvasLayer

## 日系特摄英雄风 HUD：标题页、血条/经验条、武器+被动栏、底部主动技能栏、Boss 血条、升级三选一

signal start_game_requested()
signal upgrade_selected(choice: Dictionary)
signal restart_requested()
signal return_to_base_requested()
signal resume_requested()
signal continue_endless_requested()
signal difficulty_toggled(is_hard: bool)

var _root: Control
var _exp_bar: ProgressBar
var _lvl_label: Label
var _timer_label: Label
var _kill_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _weapon_bar: HBoxContainer
var _passive_bar: HBoxContainer
var _support_bar: HBoxContainer
var _support_cd_bars: Dictionary = {}

# 甜花关灯聚光灯暗幕
var _darkness_overlay: ColorRect
var _darkness_mat: ShaderMaterial = null
var _darkness_timer: float = 0.0
var _darkness_alpha: float = 0.0

# 底部主动技能栏
var _dash_bar: ProgressBar
var _dash_label: Label
var _ult_bar: ProgressBar
var _ult_label: Label
var _ult_panel: PanelContainer
var _ult_banner: Label
var _ult_banner_timer: float = 0.0

var _boss_box: VBoxContainer
var _boss_name_label: Label
var _boss_hp_bar: ProgressBar
var _warning_label: Label
var _warning_timer: float = 0.0

var _title_overlay: ColorRect
var _diff_btn: Button
var _hard_mode: bool = false
var _levelup_overlay: ColorRect
var _levelup_header: Label
var _cards_box: HBoxContainer
var _pause_overlay: ColorRect
var _settings_overlay: ColorRect
var _bgm_slider: HSlider
var _bgm_val_label: Label
var _sfx_slider: HSlider
var _sfx_val_label: Label
var _mute_check: CheckButton
var _crt_check: CheckButton
var _end_overlay: ColorRect
var _end_title: Label
var _end_stats: Label
var _endless_btn: Button
var _records_overlay: ColorRect
var _records_list: VBoxContainer
var _crt_overlay: ColorRect
var _crt_hint: Label
var _crt_enabled: bool = true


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
	if _ult_banner_timer > 0.0:
		_ult_banner_timer -= delta
		_ult_banner.visible = true
		_ult_banner.modulate.a = clampf(_ult_banner_timer * 1.4, 0.0, 1.0)
		if _ult_banner_timer <= 0.0:
			_ult_banner.visible = false
	if _darkness_mat != null:
		if _darkness_timer > 0.0:
			if not get_tree().paused:
				_darkness_timer -= delta
			_darkness_alpha = lerpf(_darkness_alpha, 0.90, 4.5 * delta)
		else:
			_darkness_alpha = lerpf(_darkness_alpha, 0.0, 3.2 * delta)
		_darkness_overlay.visible = _darkness_alpha > 0.01
		_darkness_mat.set_shader_parameter("darkness", _darkness_alpha)


func _make_panel_style(bg: Color, border: Color, radius: int = 4, border_w: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(mini(radius, 5))
	sb.shadow_color = Color(0.03, 0.02, 0.06, 0.85)
	sb.shadow_size = 0
	sb.shadow_offset = Vector2(3, 3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _make_bar_style(col: Color, radius: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(mini(radius, 3))
	return sb


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 甜花关灯聚光灯暗幕（放在所有 HUD 控件最底层，不遮挡血条与按钮）
	_darkness_overlay = ColorRect.new()
	_darkness_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_darkness_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_darkness_overlay.visible = false
	if ResourceLoader.exists("res://assets/shaders/darkness_spotlight.gdshader"):
		_darkness_mat = ShaderMaterial.new()
		_darkness_mat.shader = load("res://assets/shaders/darkness_spotlight.gdshader")
		_darkness_overlay.material = _darkness_mat
	_root.add_child(_darkness_overlay)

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

	# 左上角状态盒（果穗血条 + 武器栏 + 被动栏）
	var top_left := VBoxContainer.new()
	top_left.position = Vector2(18, 34)
	top_left.add_theme_constant_override("separation", 6)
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

	_passive_bar = HBoxContainer.new()
	_passive_bar.add_theme_constant_override("separation", 6)
	top_left.add_child(_passive_bar)

	_support_bar = HBoxContainer.new()
	_support_bar.add_theme_constant_override("separation", 6)
	top_left.add_child(_support_bar)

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

	# 底部中央主动技能栏（冲刺 + 絶対正義大招）
	var skill_row := HBoxContainer.new()
	skill_row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	skill_row.offset_left = -250
	skill_row.offset_right = 250
	skill_row.offset_top = -78
	skill_row.offset_bottom = -16
	skill_row.alignment = BoxContainer.ALIGNMENT_CENTER
	skill_row.add_theme_constant_override("separation", 14)
	_root.add_child(skill_row)

	var dash_panel := PanelContainer.new()
	dash_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.12, 0.12, 0.20, 0.86), Color(0.35, 0.78, 1.0), 10, 2))
	skill_row.add_child(dash_panel)
	var dash_vb := VBoxContainer.new()
	dash_vb.custom_minimum_size = Vector2(180, 0)
	dash_panel.add_child(dash_vb)
	_dash_label = Label.new()
	_dash_label.text = "[Shift/右键] 闪避冲刺 · 就绪"
	_dash_label.add_theme_font_size_override("font_size", 13)
	dash_vb.add_child(_dash_label)
	_dash_bar = ProgressBar.new()
	_dash_bar.custom_minimum_size = Vector2(180, 12)
	_dash_bar.show_percentage = false
	_dash_bar.max_value = 100.0
	_dash_bar.value = 100.0
	_dash_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.15, 0.18, 0.26), 4))
	_dash_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.32, 0.80, 1.0), 4))
	dash_vb.add_child(_dash_bar)

	_ult_panel = PanelContainer.new()
	_ult_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.11, 0.20, 0.88), Color(1.0, 0.72, 0.22), 10, 2))
	skill_row.add_child(_ult_panel)
	var ult_vb := VBoxContainer.new()
	ult_vb.custom_minimum_size = Vector2(240, 0)
	_ult_panel.add_child(ult_vb)
	_ult_label = Label.new()
	_ult_label.text = "[Space/E] 絶対正義大招 35%"
	_ult_label.add_theme_font_size_override("font_size", 13)
	ult_vb.add_child(_ult_label)
	_ult_bar = ProgressBar.new()
	_ult_bar.custom_minimum_size = Vector2(240, 12)
	_ult_bar.show_percentage = false
	_ult_bar.max_value = 100.0
	_ult_bar.value = 35.0
	_ult_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.22, 0.16, 0.12), 4))
	_ult_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(1.0, 0.78, 0.18), 4))
	ult_vb.add_child(_ult_bar)

	# 大招台词横幅
	_ult_banner = Label.new()
	_ult_banner.set_anchors_preset(Control.PRESET_CENTER)
	_ult_banner.offset_left = -380
	_ult_banner.offset_right = 380
	_ult_banner.offset_top = -170
	_ult_banner.offset_bottom = -110
	_ult_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ult_banner.add_theme_font_size_override("font_size", 36)
	_ult_banner.add_theme_color_override("font_color", Color(1.0, 0.92, 0.28))
	_ult_banner.add_theme_color_override("font_outline_color", Color(0.85, 0.15, 0.20))
	_ult_banner.add_theme_constant_override("outline_size", 8)
	_ult_banner.visible = false
	_root.add_child(_ult_banner)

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
	_build_settings_overlay()
	_build_end_overlay()
	_build_records_overlay()
	_build_crt_overlay()


func _build_crt_overlay() -> void:
	_crt_overlay = ColorRect.new()
	_crt_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crt_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://assets/shaders/retro_crt.gdshader"):
		var mat := ShaderMaterial.new()
		mat.shader = load("res://assets/shaders/retro_crt.gdshader")
		_crt_overlay.material = mat
	_root.add_child(_crt_overlay)

	_crt_hint = Label.new()
	_crt_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_crt_hint.offset_left = -220
	_crt_hint.offset_right = -14
	_crt_hint.offset_top = -32
	_crt_hint.offset_bottom = -8
	_crt_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_crt_hint.add_theme_font_size_override("font_size", 13)
	_crt_hint.add_theme_color_override("font_color", Color(0.92, 0.90, 0.78, 0.85))
	_crt_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_crt_hint.add_theme_constant_override("outline_size", 3)
	_crt_hint.text = "[F2] 复古扫描线: 开"
	_root.add_child(_crt_hint)


func toggle_crt() -> void:
	_crt_enabled = not _crt_enabled
	_crt_overlay.visible = _crt_enabled
	_crt_hint.text = "[F2] 复古扫描线: %s" % ("开" if _crt_enabled else "关")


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
	vbox.custom_minimum_size = Vector2(540, 0)
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "Heroine Kaho · 绝对正义深红！"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.32))
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "デビ太郎 vs ジャスティスV · 小宫果穗英雄大作战"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color(0.92, 0.92, 0.98))
	vbox.add_child(sub)

	var tips := Label.new()
	tips.text = "操作说明：\nWASD / 方向键：移动果穗（匕首朝鼠标方向投掷）\nShift / 右键：无敌闪避冲刺    Space / E：释放「絶対正義」必杀技！\n达到 Lv.5 与击败每位阶段 Boss 后可专属招募放クラ队友！\nESC：暂停    M：静音    F2：复古滤镜    B：直接召唤阶段 Boss（甘奈→甜花→双子→制作人）"
	tips.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tips.add_theme_font_size_override("font_size", 15)
	tips.add_theme_color_override("font_color", Color(0.84, 0.88, 0.95))
	vbox.add_child(tips)

	_diff_btn = Button.new()
	_diff_btn.text = "当前难度：普通模式（点击切换困难）"
	_diff_btn.custom_minimum_size = Vector2(300, 38)
	_diff_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_diff_btn.add_theme_font_size_override("font_size", 15)
	_diff_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.24, 0.34), Color(0.45, 0.82, 1.0), 4, 2))
	_diff_btn.pressed.connect(func() -> void:
		_hard_mode = not _hard_mode
		if _hard_mode:
			_diff_btn.text = "当前难度：★ 困难特训 ★（怪更强更密）"
			_diff_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.38, 0.14, 0.18), Color(1.0, 0.42, 0.32), 4, 2))
		else:
			_diff_btn.text = "当前难度：普通模式（点击切换困难）"
			_diff_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.24, 0.34), Color(0.45, 0.82, 1.0), 4, 2))
		difficulty_toggled.emit(_hard_mode)
	)
	vbox.add_child(_diff_btn)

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

	var menu_row := HBoxContainer.new()
	menu_row.alignment = BoxContainer.ALIGNMENT_CENTER
	menu_row.add_theme_constant_override("separation", 12)
	vbox.add_child(menu_row)

	var records_btn := Button.new()
	records_btn.text = "★ 英雄战绩榜"
	records_btn.custom_minimum_size = Vector2(170, 40)
	records_btn.add_theme_font_size_override("font_size", 16)
	records_btn.pressed.connect(open_records)
	menu_row.add_child(records_btn)

	var settings_btn := Button.new()
	settings_btn.text = "◆ 音量与画面设置"
	settings_btn.custom_minimum_size = Vector2(180, 40)
	settings_btn.add_theme_font_size_override("font_size", 16)
	settings_btn.pressed.connect(open_settings)
	menu_row.add_child(settings_btn)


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

	_levelup_header = Label.new()
	_levelup_header.text = "★ 升级！选择一项正义强化 ★"
	_levelup_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_levelup_header.add_theme_font_size_override("font_size", 28)
	_levelup_header.add_theme_color_override("font_color", Color(1.0, 0.90, 0.35))
	_levelup_header.add_theme_color_override("font_outline_color", Color.BLACK)
	_levelup_header.add_theme_constant_override("outline_size", 6)
	vbox.add_child(_levelup_header)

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

	var settings_btn := Button.new()
	settings_btn.text = "◆ 音量与画面设置"
	settings_btn.custom_minimum_size = Vector2(200, 44)
	settings_btn.pressed.connect(open_settings)
	vbox.add_child(settings_btn)

	var restart_btn := Button.new()
	restart_btn.text = "重新训练"
	restart_btn.custom_minimum_size = Vector2(200, 44)
	restart_btn.pressed.connect(func() -> void:
		restart_requested.emit()
	)
	vbox.add_child(restart_btn)

	var base_btn := Button.new()
	base_btn.text = "回到正义V基地"
	base_btn.custom_minimum_size = Vector2(200, 44)
	base_btn.pressed.connect(func() -> void:
		return_to_base_requested.emit()
	)
	vbox.add_child(base_btn)


func _build_settings_overlay() -> void:
	_settings_overlay = ColorRect.new()
	_settings_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.color = Color(0.04, 0.04, 0.10, 0.78)
	_settings_overlay.visible = false
	_root.add_child(_settings_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.12, 0.22, 0.98), Color(0.35, 0.78, 1.0), 6, 3))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(380, 0)
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var header := Label.new()
	header.text = "◆ 设置"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 24)
	header.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
	vbox.add_child(header)

	# 音乐音量
	var bgm_row := HBoxContainer.new()
	bgm_row.add_theme_constant_override("separation", 10)
	vbox.add_child(bgm_row)
	var bgm_lbl := Label.new()
	bgm_lbl.text = "背景音乐"
	bgm_lbl.custom_minimum_size = Vector2(84, 0)
	bgm_row.add_child(bgm_lbl)
	_bgm_slider = HSlider.new()
	_bgm_slider.min_value = 0.0
	_bgm_slider.max_value = 100.0
	_bgm_slider.step = 1.0
	_bgm_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bgm_row.add_child(_bgm_slider)
	_bgm_val_label = Label.new()
	_bgm_val_label.custom_minimum_size = Vector2(48, 0)
	_bgm_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bgm_row.add_child(_bgm_val_label)

	_bgm_slider.value_changed.connect(func(v: float) -> void:
		_bgm_val_label.text = "%d%%" % int(v)
		AudioManager.set_bgm_volume(v / 100.0)
	)

	# 音效音量
	var sfx_row := HBoxContainer.new()
	sfx_row.add_theme_constant_override("separation", 10)
	vbox.add_child(sfx_row)
	var sfx_lbl := Label.new()
	sfx_lbl.text = "游戏音效"
	sfx_lbl.custom_minimum_size = Vector2(84, 0)
	sfx_row.add_child(sfx_lbl)
	_sfx_slider = HSlider.new()
	_sfx_slider.min_value = 0.0
	_sfx_slider.max_value = 100.0
	_sfx_slider.step = 1.0
	_sfx_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_row.add_child(_sfx_slider)
	_sfx_val_label = Label.new()
	_sfx_val_label.custom_minimum_size = Vector2(48, 0)
	_sfx_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sfx_row.add_child(_sfx_val_label)

	_sfx_slider.value_changed.connect(func(v: float) -> void:
		_sfx_val_label.text = "%d%%" % int(v)
		AudioManager.set_sfx_volume(v / 100.0)
	)
	_sfx_slider.drag_ended.connect(func(_changed: bool) -> void:
		AudioManager.play_sfx("exp", -6.0, 1.0)
	)

	# 全局静音 & 复古扫描线开关
	_mute_check = CheckButton.new()
	_mute_check.text = "全局静音 (M)"
	_mute_check.toggled.connect(func(pressed: bool) -> void:
		if AudioManager.is_muted() != pressed:
			AudioManager.set_muted(pressed)
	)
	vbox.add_child(_mute_check)

	_crt_check = CheckButton.new()
	_crt_check.text = "复古扫描线滤镜 (F2)"
	_crt_check.toggled.connect(func(pressed: bool) -> void:
		if _crt_enabled != pressed:
			toggle_crt()
	)
	vbox.add_child(_crt_check)

	var close_btn := Button.new()
	close_btn.text = "返回"
	close_btn.custom_minimum_size = Vector2(180, 42)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.92, 0.24, 0.30), Color(1.0, 0.88, 0.35), 6, 2))
	close_btn.pressed.connect(func() -> void:
		_settings_overlay.visible = false
	)
	vbox.add_child(close_btn)


func open_settings() -> void:
	_bgm_slider.set_value_no_signal(roundf(AudioManager.bgm_volume * 100.0))
	_bgm_val_label.text = "%d%%" % int(roundf(AudioManager.bgm_volume * 100.0))
	_sfx_slider.set_value_no_signal(roundf(AudioManager.sfx_volume * 100.0))
	_sfx_val_label.text = "%d%%" % int(roundf(AudioManager.sfx_volume * 100.0))
	_mute_check.set_pressed_no_signal(AudioManager.is_muted())
	_crt_check.set_pressed_no_signal(_crt_enabled)
	_settings_overlay.visible = true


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

	_endless_btn = Button.new()
	_endless_btn.text = "★ 继续维护正义！（无限模式） ★"
	_endless_btn.custom_minimum_size = Vector2(310, 48)
	_endless_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_endless_btn.add_theme_font_size_override("font_size", 18)
	_endless_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.42, 0.85), Color(1.0, 0.88, 0.35), 6, 3))
	_endless_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.26, 0.54, 0.96), Color.WHITE, 6, 3))
	_endless_btn.pressed.connect(func() -> void:
		_end_overlay.visible = false
		continue_endless_requested.emit()
	)
	vbox.add_child(_endless_btn)

	var btn := Button.new()
	btn.text = "再次训练 (R)"
	btn.custom_minimum_size = Vector2(240, 46)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 19)
	btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.92, 0.24, 0.30), Color(1.0, 0.88, 0.35), 6, 3))
	btn.pressed.connect(func() -> void:
		restart_requested.emit()
	)
	vbox.add_child(btn)

	var sub_row := HBoxContainer.new()
	sub_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sub_row.add_theme_constant_override("separation", 12)
	vbox.add_child(sub_row)

	var base_btn := Button.new()
	base_btn.text = "回到正义V基地"
	base_btn.custom_minimum_size = Vector2(170, 40)
	base_btn.add_theme_font_size_override("font_size", 15)
	base_btn.pressed.connect(func() -> void:
		return_to_base_requested.emit()
	)
	sub_row.add_child(base_btn)

	var rec_btn := Button.new()
	rec_btn.text = "★ 查看战绩榜"
	rec_btn.custom_minimum_size = Vector2(150, 40)
	rec_btn.add_theme_font_size_override("font_size", 15)
	rec_btn.pressed.connect(open_records)
	sub_row.add_child(rec_btn)


func _build_records_overlay() -> void:
	_records_overlay = ColorRect.new()
	_records_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_records_overlay.color = Color(0.04, 0.04, 0.10, 0.82)
	_records_overlay.visible = false
	_root.add_child(_records_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_records_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.13, 0.12, 0.22, 0.98), Color(1.0, 0.84, 0.28), 6, 3))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(620, 420)
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var header := Label.new()
	header.text = "★ 正义V基地 · 英雄战绩榜 ★"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 24)
	header.add_theme_color_override("font_color", Color(1.0, 0.88, 0.32))
	vbox.add_child(header)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_records_list = VBoxContainer.new()
	_records_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_records_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_records_list)

	var close_btn := Button.new()
	close_btn.text = "返回"
	close_btn.custom_minimum_size = Vector2(180, 40)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.92, 0.24, 0.30), Color(1.0, 0.88, 0.35), 6, 2))
	close_btn.pressed.connect(func() -> void:
		_records_overlay.visible = false
	)
	vbox.add_child(close_btn)


func open_records() -> void:
	for child in _records_list.get_children():
		child.queue_free()
	var records: Array = GameData.load_run_records()
	if records.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "暂无训练战绩，快去出击创下第一条记录吧！"
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", 16)
		empty_lbl.add_theme_color_override("font_color", Color(0.80, 0.84, 0.92))
		_records_list.add_child(empty_lbl)
	else:
		for i in range(records.size()):
			var rec: Dictionary = records[i]
			var secs_total: int = int(float(rec.get("elapsed", 0.0)))
			var time_str: String = "%02d:%02d" % [secs_total / 60, secs_total % 60]
			var diff_str: String = "困难" if bool(rec.get("hard", false)) else "普通"
			var row_lbl := Label.new()
			row_lbl.text = "#%02d  [%s | %s]  击倒 %d  ·  LV.%d  ·  时长 %s  (%s)" % [
				i + 1,
				rec.get("tag", "训练结束"),
				diff_str,
				int(rec.get("kills", 0)),
				int(rec.get("level", 1)),
				time_str,
				rec.get("date", ""),
			]
			row_lbl.add_theme_font_size_override("font_size", 15)
			row_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42) if i == 0 else Color(0.92, 0.94, 0.98))
			_records_list.add_child(row_lbl)
	_records_overlay.visible = true


func hide_title_overlay() -> void:
	_title_overlay.visible = false


func set_difficulty_ui(is_hard: bool) -> void:
	_hard_mode = is_hard
	if _hard_mode:
		_diff_btn.text = "当前难度：★ 困难特训 ★（怪更强更密）"
		_diff_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.38, 0.14, 0.18), Color(1.0, 0.42, 0.32), 4, 2))
	else:
		_diff_btn.text = "当前难度：普通模式（点击切换困难）"
		_diff_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.24, 0.34), Color(0.45, 0.82, 1.0), 4, 2))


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


func update_dash(cd_left: float, max_cd: float) -> void:
	if cd_left <= 0.01:
		_dash_bar.value = 100.0
		_dash_label.text = "[Shift/右键] 闪避冲刺 · 就绪"
	else:
		_dash_bar.value = (1.0 - cd_left / maxf(max_cd, 0.01)) * 100.0
		_dash_label.text = "[Shift/右键] 冲刺冷却 %.1fs" % cd_left


func update_ult(charge: float, max_charge: float, awaken_left: float) -> void:
	if awaken_left > 0.0:
		_ult_bar.value = (awaken_left / 5.0) * 100.0
		_ult_label.text = "★ 英雄觉醒中！%.1fs ★" % awaken_left
		_ult_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.28, 0.14, 0.10, 0.92), Color(1.0, 0.45, 0.22), 10, 3))
	elif charge >= max_charge:
		_ult_bar.value = 100.0
		_ult_label.text = "[Space/E] ★ 絶対正義大招 就绪！ ★"
		_ult_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.24, 0.18, 0.08, 0.92), Color(1.0, 0.90, 0.25), 10, 3))
	else:
		_ult_bar.value = (charge / maxf(max_charge, 1.0)) * 100.0
		_ult_label.text = "[Space/E] 絶対正義大招 %d%%" % int(charge)
		_ult_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.11, 0.20, 0.88), Color(0.85, 0.62, 0.22), 10, 2))


func show_ult_banner(text: String) -> void:
	_ult_banner.text = text
	_ult_banner_timer = 1.45


func trigger_lights_out(duration: float) -> void:
	_darkness_timer = maxf(_darkness_timer, duration)


func update_spotlight_uv(uv: Vector2, aspect: float) -> void:
	if _darkness_mat != null:
		_darkness_mat.set_shader_parameter("spotlight_uv", uv)
		_darkness_mat.set_shader_parameter("aspect_ratio", aspect)


func update_loadout(weapons: Dictionary, evolved: Dictionary, passives: Dictionary, supports: Dictionary = {}) -> void:
	for child in _weapon_bar.get_children():
		child.queue_free()
	for wid in weapons.keys():
		var data: Dictionary = GameData.WEAPONS[wid]
		var is_evo: bool = bool(evolved.get(wid, false))
		_weapon_bar.add_child(_make_icon_badge(
			data["icon"],
			"★" if is_evo else ("Lv%d" % int(weapons[wid])),
			Color(1.0, 0.85, 0.22) if is_evo else data["hero_color"]
		))

	for child in _passive_bar.get_children():
		child.queue_free()
	for pid in passives.keys():
		var pdata: Dictionary = GameData.PASSIVES[pid]
		_passive_bar.add_child(_make_icon_badge(
			pdata["icon"],
			"Lv%d" % int(passives[pid]),
			pdata.get("color", Color(0.95, 0.65, 0.25))
		))

	for child in _support_bar.get_children():
		child.queue_free()
	_support_cd_bars.clear()
	for sid in supports.keys():
		var sdata: Dictionary = GameData.SUPPORTS[sid]
		_support_bar.add_child(_make_support_badge(
			sid,
			sdata["icon"],
			"援%d" % int(supports[sid]),
			sdata.get("short_tag", ""),
			sdata["color"]
		))


func _make_support_badge(sid: String, icon_path: String, text_val: String, short_tag: String, border_col: Color) -> PanelContainer:
	var slot := PanelContainer.new()
	slot.add_theme_stylebox_override("panel", _make_panel_style(Color(0.16, 0.14, 0.24, 0.88), border_col, 4, 2))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	slot.add_child(vb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	vb.add_child(hb)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(26, 26)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path)
	hb.add_child(icon)

	var info_vb := VBoxContainer.new()
	info_vb.add_theme_constant_override("separation", 0)
	hb.add_child(info_vb)

	var lbl := Label.new()
	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", 11)
	info_vb.add_child(lbl)

	var tag_lbl := Label.new()
	tag_lbl.text = short_tag
	tag_lbl.add_theme_font_size_override("font_size", 10)
	tag_lbl.add_theme_color_override("font_color", border_col)
	info_vb.add_child(tag_lbl)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(72, 6)
	bar.show_percentage = false
	bar.max_value = 100.0
	bar.value = 100.0
	bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.12, 0.10, 0.18), 2))
	bar.add_theme_stylebox_override("fill", _make_bar_style(border_col, 2))
	vb.add_child(bar)
	_support_cd_bars[sid] = bar
	return slot


func update_support_cooldowns(ratios: Dictionary) -> void:
	for sid in ratios.keys():
		if _support_cd_bars.has(sid):
			var bar: ProgressBar = _support_cd_bars[sid] as ProgressBar
			if is_instance_valid(bar):
				bar.value = clampf(float(ratios[sid]), 0.0, 1.0) * 100.0


func _make_icon_badge(icon_path: String, text_val: String, border_col: Color) -> PanelContainer:
	var slot := PanelContainer.new()
	slot.add_theme_stylebox_override("panel", _make_panel_style(Color(0.16, 0.14, 0.24, 0.88), border_col, 8, 2))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	slot.add_child(hb)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(26, 26)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path)
	hb.add_child(icon)

	var lbl := Label.new()
	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", 12)
	hb.add_child(lbl)
	return slot


func show_boss_bar(boss_name: String, max_hp: float, warn_text: String = "") -> void:
	_boss_name_label.text = boss_name
	_boss_hp_bar.max_value = max_hp
	_boss_hp_bar.value = max_hp
	_boss_box.visible = true
	if warn_text != "":
		_warning_label.text = warn_text
	_warning_timer = 2.6


func update_boss_hp(cur: float, max_hp: float) -> void:
	_boss_hp_bar.max_value = max_hp
	_boss_hp_bar.value = cur
	if cur <= 0.0:
		_boss_box.visible = false


func show_upgrade_choices(choices: Array[Dictionary], header_text: String = "★ 升级！选择一项正义强化 ★") -> void:
	_levelup_header.text = header_text
	for child in _cards_box.get_children():
		child.queue_free()

	for choice in choices:
		var is_evo: bool = bool(choice.get("is_evolve", false))
		var border_col: Color = Color(1.0, 0.85, 0.22) if is_evo else choice.get("color", Color.WHITE)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(276, 300)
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
	if not vis:
		_settings_overlay.visible = false


func show_end_screen(victory: bool, elapsed: float, kills: int, level: int, endless_wave: int = 0) -> void:
	var mins: int = int(elapsed) / 60
	var secs: int = int(elapsed) % 60
	_endless_btn.visible = victory
	if victory:
		_end_title.text = "★ 绝对正义 · 胜利通关！ ★"
		_end_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28))
	elif endless_wave > 0:
		_end_title.text = "★ 无限正义 · 荣光落幕 ★"
		_end_title.add_theme_color_override("font_color", Color(1.0, 0.72, 0.32))
	else:
		_end_title.text = "特训失败… 下次一定赢！"
		_end_title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.45))

	var extra: String = ("\n无限模式击破 Boss 波次：%d" % endless_wave) if endless_wave > 0 else ""
	_end_stats.text = "战斗时长：%02d:%02d\n击倒敌人：%d\n最终等级：LV.%d%s" % [mins, secs, kills, level, extra]
	_end_overlay.visible = true
