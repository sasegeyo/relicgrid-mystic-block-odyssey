extends Node
## Birleşik Ses ve Haptic Titreşim Yöneticisi (AudioManager).
## 8 kanallı AudioStreamPlayer havuzu, user://settings.cfg kalıcı tercihleri,
## opsiyonel Inspector AudioStream yuvaları, prosedürel 16-bit mono PCM sentezleyici
## ve mobil Input.vibrate_handheld desteği sağlar.

const SavePaths := preload("res://scripts/SavePaths.gd")
var SETTINGS_PATH: String = SavePaths.p("user://settings.cfg")
const POOL_CHANNELS: int = 8
const SFX_BUS_NAME: String = "SFX"
const MUSIC_BUS_NAME: String = "Music"
const SFX_COOLDOWN_MS: int = 90
const MAX_PITCH_SCALE: float = 1.25

## Çakışmayı önleyen ses grupları: aynı grupta yeni/yüksek öncelikli ses eskisini temizler.
const VOICE_GROUPS: Array[String] = ["ui", "drag", "board", "fanfare", "accent"]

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
var block_sfx_muted: bool = false
var music_muted: bool = false
var haptics_muted: bool = false

var _players: Array[AudioStreamPlayer] = []
var _group_players: Dictionary = {}
var _group_priority: Dictionary = {}
var _group_last_ms: Dictionary = {}
var _drag_suppress_until_ms: int = 0
var _music_player: AudioStreamPlayer = null
var _next_channel: int = 0
var _last_play_msec: Dictionary = {}
var _fever_stream: AudioStream = null
var _record_zone_stream: AudioStream = null
var _gem_stream: AudioStream = null
var _star_stream: AudioStream = null
var _snap_tick_stream: AudioStream = null
var _snap_clear_stream: AudioStream = null
var _multi_clear_stream: AudioStream = null
var _combo_chime_stream: AudioStream = null
var _tray_deal_stream: AudioStream = null


func _ready() -> void:
	_load_settings()
	_setup_audio_buses()
	for g in VOICE_GROUPS:
		var gp := AudioStreamPlayer.new()
		gp.name = "Voice_" + g
		gp.bus = SFX_BUS_NAME
		gp.volume_db = -3.0
		add_child(gp)
		_group_players[g] = gp
		_group_priority[g] = 0
		_group_last_ms[g] = -9999
		_players.append(gp)
	_load_sfx_assets()
	_build_micro_sfx()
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
		# 1) Tiz keskinliği yumuşatırken dokunsal netliği (tık/kristal parıltısı) koruyan 7800 Hz LPF
		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 7800.0
		lpf.resonance = 0.45
		AudioServer.add_bus_effect(sfx_idx, lpf)
		# 2) 2500-2800 Hz sertliğini sadece hafifçe (-1.5 dB) törpüleyen EQ (boğuklaştırmaz)
		var eq := AudioEffectEQ21.new()
		eq.set_band_gain_db(13, -1.0) # 2000 Hz
		eq.set_band_gain_db(14, -1.5) # 2800 Hz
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
		block_sfx_muted = bool(cfg.get_value("audio", "block_sfx_muted", false))
		music_muted = bool(cfg.get_value("audio", "music_muted", false))
		haptics_muted = bool(cfg.get_value("audio", "haptics_muted", false))
	else:
		sound_muted = not GameState.sound_enabled
		block_sfx_muted = false
		music_muted = false
		haptics_muted = false
	GameState.sound_enabled = not sound_muted


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("audio", "sound_muted", sound_muted)
	cfg.set_value("audio", "block_sfx_muted", block_sfx_muted)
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


func toggle_block_sfx() -> bool:
	block_sfx_muted = not block_sfx_muted
	_save_settings()
	if not block_sfx_muted:
		play_place()
	else:
		play_ui_click()
	return not block_sfx_muted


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
	_play_stream(ui_click, randf_range(0.96, 1.04), -1.0, "ui_click", 95, "ui", 1)
	trigger_haptic(HapticStrength.LIGHT)


func play_purchase() -> void:
	_play_stream(purchase, 1.0, -2.0, "purchase", 130, "ui", 3)
	trigger_haptic(HapticStrength.MEDIUM)


