extends Node
## Birleşik Ses ve Haptic Titreşim Yöneticisi (AudioManager).
## 8 kanallı AudioStreamPlayer havuzu, user://settings.cfg kalıcı tercihleri,
## opsiyonel Inspector AudioStream yuvaları, prosedürel 16-bit mono PCM sentezleyici
## ve mobil Input.vibrate_handheld desteği sağlar.

const TestMode := preload("res://scripts/TestMode.gd")
var SETTINGS_PATH: String = TestMode.p("user://settings.cfg")
const MIX_RATE: int = 22050
const POOL_CHANNELS: int = 8
const SFX_BUS_NAME: String = "SFX"
const MUSIC_BUS_NAME: String = "Music"
const SFX_COOLDOWN_MS: int = 70
const MAX_PITCH_SCALE: float = 1.25

enum HapticStrength {
	LIGHT = 0,
	MEDIUM = 1,
	HEAVY = 2
}

@export var ui_click: AudioStream
@export var purchase: AudioStream
@export var pickup: AudioStream
@export var place: AudioStream
@export var invalid: AudioStream
@export var clear: AudioStream
@export var combo_clear: AudioStream
@export var all_clear: AudioStream
@export var ice_crack: AudioStream
@export var bomb_tick: AudioStream
@export var bomb_explode: AudioStream
@export var booster: AudioStream
@export var rescue: AudioStream
@export var new_best: AudioStream
@export var game_over: AudioStream
@export var bgm_music: AudioStream

var sound_muted: bool = false
var music_muted: bool = false
var haptics_muted: bool = false

var _players: Array[AudioStreamPlayer] = []
var _music_player: AudioStreamPlayer = null
var _next_channel: int = 0
var _last_play_msec: Dictionary = {}


func _ready() -> void:
	_load_settings()
	_setup_audio_buses()
	for i in range(POOL_CHANNELS):
		var p := AudioStreamPlayer.new()
		p.bus = SFX_BUS_NAME
		p.volume_db = -3.0
		add_child(p)
		_players.append(p)
	_load_sfx_assets()
	_setup_music_player()


func _setup_audio_buses() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sfx_idx: int = AudioServer.get_bus_index(SFX_BUS_NAME)
	if sfx_idx < 0:
		AudioServer.add_bus()
		sfx_idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(sfx_idx, SFX_BUS_NAME)
		AudioServer.set_bus_send(sfx_idx, "Master")
	if AudioServer.get_bus_effect_count(sfx_idx) == 0:
		# 1) Tiz keskinliği yumuşatmak için 3500 Hz Low-Pass Filter
		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 3500.0
		lpf.resonance = 0.5
		AudioServer.add_bus_effect(sfx_idx, lpf)
		# 2) 2500 Hz bölgesini -5 dB kısan EQ
		var eq := AudioEffectEQ21.new()
		eq.set_band_gain_db(13, -3.5) # 2000 Hz
		eq.set_band_gain_db(14, -5.0) # 2800 Hz (2500 Hz bölgesi)
		AudioServer.add_bus_effect(sfx_idx, eq)
		# 3) Ani ses zirvelerini engelleyen -1.5 dB Limiter
		var lim: AudioEffect = _make_limiter(-1.5)
		if lim != null:
			AudioServer.add_bus_effect(sfx_idx, lim)
	# Yumuşak fon müziği için ayrı "Music" kanalı (3200 Hz Low-Pass ile sıcak tını)
	var mus_idx: int = AudioServer.get_bus_index(MUSIC_BUS_NAME)
	if mus_idx < 0:
		AudioServer.add_bus()
		mus_idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(mus_idx, MUSIC_BUS_NAME)
		AudioServer.set_bus_send(mus_idx, "Master")
	if AudioServer.get_bus_effect_count(mus_idx) == 0:
		var mlpf := AudioEffectLowPassFilter.new()
		mlpf.cutoff_hz = 3200.0
		mlpf.resonance = 0.35
		AudioServer.add_bus_effect(mus_idx, mlpf)
	# Master kanalının sonuna da -1.5 dB koruma Limiter'ı ekle
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0 and AudioServer.get_bus_effect_count(master_idx) == 0:
		var mlim: AudioEffect = _make_limiter(-1.5)
		if mlim != null:
			AudioServer.add_bus_effect(master_idx, mlim)


