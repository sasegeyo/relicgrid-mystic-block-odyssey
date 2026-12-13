extends Control
## Hediye Çarkı: geçiş reklamından sonra çıkar. Oyuncu ÇEVİR'e basar, çark döner,
## okun gösterdiği ödül verilir. Sonuç dönmeden önce ağırlıklı rastgele seçilir ve
## çark tam o dilimde durur: ekranda görülen = verilen.

signal closed

## Reklam / Günlük çark. Güçlendirici payı %30 (Grup 15.2), altınlar VIP'den çok daha mütevazı.
const SEGMENTS: Array = [
	{"type": "coins", "amount": 5, "label": "5", "sub": "ALTIN", "weight": 30, "color": Color("#116B4C")},
	{"type": "booster", "id": "hammer", "amount": 1, "label": "ÇEKİÇ", "sub": "x1", "weight": 9, "color": Color("#B45309")},
	{"type": "coins", "amount": 10, "label": "10", "sub": "ALTIN", "weight": 24, "color": Color("#1D4ED8")},
	{"type": "booster", "id": "rotate", "amount": 1, "label": "DÖNDÜR", "sub": "x1", "weight": 8, "color": Color("#6326C9")},
	{"type": "coins", "amount": 15, "label": "15", "sub": "ALTIN", "weight": 12, "color": Color("#116B4C")},
	{"type": "booster", "id": "refresh", "amount": 1, "label": "YENİLE", "sub": "x1", "weight": 9, "color": Color("#B45309")},
	{"type": "booster", "id": "bomb", "amount": 1, "label": "BOMBA", "sub": "x1", "weight": 4, "color": Color("#B91C1C")},
	{"type": "coins", "amount": 35, "label": "35", "sub": "BÜYÜK ÖDÜL", "weight": 4, "color": Color("#D97706")}
]

## Günlük VIP Çarkı: sıkılaştırılmış ama Günlük Çark'tan ~4,4 kat daha değerli + özel VIP şovu.
const VIP_SEGMENTS: Array = [
	{"type": "coins", "amount": 60, "label": "60", "sub": "ALTIN", "weight": 22, "color": Color("#7C3AED")},
	{"type": "booster", "id": "hammer", "amount": 2, "label": "ÇEKİÇ", "sub": "x2", "weight": 12, "color": Color("#B45309")},
	{"type": "coins", "amount": 95, "label": "95", "sub": "ALTIN", "weight": 18, "color": Color("#1D4ED8")},
	{"type": "booster", "id": "rotate", "amount": 2, "label": "DÖNDÜR", "sub": "x2", "weight": 10, "color": Color("#6326C9")},
	{"type": "coins", "amount": 160, "label": "160", "sub": "ALTIN", "weight": 14, "color": Color("#7C3AED")},
	{"type": "booster", "id": "refresh", "amount": 2, "label": "YENİLE", "sub": "x2", "weight": 10, "color": Color("#B45309")},
	{"type": "booster", "id": "bomb", "amount": 2, "label": "BOMBA", "sub": "x2", "weight": 8, "color": Color("#B91C1C")},
	{"type": "coins", "amount": 450, "label": "450", "sub": "BÜYÜK ÖDÜL", "weight": 6, "color": Color("#D97706")}
]

## true: günlük VIP Çarkı (reklamsız, özel VIP animasyonlu). Ağaca eklemeden önce ayarlanır.
var vip_mode: bool = false
## true: herkese açık ücretsiz Günlük Çark (VIP'den çok daha mütevazı).
var daily_mode: bool = false

var _wheel: Control
var _vip_halo: Control = null
var _vip_time: float = 0.0
var _spin_btn: Button
var _title_lbl: Label
var _result_lbl: Label
var _rng := RandomNumberGenerator.new()
var _spun: bool = false
var _won_index: int = -1
var _tx: String = ""