func play_pickup() -> void:
	if not block_sfx_muted:
		_play_stream(pickup, randf_range(0.97, 1.03), -2.0, "pickup", 80, "drag", 2)
	trigger_haptic(HapticStrength.LIGHT)


func play_place() -> void:
	if not block_sfx_muted:
		_play_stream(place, randf_range(0.96, 1.04), -1.5, "place", 75, "board", 1)
	trigger_haptic(HapticStrength.LIGHT)


func play_invalid() -> void:
	if not block_sfx_muted:
		_play_stream(invalid, 1.0, -2.0, "invalid", 140, "ui", 2)
	trigger_haptic(HapticStrength.LIGHT)


const COMBO_SCALE_PITCHES: Array[float] = [
	0.891, # x1 (sıcak kök altı)
	0.944, # x2 (majör 2'li)
	1.000, # x3 (kök)
	1.059, # x4 (parlak basamak)
	1.122, # x5 (majör 2'li yukarı)
	1.189, # x6 (minör 3'lü)
	1.250  # x7+ (majör 3'lü çözünüm, maks 1.25 tavanı)
]


func play_fever_activate() -> void:
	_play_stream(_fever_stream if _fever_stream != null else combo_clear, 1.0, -1.5, "fever_activate", 240, "fanfare", 4)
	_trigger_combo_haptic(3)


func play_record_zone() -> void:
	_play_stream(_record_zone_stream if _record_zone_stream != null else rescue, 1.0, -2.5, "record_zone", 260, "fanfare", 2)
	trigger_haptic(HapticStrength.MEDIUM)


func play_gem_collect() -> void:
	_play_stream(_gem_stream if _gem_stream != null else purchase, randf_range(0.98, 1.04), -2.5, "gem_collect", 140, "accent", 2)
	trigger_haptic(HapticStrength.LIGHT)


func play_star_earn(star_idx: int = 0) -> void:
	var pitches: Array[float] = [1.000, 1.122, 1.250]
	var p: float = pitches[clampi(star_idx, 0, pitches.size() - 1)]
	_play_stream(_star_stream if _star_stream != null else combo_clear, p, -1.5, "star_earn_%d" % star_idx, 110, "fanfare", 1)
	trigger_haptic(HapticStrength.MEDIUM)


func play_snap_tick(will_clear: bool = false) -> void:
	if will_clear:
		if not block_sfx_muted:
			_play_stream(_snap_clear_stream, randf_range(0.98, 1.04), -6.5, "snap_clear", 75, "drag", 2)
		if not haptics_muted and OS.has_feature("mobile"):
			Input.vibrate_handheld(10, 0.38)
	else:
		if not block_sfx_muted:
			_play_stream(_snap_tick_stream, randf_range(0.95, 1.05), -9.0, "snap_tick", 65, "drag", 1)
		if not haptics_muted and OS.has_feature("mobile"):
			Input.vibrate_handheld(7, 0.22)


func play_tray_deal() -> void:
	if not block_sfx_muted:
		_play_stream(_tray_deal_stream, randf_range(0.97, 1.03), -6.5, "tray_deal", 160, "drag", 1)


func play_line_clear(combo: int = 1, lines_count: int = 1) -> void:
	var c: int = maxi(1, combo)
	var lc: int = maxi(1, lines_count)
	if not block_sfx_muted:
		var scale_idx: int = mini(c - 1, COMBO_SCALE_PITCHES.size() - 1)
		var note_pitch: float = COMBO_SCALE_PITCHES[scale_idx]
		if c >= 2 and combo_clear != null:
			_play_stream(combo_clear, note_pitch, -1.5, "line_clear", 100, "board", 4)
		else:
			_play_stream(clear, note_pitch, -1.5, "line_clear", 100, "board", 4)
	_trigger_combo_haptic(maxi(c, lc))


func _trigger_combo_haptic(combo: int) -> void:
	trigger_haptic(HapticStrength.HEAVY if combo >= 4 else (HapticStrength.MEDIUM if combo >= 2 else HapticStrength.LIGHT))


