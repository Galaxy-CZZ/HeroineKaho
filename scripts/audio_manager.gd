extends Node

## 全局音频管理：SFX 播放器池 + 音高递增 + 前奏/正文零间隙无缝循环 BGM + 音乐/音效独立音量持久化

const SFX_PATHS: Dictionary = {
	"sword": "res://assets/audio/sfx_sword.wav",
	"blaster": "res://assets/audio/sfx_laser.wav",
	"dagger": "res://assets/audio/sfx_dagger.wav",
	"scythe": "res://assets/audio/sfx_scythe.wav",
	"rod": "res://assets/audio/sfx_rod.wav",
	"hit": "res://assets/audio/sfx_hit.wav",
	"exp": "res://assets/audio/sfx_exp.wav",
	"heal": "res://assets/audio/sfx_heal.wav",
	"levelup": "res://assets/audio/sfx_levelup.wav",
	"hurt": "res://assets/audio/sfx_hurt.wav",
	"boss_warn": "res://assets/audio/sfx_boss_warn.wav",
	"victory": "res://assets/audio/sfx_victory.wav",
}

const BGM_INTRO_PATH: String = "res://assets/audio/bgm_intro.wav"
const BGM_LOOP_PATH: String = "res://assets/audio/bgm_loop.wav"
const SETTINGS_PATH: String = "user://settings.cfg"
const POOL_SIZE: int = 16
const BASE_BGM_DB: float = -6.0

var bgm_volume: float = 0.80 # 0.0 .. 1.0
var sfx_volume: float = 0.85 # 0.0 .. 1.0

var _sfx_streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _bgm_player: AudioStreamPlayer
var _bgm_intro_stream: AudioStream = null
var _bgm_loop_stream: AudioStream = null
var _playing_loop: bool = false
var _exp_combo: int = 0
var _exp_combo_timer: float = 0.0
var _muted: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()

	for key in SFX_PATHS:
		var path: String = SFX_PATHS[key]
		if ResourceLoader.exists(path):
			_sfx_streams[key] = load(path)

	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool.append(p)

	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = "Master"
	_bgm_player.finished.connect(_on_bgm_finished)
	add_child(_bgm_player)
	_apply_bgm_volume()

	if ResourceLoader.exists(BGM_INTRO_PATH):
		_bgm_intro_stream = load(BGM_INTRO_PATH)
	if ResourceLoader.exists(BGM_LOOP_PATH):
		var raw_loop: AudioStream = load(BGM_LOOP_PATH)
		if raw_loop is AudioStreamWAV:
			var wav: AudioStreamWAV = raw_loop.duplicate() as AudioStreamWAV
			var bytes_per_sample: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var channels: int = 2 if wav.stereo else 1
			var total_frames: int = int(wav.data.size() / (bytes_per_sample * channels))
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = total_frames
			_bgm_loop_stream = wav
		else:
			_bgm_loop_stream = raw_loop

	_start_bgm()


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		bgm_volume = clampf(float(cfg.get_value("audio", "bgm_volume", 0.80)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.85)), 0.0, 1.0)
		_muted = bool(cfg.get_value("audio", "muted", false))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "bgm_volume", bgm_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "muted", _muted)
	cfg.save(SETTINGS_PATH)


func _apply_bgm_volume() -> void:
	if _bgm_player == null:
		return
	if _muted or bgm_volume <= 0.001:
		_bgm_player.volume_db = -80.0
	else:
		_bgm_player.volume_db = BASE_BGM_DB + linear_to_db(bgm_volume)


func set_bgm_volume(val: float) -> void:
	bgm_volume = clampf(val, 0.0, 1.0)
	_apply_bgm_volume()
	save_settings()


func set_sfx_volume(val: float) -> void:
	sfx_volume = clampf(val, 0.0, 1.0)
	save_settings()


func _start_bgm() -> void:
	if _muted:
		return
	if _bgm_intro_stream != null:
		_playing_loop = false
		_bgm_player.stream = _bgm_intro_stream
		_bgm_player.play()
	elif _bgm_loop_stream != null:
		_playing_loop = true
		_bgm_player.stream = _bgm_loop_stream
		_bgm_player.play()


func _process(delta: float) -> void:
	if _exp_combo_timer > 0.0:
		_exp_combo_timer -= delta
		if _exp_combo_timer <= 0.0:
			_exp_combo = 0


func _on_bgm_finished() -> void:
	if _muted:
		return
	if not _playing_loop and _bgm_loop_stream != null:
		_playing_loop = true
		_bgm_player.stream = _bgm_loop_stream
		_bgm_player.play()
	elif _bgm_loop_stream != null:
		_bgm_player.play()


func set_muted(muted: bool) -> void:
	_muted = muted
	_apply_bgm_volume()
	if _muted:
		_bgm_player.stop()
		for p in _pool:
			p.stop()
	elif not _bgm_player.playing:
		if _playing_loop and _bgm_loop_stream != null:
			_bgm_player.stream = _bgm_loop_stream
			_bgm_player.play()
		else:
			_start_bgm()
	save_settings()


func toggle_muted() -> bool:
	set_muted(not _muted)
	return _muted


func is_muted() -> bool:
	return _muted


func play_sfx(key: String, volume_db: float = -6.0, pitch_scale: float = 1.0) -> void:
	if _muted or sfx_volume <= 0.001 or not _sfx_streams.has(key):
		return
	var p: AudioStreamPlayer = _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % POOL_SIZE
	p.stream = _sfx_streams[key]
	p.volume_db = volume_db + linear_to_db(sfx_volume)
	p.pitch_scale = pitch_scale
	p.play()


func play_exp_pickup() -> void:
	var pitch: float = minf(1.0 + _exp_combo * 0.045, 1.85)
	_exp_combo += 1
	_exp_combo_timer = 0.55
	play_sfx("exp", -8.0, pitch)