func _make_limiter(ceiling_db: float) -> AudioEffect:
	if ClassDB.class_exists("AudioEffectHardLimiter"):
		var hl: AudioEffect = ClassDB.instantiate("AudioEffectHardLimiter")
		hl.set("ceiling_db", ceiling_db)
		return hl
	if ClassDB.class_exists("AudioEffectLimiter"):
		var l: AudioEffect = ClassDB.instantiate("AudioEffectLimiter")
		l.set("ceiling_db", ceiling_db)
		return l
	return null


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		sound_muted = bool(cfg.get_value("audio", "sound_muted", false))
		music_muted = bool(cfg.get_value("audio", "music_muted", false))
		haptics_muted = bool(cfg.get_value("audio", "haptics_muted", false))
	else:
		sound_muted = not GameState.sound_enabled
		music_muted = false
		haptics_muted = false
	GameState.sound_enabled = not sound_muted


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("audio", "sound_muted", sound_muted)
	cfg.set_value("audio", "music_muted", music_muted)
	cfg.set_value("audio", "haptics_muted", haptics_muted)
	cfg.save(SETTINGS_PATH)
	GameState.sound_enabled = not sound_muted
	GameState.save_game()


func toggle_sound() -> bool:
	sound_muted = not sound_muted
	_save_settings()
	if not sound_muted:
		play_ui_click()
	return not sound_muted


func toggle_music() -> bool:
	music_muted = not music_muted
	_save_settings()
	_sync_music_playback()
	play_ui_click()
	return not music_muted


func _setup_music_player() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = MUSIC_BUS_NAME
	_music_player.volume_db = -22.0
	if bgm_music == null and ResourceLoader.exists("res://assets/audio/mystic_lullaby.wav"):
		bgm_music = load("res://assets/audio/mystic_lullaby.wav")
	if bgm_music is AudioStreamWAV:
		var wav := bgm_music as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
	_music_player.stream = bgm_music
	add_child(_music_player)
	_sync_music_playback()


func _sync_music_playback() -> void:
	if _music_player == null or not is_instance_valid(_music_player):
		return
	if music_muted:
		if _music_player.playing:
			_music_player.stop()
	else:
		if not _music_player.playing:
			_music_player.play()


func toggle_haptics() -> bool:
	haptics_muted = not haptics_muted
	_save_settings()
	if not haptics_muted:
		trigger_haptic(HapticStrength.LIGHT)
	return not haptics_muted


func trigger_haptic(strength: int) -> void:
	if haptics_muted:
		return
	if not OS.has_feature("mobile"):
		return
	match strength:
		HapticStrength.LIGHT:
			Input.vibrate_handheld(14, 0.40)
		HapticStrength.MEDIUM:
			Input.vibrate_handheld(28, 0.72)
		HapticStrength.HEAVY:
			Input.vibrate_handheld(55, 1.0)


func play_ui_click() -> void:
	_play_stream(ui_click, randf_range(0.96, 1.04), -1.0)
	trigger_haptic(HapticStrength.LIGHT)


func play_purchase() -> void:
	_play_stream(purchase, 1.0, -2.0)
	trigger_haptic(HapticStrength.MEDIUM)


func play_pickup() -> void:
	_play_stream(pickup, randf_range(0.97, 1.03), -2.0)
	trigger_haptic(HapticStrength.LIGHT)


func play_place() -> void:
	_play_stream(place, randf_range(0.96, 1.04), -1.5)
	trigger_haptic(HapticStrength.LIGHT)


func play_invalid() -> void:
	_play_stream(invalid, 1.0, -2.0)
	trigger_haptic(HapticStrength.LIGHT)


const COMBO_SCALE_PITCHES: Array[float] = [
	1.000, # x1
	1.036, # x2
	1.072, # x3
	1.108, # x4
	1.144, # x5
	1.180, # x6
	1.215, # x7
	1.250  # x8+ (tizleşmeyi önlemek için maks 1.25)
]


func play_line_clear(combo: int = 1) -> void:
	var c: int = maxi(1, combo)
	var scale_idx: int = mini(c - 1, COMBO_SCALE_PITCHES.size() - 1)
	var note_pitch: float = COMBO_SCALE_PITCHES[scale_idx]
	if c >= 2 and combo_clear != null:
		# 8 notalık yükselen pentatonik kombo merdiveni (Balatro / Peggle dopamin etkisi)
		_play_stream(combo_clear, note_pitch, -2.0)
	else:
		_play_stream(clear, note_pitch, -2.0)
	_trigger_combo_haptic(c)


func _trigger_combo_haptic(combo: int) -> void:
	if haptics_muted or not OS.has_feature("mobile"):
		return
	if combo <= 1:
		trigger_haptic(HapticStrength.LIGHT)
	elif combo == 2:
		# Çift ritmik nabız: tık-BUM
		Input.vibrate_handheld(16, 0.55)
		get_tree().create_timer(0.065).timeout.connect(func() -> void:
			Input.vibrate_handheld(28, 0.85)
		)
	else:
		# Üçlü ritmik nabız: tık-tık-BUM!
		Input.vibrate_handheld(14, 0.50)
		get_tree().create_timer(0.055).timeout.connect(func() -> void:
			Input.vibrate_handheld(18, 0.72)
		)
		get_tree().create_timer(0.115).timeout.connect(func() -> void:
			Input.vibrate_handheld(42, 1.0)
		)