func _ready() -> void:
	_rng.randomize()
	# Sonuç çark açılır açılmaz belirlenip kaydedilir: uygulama çevrilmeden kapanırsa
	# ödül bir sonraki açılışta verilir (AdManager.pending_wheel).
	_won_index = _pick_weighted_index()
	_tx = AdManager.begin_wheel_reward(_won_index, vip_mode)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.025, 0.15, 1.0) if vip_mode else Color(0.02, 0.043, 0.031, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# VIP'e özel dönen altın-mor kraliyet ışın halesi ve yükselen altın kıvılcımlar
	if vip_mode and DisplayServer.get_name() != "headless":
		_vip_halo = Control.new()
		_vip_halo.set_anchors_preset(Control.PRESET_FULL_RECT)
		_vip_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vip_halo.draw.connect(_draw_vip_halo)
		add_child(_vip_halo)
		if not JuicyEffectsManager.reduced_motion():
			var sp := CPUParticles2D.new()
			sp.position = Vector2(360, 640)
			sp.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			sp.emission_rect_extents = Vector2(340, 600)
			sp.amount = 28
			sp.lifetime = 3.2
			sp.gravity = Vector2(0, -32)
			sp.initial_velocity_min = 10.0
			sp.initial_velocity_max = 36.0
			sp.scale_amount_min = 2.5
			sp.scale_amount_max = 6.0
			sp.color = Color("#FDE047", 0.55)
			add_child(sp)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 22)
	center.add_child(vb)

	var title_txt: String = "✦ VIP ÇARKI ✦" if vip_mode else ("GÜNLÜK ÇARK" if daily_mode else "HEDİYE ÇARKI")
	_title_lbl = ThemeManager.make_title(title_txt, 52, "gold_light", true)
	vb.add_child(_title_lbl)

	var wheel_holder := Control.new()
	wheel_holder.custom_minimum_size = Vector2(560, 600)
	vb.add_child(wheel_holder)

	_wheel = Control.new()
	_wheel.size = Vector2(560, 560)
	_wheel.position = Vector2(0, 36)
	_wheel.pivot_offset = _wheel.size * 0.5
	_wheel.draw.connect(_draw_wheel)
	wheel_holder.add_child(_wheel)

	var pointer := Control.new()
	pointer.size = Vector2(560, 48)
	pointer.draw.connect(func() -> void:
		var cx: float = pointer.size.x * 0.5
		pointer.draw_colored_polygon(PackedVector2Array([
			Vector2(cx - 20, 0), Vector2(cx + 20, 0), Vector2(cx, 44)
		]), Color("#FDE68A"))
		pointer.draw_polyline(PackedVector2Array([
			Vector2(cx - 20, 0), Vector2(cx + 20, 0), Vector2(cx, 44), Vector2(cx - 20, 0)
		]), Color("#06100C"), 3.0, true)
	)
	wheel_holder.add_child(pointer)

	var sub_txt: String = "Günlük VIP ayrıcalığın hazır!" if vip_mode else ("Günde 1 ücretsiz çevirme hakkın hazır." if daily_mode else "Reklam için teşekkürler. Çevir, kazan.")
	_result_lbl = ThemeManager.make_label(sub_txt, 24, "text_dim", true)
	vb.add_child(_result_lbl)

	_spin_btn = ThemeManager.make_button("ÇEVİR", 34, "purple" if vip_mode else "amber_solid", 18, "gift")
	_spin_btn.custom_minimum_size = Vector2(560, 104)
	_spin_btn.pressed.connect(_on_button)
	vb.add_child(_spin_btn)

	# Oranlar: küçük düğme, basınca olasılıklar ayrı bir pencerede (çarkın yerleşimi kaymaz).
	var odds_btn := ThemeManager.make_button("ORANLAR", 18, "stone", 10)
	odds_btn.custom_minimum_size = Vector2(220, 52)
	odds_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	odds_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		var m: Control = load("res://scripts/NoticeModal.gd").new()
		m.title_text = "VIP ÇARKI ORANLARI" if vip_mode else "ÇARK ORANLARI"
		m.body_lines = odds_lines(vip_mode)
		m.primary_text = "TAMAM"
		m.icon_name = "gift"
		add_child(m)
	)
	vb.add_child(odds_btn)


func _on_button() -> void:
	if not _spun:
		_spin()
	else:
		AudioManager.play_ui_click()
		closed.emit()


func _segs() -> Array:
	return VIP_SEGMENTS if vip_mode else SEGMENTS


func _pick_weighted_index() -> int:
	var segs: Array = _segs()
	var total: int = 0
	for s in segs:
		total += int(s["weight"])
	var roll: int = _rng.randi_range(1, total)
	var acc: int = 0
	for i in range(segs.size()):
		acc += int(segs[i]["weight"])
		if roll <= acc:
			return i
	return 0


