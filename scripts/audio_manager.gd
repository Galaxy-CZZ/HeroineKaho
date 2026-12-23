extends Node

## 全局音频管理：SFX 播放器池 + 连续拾取音高递增 + BGM 循环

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

const BGM_PATH: String = "res://assets/audio/bgm_hero_kaho.wav"
const POOL_SIZE: int = 16

var _sfx_streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _bgm_player: AudioStreamPlayer
var _exp_combo: int = 0
var _exp_combo_timer: float = 0.0
var _muted: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	_bgm_player.volume_db = -10.0
	_bgm_player.finished.connect(_on_bgm_finished)
	add_child(_bgm_player)

	if ResourceLoader.exists(BGM_PATH):
		_bgm_player.stream = load(BGM_PATH)
		_bgm_player.play()


func _process(delta: float) -> void:
	if _exp_combo_timer > 0.0:
		_exp_combo_timer -= delta
		if _exp_combo_timer <= 0.0:
			_exp_combo = 0


func _on_bgm_finished() -> void:
	if not _muted and _bgm_player.stream != null:
		_bgm_player.play()


func set_muted(muted: bool) -> void:
	_muted = muted
	if _muted:
		_bgm_player.stop()
		for p in _pool:
			p.stop()
	elif _bgm_player.stream != null and not _bgm_player.playing:
		_bgm_player.play()


func toggle_muted() -> bool:
	set_muted(not _muted)
	return _muted


func is_muted() -> bool:
	return _muted


func play_sfx(key: String, volume_db: float = -6.0, pitch_scale: float = 1.0) -> void:
	if _muted or not _sfx_streams.has(key):
		return
	var p: AudioStreamPlayer = _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % POOL_SIZE
	p.stream = _sfx_streams[key]
	p.volume_db = volume_db
	p.pitch_scale = pitch_scale
	p.play()


func play_exp_pickup() -> void:
	var pitch: float = minf(1.0 + _exp_combo * 0.045, 1.85)
	_exp_combo += 1
	_exp_combo_timer = 0.55
	play_sfx("exp", -8.0, pitch)