func play_all_clear() -> void:
	_play_stream(all_clear, 1.0, -2.0)
	trigger_haptic(HapticStrength.HEAVY)


func play_ice_crack() -> void:
	_play_stream(ice_crack, 1.0, -3.0)
	trigger_haptic(HapticStrength.MEDIUM)


func play_bomb_tick(remaining: int = 3) -> void:
	var pitch: float = 1.0 + float(clampi(3 - remaining, 0, 2)) * 0.10
	_play_stream(bomb_tick, pitch, -3.0)
	trigger_haptic(HapticStrength.LIGHT)


func play_bomb_explode() -> void:
	_play_stream(bomb_explode, 1.0, -2.0)
	trigger_haptic(HapticStrength.HEAVY)


func play_booster() -> void:
	_play_stream(booster, 1.0, -3.0)
	trigger_haptic(HapticStrength.MEDIUM)


func play_rescue() -> void:
	_play_stream(rescue, 1.0, -2.5)
	trigger_haptic(HapticStrength.MEDIUM)


func play_new_best() -> void:
	_play_stream(new_best, 1.0, -2.0)
	trigger_haptic(HapticStrength.HEAVY)


func play_game_over() -> void:
	_play_stream(game_over, 1.0, -2.0)
	trigger_haptic(HapticStrength.HEAVY)


## İsimle ses çalma uyumluluk yardımcısı (eski play_sfx çağrıları için).
func play_sfx(sfx_name: String) -> void:
	match sfx_name:
		"ui_click": play_ui_click()
		"purchase", "coin_gain": play_purchase()
		"pickup": play_pickup()
		"place": play_place()
		"cancel", "invalid": play_invalid()
		"line_clear": play_line_clear(1)
		"victory", "all_clear": play_all_clear()
		"obstacle_hit", "ice_crack": play_ice_crack()
		"obstacle_break", "booster", "booster_hammer", "booster_refresh": play_booster()
		"booster_bomb", "curse_spread": play_bomb_explode()
		"game_over": play_game_over()
		_: play_ui_click()


func _play_stream(stream: AudioStream, pitch_scale: float, vol_offset_db: float) -> void:
	if sound_muted or stream == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	if _players.is_empty():
		return
	# Aynı ses için 70 ms bekleme süresi (cooldown): sert stop() tıkırtısı olmadan yığılmayı engeller
	var sid: int = stream.get_instance_id()
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - int(_last_play_msec.get(sid, -999)) < SFX_COOLDOWN_MS:
		return
	_last_play_msec[sid] = now_ms
	var p: AudioStreamPlayer = _players[_next_channel]
	_next_channel = (_next_channel + 1) % _players.size()
	p.stream = stream
	p.pitch_scale = clampf(pitch_scale, 0.5, MAX_PITCH_SCALE)
	p.volume_db = -8.5 + vol_offset_db
	p.play()


func _load_sfx_assets() -> void:
	if ui_click == null: ui_click = _load_wav("res://assets/audio/sfx/ui_click.wav")
	if purchase == null: purchase = _load_wav("res://assets/audio/sfx/purchase.wav")
	if pickup == null: pickup = _load_wav("res://assets/audio/sfx/pickup.wav")
	if place == null: place = _load_wav("res://assets/audio/sfx/place.wav")
	if invalid == null: invalid = _load_wav("res://assets/audio/sfx/invalid.wav")
	if clear == null: clear = _load_wav("res://assets/audio/sfx/clear.wav")
	if combo_clear == null: combo_clear = _load_wav("res://assets/audio/sfx/combo_clear.wav")
	if all_clear == null: all_clear = _load_wav("res://assets/audio/sfx/all_clear.wav")
	if ice_crack == null: ice_crack = _load_wav("res://assets/audio/sfx/ice_crack.wav")
	if bomb_tick == null: bomb_tick = _load_wav("res://assets/audio/sfx/bomb_tick.wav")
	if bomb_explode == null: bomb_explode = _load_wav("res://assets/audio/sfx/bomb_explode.wav")
	if booster == null: booster = _load_wav("res://assets/audio/sfx/booster.wav")
	if rescue == null: rescue = _load_wav("res://assets/audio/sfx/rescue.wav")
	if new_best == null: new_best = _load_wav("res://assets/audio/sfx/new_best.wav")
	if game_over == null: game_over = _load_wav("res://assets/audio/sfx/game_over.wav")


func _load_wav(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		return load(path) as AudioStream
	return null