func play_all_clear() -> void:
	_play_stream(all_clear, 1.0, -2.0, "all_clear", 220, "board", 6)
	trigger_haptic(HapticStrength.HEAVY)


func play_ice_crack() -> void:
	_play_stream(ice_crack, 1.0, -3.0, "ice_crack", 110, "board", 2)
	trigger_haptic(HapticStrength.MEDIUM)


func play_bomb_tick(remaining: int = 3) -> void:
	var pitch: float = 1.0 + float(clampi(3 - remaining, 0, 2)) * 0.10
	_play_stream(bomb_tick, pitch, -3.0, "bomb_tick", 140, "accent", 1)
	trigger_haptic(HapticStrength.LIGHT)


func play_bomb_explode() -> void:
	_play_stream(bomb_explode, 1.0, -2.0, "bomb_explode", 180, "board", 5)
	trigger_haptic(HapticStrength.HEAVY)


func play_booster() -> void:
	_play_stream(booster, 1.0, -3.0, "booster", 140, "board", 3)
	trigger_haptic(HapticStrength.MEDIUM)


func play_rescue() -> void:
	_play_stream(rescue, 1.0, -2.5, "rescue", 220, "fanfare", 3)
	trigger_haptic(HapticStrength.MEDIUM)


func play_new_best() -> void:
	_play_stream(new_best, 1.0, -2.0, "new_best", 300, "fanfare", 5)
	trigger_haptic(HapticStrength.HEAVY)


func play_game_over() -> void:
	_play_stream(game_over, 1.0, -2.0, "game_over", 300, "fanfare", 6)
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


func _play_stream(
	stream: AudioStream,
	pitch_scale: float,
	vol_offset_db: float,
	cooldown_key: String = "",
	cooldown_ms: int = SFX_COOLDOWN_MS,
	group: String = "ui",
	priority: int = 1
) -> void:
	if sound_muted or stream == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	var p: AudioStreamPlayer = _group_players.get(group, null)
	if p == null:
		return
	var now_ms: int = Time.get_ticks_msec()
	# Tahta patlaması / kutlama sırasında sürükleme veya tepsi tıkırtısı üstüne binmesin
	if group == "drag" and now_ms < _drag_suppress_until_ms:
		return
	# Aynı ses anahtarı için bekleme süresi
	var sid: Variant = cooldown_key if cooldown_key != "" else stream.get_instance_id()
	if now_ms - int(_last_play_msec.get(sid, -9999)) < cooldown_ms:
		return
	# Aynı grupta daha yüksek öncelikli ses çalıyorsa düşük öncelikli ses onu kesmesin
	var prev_prio: int = int(_group_priority.get(group, 0))
	var prev_ms: int = int(_group_last_ms.get(group, -9999))
	if p.playing and priority < prev_prio and (now_ms - prev_ms) < 420:
		return
	# Büyük olaylarda sürükleme kanalını sustur ki iki ses üst üste binmesin
	if group == "board" and priority >= 3:
		_drag_suppress_until_ms = now_ms + 180
		var drag_p: AudioStreamPlayer = _group_players.get("drag", null)
		if drag_p != null and drag_p.playing:
			drag_p.stop()
	elif group == "fanfare" and priority >= 3:
		_drag_suppress_until_ms = now_ms + 220
		var drag_p2: AudioStreamPlayer = _group_players.get("drag", null)
		if drag_p2 != null and drag_p2.playing:
			drag_p2.stop()

	_last_play_msec[sid] = now_ms
	_group_priority[group] = priority
	_group_last_ms[group] = now_ms
	if p.playing:
		p.stop()
	p.stream = stream
	p.pitch_scale = clampf(pitch_scale, 0.5, MAX_PITCH_SCALE)
	p.volume_db = -8.5 + vol_offset_db
	p.play()