func _spin() -> void:
	_spun = true
	_spin_btn.disabled = true
	AudioManager.play_pickup()

	# Dilim i, açısı [i*step, (i+1)*step] aralığında, 0 açı = yukarı (ok) yönü.
	# Çarkı döndürünce dilimin ortası oka gelmeli: rotation = -(i + 0.5) * step
	var step: float = TAU / float(_segs().size())
	var jitter: float = _rng.randf_range(-0.32, 0.32) * step
	var target: float = TAU * 5.0 - (float(_won_index) + 0.5) * step + jitter

	var tw := create_tween()
	tw.tween_property(_wheel, "rotation", target, 3.4).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_finish_spin)


func _process(delta: float) -> void:
	if not vip_mode or JuicyEffectsManager.reduced_motion():
		return
	_vip_time += delta
	if _vip_halo != null and is_instance_valid(_vip_halo):
		_vip_halo.queue_redraw()
	if _wheel != null and is_instance_valid(_wheel):
		_wheel.queue_redraw()


func _draw_vip_halo() -> void:
	if _vip_halo == null:
		return
	var c: Vector2 = _vip_halo.size * 0.5
	var r_out: float = maxf(_vip_halo.size.x, _vip_halo.size.y) * 0.72
	var r_in: float = 120.0
	var pulse: float = 0.5 + 0.5 * sin(_vip_time * 2.6)
	for i in range(12):
		var a0: float = _vip_time * 0.35 + float(i) * TAU / 12.0
		var a1: float = a0 + 0.17
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var col := Color(0.98, 0.80, 0.28, 0.08 + 0.05 * pulse) if i % 2 == 0 else Color(0.75, 0.45, 0.98, 0.07 + 0.04 * pulse)
		_vip_halo.draw_colored_polygon(PackedVector2Array([c + d0 * r_in, c + d0 * r_out, c + d1 * r_out, c + d1 * r_in]), col)
	_vip_halo.draw_circle(c, 315.0 + 10.0 * pulse, Color(0.98, 0.78, 0.25, 0.12 + 0.06 * pulse))


func _finish_spin() -> void:
	var seg: Dictionary = _segs()[_won_index]
	_grant(seg)
	AudioManager.play_new_best()
	var center_g: Vector2 = get_global_transform() * (size * 0.5)
	if vip_mode:
		JuicyEffectsManager.play_record_confetti()
		JuicyEffectsManager.spawn_starburst(center_g, Color("#FDE047"))
		JuicyEffectsManager.spawn_golden_ring(center_g, 280.0, Color("#C084FC"))
		if not JuicyEffectsManager.reduced_motion():
			JuicyEffectsManager.shake(5.5, 0.22)
	else:
		JuicyEffectsManager.burst_at(center_g, Color("#FDE68A"), 20)
	_title_lbl.text = ThemeManager.localize("✦ VIP ÖDÜLÜ! ✦" if vip_mode else "KAZANDIN!")
	if vip_mode and not JuicyEffectsManager.reduced_motion():
		_title_lbl.pivot_offset = _title_lbl.size * 0.5
		_title_lbl.scale = Vector2(0.6, 0.6)
		var tw_t := create_tween()
		tw_t.tween_property(_title_lbl, "scale", Vector2(1.16, 1.16), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw_t.tween_property(_title_lbl, "scale", Vector2.ONE, 0.12)
	_result_lbl.text = ThemeManager.localize(describe(seg))
	# Güçlendirici tavandaysa fazlası altına döndü: oyuncu ödülün boşa gitmediğini görsün.
	if GameState.last_overflow_coins > 0:
		_result_lbl.text += "
" + ThemeManager.localize("En çok %d: +%d Altın") % [GameState.FREE_BOOSTER_CAP, GameState.last_overflow_coins]
	_spin_btn.text = ThemeManager.localize("AL")
	_spin_btn.disabled = false


func _grant(seg: Dictionary) -> void:
	GameState.apply_reward_once(_tx, reward_of(seg), true)
	AdManager.finish_wheel_reward()


static func segment(index: int, vip: bool = false) -> Dictionary:
	var segs: Array = VIP_SEGMENTS if vip else SEGMENTS
	return segs[clampi(index, 0, segs.size() - 1)]


## Oranlar (Google Play: ücretli rastgele ödüllerde olasılıklar gösterilmeli).
## Her dilimin payı = ağırlık / toplam ağırlık, yüzde olarak (tam sayıya yuvarlanmış).
static func odds_percent(vip: bool = false) -> Array:
	var segs: Array = VIP_SEGMENTS if vip else SEGMENTS
	var total: int = 0
	for s in segs:
		total += int(s["weight"])
	var out: Array = []
	for s in segs:
		out.append(100.0 * float(s["weight"]) / float(total))
	return out


## Ekranda gösterilen satırlar: "+25 Altın  ·  %30" (dile göre çevrilmiş, yüzde biçimi dile göre).
static func odds_lines(vip: bool = false) -> Array:
	var segs: Array = VIP_SEGMENTS if vip else SEGMENTS
	var pct: Array = odds_percent(vip)
	var tr: bool = ThemeManager.lang == "tr"
	var out: Array = []
	for i in range(segs.size()):
		var p: String = ("%%%d" if tr else "%d%%") % int(round(float(pct[i])))
		out.append(ThemeManager.localize(describe(segs[i])) + "  ·  " + p)
	return out


static func reward_of(seg: Dictionary) -> Dictionary:
	if str(seg["type"]) == "coins":
		return {"coins": int(seg["amount"])}
	return {"booster": str(seg["id"]), "booster_amount": int(seg["amount"])}


static func describe(seg: Dictionary) -> String:
	if str(seg["type"]) == "coins":
		return "+%d Altın" % int(seg["amount"])
	var names: Dictionary = {"hammer": "Çekiç", "rotate": "Döndür", "refresh": "Yenile", "bomb": "Bomba"}
	return "+%d %s" % [int(seg["amount"]), str(names.get(str(seg["id"]), "Güçlendirici"))]


func _draw_wheel() -> void:
	var draw_segs: Array = _segs()
	var c: Vector2 = _wheel.size * 0.5
	var radius: float = _wheel.size.x * 0.5 - 6.0
	var step: float = TAU / float(draw_segs.size())
	var font: Font = ThemeManager.font_body if ThemeManager.font_body != null else ThemeDB.fallback_font

	if vip_mode:
		var vp: float = 0.5 + 0.5 * sin(_vip_time * 4.5)
		_wheel.draw_circle(c, radius + 20.0, Color(0.98, 0.80, 0.25, 0.25 + 0.18 * vp))
		_wheel.draw_circle(c, radius + 14.0, Color("#4C1D95"))
		_wheel.draw_circle(c, radius + 9.0, Color("#FACC15"))
	else:
		_wheel.draw_circle(c, radius + 14.0, Color("#0B1612"))
		_wheel.draw_circle(c, radius + 8.0, Color("#F59E0B"))
	for i in range(draw_segs.size()):
		# 0 açı yukarı bakacak şekilde (-PI/2 kaydırma)
		var a0: float = float(i) * step - PI * 0.5
		var a1: float = a0 + step
		var pts := PackedVector2Array([c])
		for k in range(17):
			var a: float = lerpf(a0, a1, float(k) / 16.0)
			pts.append(c + Vector2(cos(a), sin(a)) * radius)
		_wheel.draw_colored_polygon(pts, draw_segs[i]["color"])
		_wheel.draw_line(c, c + Vector2(cos(a0), sin(a0)) * radius, Color("#FDE68A", 0.6), 2.0, true)

		if font != null:
			var mid: float = a0 + step * 0.5
			var lp: Vector2 = c + Vector2(cos(mid), sin(mid)) * radius * 0.64
			_wheel.draw_set_transform(lp, mid + PI * 0.5, Vector2.ONE)
			_wheel.draw_string(font, Vector2(-70, 4), ThemeManager.localize(str(draw_segs[i]["label"])), HORIZONTAL_ALIGNMENT_CENTER, 140, 26, Color("#F3EFE6"))
			_wheel.draw_string(font, Vector2(-70, 26), ThemeManager.localize(str(draw_segs[i]["sub"])), HORIZONTAL_ALIGNMENT_CENTER, 140, 16, Color("#E6F2EC"))
			_wheel.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	_wheel.draw_circle(c, 40.0, Color("#362508"))
	_wheel.draw_circle(c, 33.0, Color("#B45309"))
	_wheel.draw_circle(c, 29.0, Color("#F59E0B"))