## Özgün Fever ve Rekor Bölgesi sesleri (bellekte tek sefer üretilir).
func _build_micro_sfx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# 1) Ateş Modu (Fever): yükselen sıcak C5-E5-G5-C6 harp arpeji (~480 ms)
	_fever_stream = _synth_tone_seq([
		[523.25, 0.00, 0.22, 0.26, 523.25],
		[659.25, 0.06, 0.24, 0.28, 659.25],
		[783.99, 0.12, 0.28, 0.30, 783.99],
		[1046.50, 0.19, 0.30, 0.24, 1046.50]
	])
	# 2) Rekor Bölgesi: sıcak çift çan uyarısı (G4 -> D5, ~360 ms)
	_record_zone_stream = _synth_tone_seq([
		[392.00, 0.00, 0.22, 0.25, 392.00],
		[587.33, 0.11, 0.26, 0.28, 587.33]
	])
	# 3) Mücevher Toplama: parlak yumuşak kristal çift nota (E5 -> B5, ~240 ms)
	_gem_stream = _synth_tone_seq([
		[659.25, 0.00, 0.14, 0.24, 659.25],
		[987.77, 0.055, 0.19, 0.26, 987.77]
	])
	# 4) Zafer Yıldızı: sıcak harplı çan (C5 + G5 armonik, ~280 ms)
	_star_stream = _synth_tone_seq([
		[523.25, 0.00, 0.26, 0.28, 523.25],
		[783.99, 0.02, 0.22, 0.18, 783.99]
	])
	# 5) Sürükleme hücre kilidi (Snap): çok kısa ahşap/taş dokunuşu (~28 ms)
	_snap_tick_stream = _synth_tone_seq([
		[460.0, 0.00, 0.028, 0.22, 340.0]
	])
	# 6) Satır temizleme önizleme kilidi: hafif parlak kristal tık (~45 ms)
	_snap_clear_stream = _synth_tone_seq([
		[660.0, 0.00, 0.036, 0.24, 784.0],
		[987.77, 0.012, 0.042, 0.16, 987.77]
	])
	# 7) Çoklu satır (2x/3x/4x) armonik akor katmanı (~240 ms)
	_multi_clear_stream = _synth_tone_seq([
		[523.25, 0.00, 0.18, 0.22, 523.25],
		[659.25, 0.025, 0.19, 0.24, 659.25],
		[783.99, 0.055, 0.21, 0.26, 783.99]
	])
	# 8) Yüksek kombo (x5+) parıltılı zil katmanı (~220 ms)
	_combo_chime_stream = _synth_tone_seq([
		[880.00, 0.00, 0.15, 0.20, 880.00],
		[1174.66, 0.045, 0.18, 0.22, 1174.66]
	])
	# 9) Yeni 3'lü tepsi gelişi: yumuşak kademeli tık-tık-tık (~130 ms)
	_tray_deal_stream = _synth_tone_seq([
		[330.0, 0.00, 0.032, 0.18, 392.0],
		[392.0, 0.05, 0.032, 0.18, 440.0],
		[493.88, 0.10, 0.038, 0.20, 523.25]
	])


func _synth_tone_seq(notes: Array) -> AudioStreamWAV:
	var rate: int = 22050
	var total_sec: float = 0.05
	for n in notes:
		total_sec = maxf(total_sec, float(n[1]) + float(n[2]) + 0.02)
	var sample_count: int = int(ceil(total_sec * float(rate)))
	var buf := PackedByteArray()
	buf.resize(sample_count * 2)
	for i in range(sample_count):
		var t: float = float(i) / float(rate)
		var acc: float = 0.0
		for n in notes:
			var f0: float = float(n[0])
			var t0: float = float(n[1])
			var dur: float = float(n[2])
			var amp: float = float(n[3])
			var f1: float = float(n[4])
			if t < t0 or t > t0 + dur:
				continue
			var u: float = (t - t0) / maxf(0.001, dur)
			var env: float = minf(1.0, u / 0.08) * pow(1.0 - u, 1.8)
			var freq: float = lerpf(f0, f1, u)
			var ph: float = TAU * freq * (t - t0)
			# Sıcak sinüs + yumuşak 2. harmonik (tiz keskinlik yok)
			acc += (sin(ph) * 0.82 + sin(ph * 2.0) * 0.18) * env * amp
		var s16: int = clampi(int(round(acc * 30000.0)), -32767, 32767)
		buf[i * 2] = s16 & 0xFF
		buf[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = buf
	return wav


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
