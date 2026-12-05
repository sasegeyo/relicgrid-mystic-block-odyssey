extends SceneTree
## Grup 7 (Ekran düzeni, okunabilirlik, dürüst arayüz) doğrulama testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tests/test_group7.gd

var _failures: Array[String] = []

const ASPECTS: Dictionary = {
	"16:9": Vector2i(1080, 1920),
	"19.5:9": Vector2i(1080, 2340),
	"20:9": Vector2i(1080, 2400),
	"21:9": Vector2i(1080, 2520),
	"4:3": Vector2i(1536, 2048),
}
const TOUCH_MIN: float = 64.0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _in_scroll(c: Node) -> bool:
	var p: Node = c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


## Görünür düğmeler: ekran dışına taşan ve dokunma alanı küçük olanlar.
func _audit_buttons(scene_root: Node, vp: Rect2) -> Dictionary:
	var off: Array = []
	var small: Array = []
	var stack: Array = [scene_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if not (n is BaseButton):
			continue
		var b: BaseButton = n
		if not b.is_visible_in_tree() or b.modulate.a < 0.05:
			continue
		var gr: Rect2 = b.get_global_rect()
		if gr.size.x < 1.0 or gr.size.y < 1.0:
			continue
		var label: String = (b as Button).text if b is Button else str(b.name)
		var scroll: bool = _in_scroll(b)
		if gr.position.x < vp.position.x - 2.0 or gr.end.x > vp.end.x + 2.0 or ((not scroll) and (gr.position.y < -2.0 or gr.end.y > vp.end.y + 2.0)):
			off.append("%s %s" % [label, str(gr)])
		if minf(gr.size.x, gr.size.y) < TOUCH_MIN - 0.5:
			small.append("%s %dx%d" % [label, int(gr.size.x), int(gr.size.y)])
	return {"off": off, "small": small}


func _run() -> void:
	var gs = root.get_node("GameState")
	var an = root.get_node("AnalyticsManager")
	var tm = root.get_node("ThemeManager")
	var fx = root.get_node("JuicyEffectsManager")
	var bp = root.get_node("BattlePass")
	var adm = root.get_node("AdManager")
	var SafeAreaCls := load("res://scripts/SafeArea.gd")
	var PieceLibraryCls := load("res://scripts/PieceLibrary.gd")
	var MainMenuScript := load("res://scenes/MainMenu.gd")
	var GameScenePacked: PackedScene = load("res://scenes/GameScene.tscn")

	tm.lang = "tr"
	an.consent_granted = true
	an.has_consent_decision = true
	tm.has_chosen_appearance = true
	gs.first_launch_done = true
	gs.endless_tutorial_done = true
	gs.last_login_reward_key = gs.get_today_key()
	tm.reduced_motion = false

	# =========================================================================
	# 1) Güvenli alan yardımcısı (saf hesap)
	# =========================================================================
	# 1080x2400 telefon, üstte 100 px çentik, altta 63 px hareket çubuğu; görüntü 720x1600
	var ins: Dictionary = SafeAreaCls.compute_insets(Rect2i(0, 100, 1080, 2237), Vector2i(1080, 2400), Vector2(720, 1600))
	_assert(absf(float(ins["top"]) - 66.67) < 0.1 and absf(float(ins["bottom"]) - 42.0) < 0.1 and float(ins["left"]) == 0.0, "Güvenli alan: çentik ve alt çubuk görüntü birimine doğru çevrildi (üst=%.1f alt=%.1f)" % [float(ins["top"]), float(ins["bottom"])])
	var mg: Dictionary = SafeAreaCls.compute_margins(ins, 24, 24, 24, 22)
	_assert(int(mg["top"]) == 75 and int(mg["bottom"]) == 50 and int(mg["left"]) == 24 and int(mg["right"]) == 24, "Güvenli alan: kenar boşlukları = çentik + nefes payı, yanlar taban değerde (%s)" % str(mg))
	var mg0: Dictionary = SafeAreaCls.compute_margins(SafeAreaCls.compute_insets(Rect2i(), Vector2i(1080, 1920), Vector2(720, 1280)), 24, 24, 24, 22)
	_assert(int(mg0["top"]) == 24 and int(mg0["bottom"]) == 22, "Güvenli alan: çentiksiz ekranda taban boşluklar kalır")
	var ins_l: Dictionary = SafeAreaCls.compute_insets(Rect2i(80, 0, 2320, 1080), Vector2i(2400, 1080), Vector2(1600, 720))
	_assert(absf(float(ins_l["left"]) - 53.33) < 0.1 and float(ins_l["right"]) == 0.0, "Güvenli alan: yan çentik doğru tarafa yazıldı")
	_assert(SafeAreaCls.uses_device_safe_area() == false, "Güvenli alan: masaüstünde ekran güvenli alanı kullanılmaz")

	# =========================================================================
	# 2) 5 ekran oranında oyun ekranı: tahta, HUD, tepsi, bildirimler, düğmeler
	# =========================================================================
	var orig_size: Vector2i = root.size
	for asp in ASPECTS.keys():
		root.size = ASPECTS[asp]
		await _frames(2)
		var vp: Rect2 = root.get_visible_rect()
		gs.active_mode = gs.PlayMode.MODE_NORMAL_ENDLESS
		gs.selected_stage = 0
		root.get_node("BoardSaveManager").clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)
		var g: Control = GameScenePacked.instantiate()
		root.add_child(g)
		await _frames(4)
		var br: Rect2 = g.grid_board.get_board_global_rect()
		var tray_r: Rect2 = g.piece_tray.get_global_rect()
		var hud_r: Rect2 = g._score_holder.get_global_rect()
		var st_r: Rect2 = g._status_label.get_global_rect()
		var co_r: Rect2 = g._combo_label.get_global_rect()
		_assert(vp.encloses(br) and br.size.x > 300.0, "[%s] Tahta ekranın içinde ve yeterince büyük (%s)" % [asp, str(br.size)])
		_assert(not br.intersects(tray_r) and hud_r.end.y <= br.position.y + 1.0, "[%s] HUD ve tepsi tahtaya binmiyor" % asp)
		_assert(br.grow(1.0).encloses(st_r) and br.grow(1.0).encloses(co_r) and not st_r.intersects(co_r), "[%s] Durum ve kombo yazıları tahtaya bağlı ve birbirine binmiyor" % asp)
		var au: Dictionary = _audit_buttons(g, vp)
		_assert((au["off"] as Array).is_empty(), "[%s] Oyun ekranında ekran dışına taşan düğme yok %s" % [asp, str(au["off"])])
		_assert((au["small"] as Array).is_empty(), "[%s] Oyun ekranında tüm düğmeler en az %d birim %s" % [asp, int(TOUCH_MIN), str(au["small"])])
		g.queue_free()
		await _frames(2)

		for sp in ["res://scenes/MainMenu.tscn", "res://scenes/BattlePassScene.tscn", "res://scenes/WeeklyCohort.tscn", "res://scenes/ClanScene.tscn", "res://scenes/ShopScene.tscn", "res://scenes/CampaignMap.tscn"]:
			var sc: Node = (load(sp) as PackedScene).instantiate()
			root.add_child(sc)
			await _frames(4)
			var au2: Dictionary = _audit_buttons(sc, vp)
			var nm: String = sp.get_file().get_basename()
			_assert((au2["off"] as Array).is_empty() and (au2["small"] as Array).is_empty(), "[%s] %s: taşan yok, dokunma alanları yeterli (taşan=%s küçük=%s)" % [asp, nm, str(au2["off"]), str(au2["small"])])
			sc.queue_free()
			await _frames(2)
	root.size = orig_size
	await _frames(2)

	# =========================================================================
	# 3) Az hareket: aynı hamle -> aynı puan ve aynı tahta (sadece efekt farkı)
	# =========================================================================
	var results: Array = []
	for rm in [false, true]:
		tm.reduced_motion = rm
		gs.active_mode = gs.PlayMode.MODE_NORMAL_ENDLESS
		root.get_node("BoardSaveManager").clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)
		var g2: Control = GameScenePacked.instantiate()
		root.add_child(g2)
		await _frames(2)
		var cells: Array = []
		for c in range(1, 8):
			cells.append({"x": c, "y": 0, "color": "jade"})
		for r in range(1, 8):
			cells.append({"x": 0, "y": r, "color": "jade"})
		g2.grid_board.import_occupied_cells(cells)
		g2.current_score = 0
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var mono: Dictionary = PieceLibraryCls.create_piece_instance(PieceLibraryCls.get_shape_by_id("mono_1"), rng)
		var summ: Dictionary = g2.grid_board.place_piece(mono, Vector2i(0, 0))
		g2._on_piece_placed(summ)
		await _frames(2)
		results.append({"score": g2.current_score, "lines": int(summ.get("lines_cleared", 0)), "board": JSON.stringify(g2.grid_board.export_occupied_cells())})
		g2.queue_free()
		await _frames(2)
	_assert(int(results[0]["lines"]) == 2 and results[0]["score"] == results[1]["score"] and results[0]["board"] == results[1]["board"], "Az hareket: aynı hamle aynı puanı (%d / %d) ve aynı tahtayı verdi" % [int(results[0]["score"]), int(results[1]["score"])])

	# Efektler: az harekette sarsıntı yok, normalde üst sınırlı
	tm.reduced_motion = true
	fx._shake_intensity = 0.0
	fx._shake_duration = 0.0
	fx.shake(20.0, 0.3)
	_assert(fx._shake_intensity == 0.0, "Az hareket: ekran sarsıntısı kapalı")
	tm.reduced_motion = false
	fx.shake(40.0, 0.3)
	fx.shake(40.0, 0.3)
	_assert(fx._shake_intensity > 0.0 and fx._shake_intensity <= fx.SHAKE_MAX, "Sarsıntılar üst üste binmiyor, üst sınırda kalıyor (%.1f)" % fx._shake_intensity)
	fx._shake_intensity = 0.0
	fx._shake_duration = 0.0

	# Efekt önceliği: kısa sürede çok kıvılcım -> düşük öncelikliler atlanır, satır ışığı atlanmaz
	fx.fx_load = 0.0
	fx.fx_skipped = 0
	for _i in range(30):
		fx.burst_at(Vector2(100, 100), Color.WHITE, 8)
	var skipped_low: int = fx.fx_skipped
	_assert(skipped_low > 0 and skipped_low < 30, "Efekt önceliği: yoğun anda düşük öncelikli kıvılcımların bir kısmı atlandı (%d/30)" % skipped_low)
	var before_skip: int = fx.fx_skipped
	fx.flash_line(Vector2(200, 200), Vector2(400, 40), Color.WHITE)
	_assert(fx.fx_skipped == before_skip, "Efekt önceliği: satır ışığı yük altında bile çizildi")
	fx.fx_load = 0.0

	# =========================================================================
	# 4) Ayar kaydet/yükle; eski kayıtta alan yoksa kapalı
	# =========================================================================
	var cfg_path: String = tm.SETTINGS_PATH
	var cfg := ConfigFile.new()
	cfg.load(cfg_path)
	if cfg.has_section_key("accessibility", "reduced_motion"):
		cfg.erase_section_key("accessibility", "reduced_motion")
	cfg.save(cfg_path)
	tm.reduced_motion = true
	tm._load_accessibility_settings()
	_assert(tm.reduced_motion == false, "Eski ayar dosyasında alan yoksa Az hareket kapalı")
	var now_on: bool = tm.toggle_reduced_motion()
	tm.reduced_motion = false
	tm._load_accessibility_settings()
	_assert(now_on and tm.reduced_motion == true, "Az hareket ayarı kaydedilip yeniden yüklendi")
	cfg = ConfigFile.new()
	cfg.load(cfg_path)
	cfg.set_value("accessibility", "reduced_motion", "bozuk")
	cfg.save(cfg_path)
	tm._load_accessibility_settings()
	_assert(tm.reduced_motion == false, "Bozuk tipteki ayar varsayılana (kapalı) döndü")
	tm.toggle_reduced_motion()
	if tm.reduced_motion:
		tm.toggle_reduced_motion()
	tm.lang = "tr"  # ayar yeniden yüklenince cihaz diline dönmüş olabilir

	# =========================================================================
	# 5) Açılış pencere sırası: tek pencere, öncelik, oturum sınırı, ertelenen kaybolmaz
	# =========================================================================
	MainMenuScript._session_modals = 0
	adm.gift_backlog = []
	adm._perk_day = gs.get_today_key()
	adm._pending_notices = ["Kalıcı ödül A"]
	gs.week_summary = {"rank": 3, "from": 0, "to": 1, "coins": 100, "points": 500}
	adm.gift_backlog = [
		{"title": "GÜNLÜK HEDİYEN", "lines": ["+1 Çekiç"], "icon": "gift", "name": "daily_gift"},
		{"title": "GÜNLÜK HEDİYEN", "lines": ["+1 Bomba"], "icon": "gift", "name": "daily_gift"},
	]
	gs.starter_pack_bought = true  # başlangıç paketi bu testte devre dışı
	var q: Array = MainMenuScript.build_extras_queue()
	_assert(q == ["week", "notices", "gift", "gift"], "Pencere sırası öncelikli: hafta özeti > kalıcı ödül > günlük hediye (%s)" % str(q))
	var menu: Control = (load("res://scenes/MainMenu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames(2)
	an.recent_events.clear()
	menu._show_menu_extras()
	var shown_titles: Array = []
	var max_open: int = 0
	for _step in range(6):
		await _frames(1)
		var open_modals: Array = []
		for ch in menu.get_children():
			if ch.get_script() != null and str(ch.get_script().resource_path).ends_with("NoticeModal.gd") and not ch.is_queued_for_deletion():
				open_modals.append(ch)
		max_open = maxi(max_open, open_modals.size())
		if open_modals.is_empty():
			break
		var m: Control = open_modals[0]
		shown_titles.append(str(m.title_text))
		m.closed.emit()
		m.queue_free()
	_assert(max_open == 1, "Açılışta aynı anda en fazla 1 pencere (en çok %d)" % max_open)
	_assert(shown_titles.size() == MainMenuScript.MAX_SESSION_MODALS and str(shown_titles[0]) == "TERFİ!", "Oturumda en fazla %d pencere, ilki hafta özeti (%s)" % [MainMenuScript.MAX_SESSION_MODALS, str(shown_titles)])
	_assert(adm.gift_backlog.size() == 1, "Sınır dolunca kalan hediye notu kaybolmadı, sonraki açılışa bekliyor")
	var deferred_logged: bool = false
	for e in an.recent_events:
		if str(e["name"]) == "menu_modal_deferred":
			deferred_logged = true
	_assert(deferred_logged, "Ertelenen pencere analitiğe menu_modal_deferred olarak yazıldı")
	# Sonraki oturum: kalan pencere gösterilir
	MainMenuScript._session_modals = 0
	menu._show_menu_extras()
	await _frames(1)
	var next_open: int = 0
	for ch in menu.get_children():
		if ch.get_script() != null and str(ch.get_script().resource_path).ends_with("NoticeModal.gd") and not ch.is_queued_for_deletion():
			next_open += 1
			ch.closed.emit()
			ch.queue_free()
	_assert(next_open == 1 and adm.gift_backlog.is_empty(), "Sonraki açılışta ertelenen hediye notu gösterildi")
	menu.queue_free()
	gs.starter_pack_bought = false
	MainMenuScript._session_modals = 0
	await _frames(2)

	# =========================================================================
	# 6) Lig ve klan: yapay rakipler açıkça etiketli
	# =========================================================================
	for sp2 in ["res://scenes/WeeklyCohort.tscn", "res://scenes/ClanScene.tscn"]:
		var sc2: Node = (load(sp2) as PackedScene).instantiate()
		root.add_child(sc2)
		await _frames(3)
		var notice: Node = sc2.find_child("BotNotice", true, false)
		_assert(notice != null and notice is Label and (notice as Label).is_visible_in_tree() and (notice as Label).text.contains("bilgisayar"), "%s: rakiplerin bilgisayar tarafından oynatıldığı açıkça yazıyor" % sp2.get_file())
		sc2.queue_free()
		await _frames(2)
	var LocaleDataCls := load("res://scripts/LocaleData.gd")
	_assert(LocaleDataCls.translate_text("Rakipler bilgisayar tarafından oynatılır. Sıralaman gerçek puanınla hesaplanır.", "en").begins_with("Rivals are played"), "Bot notu İngilizceye çevriliyor")
	_assert(LocaleDataCls.translate_text("AZ HAREKET", "de") == "WENIGER BEWEGUNG", "Az hareket ayarı Almancaya çevriliyor")

	# =========================================================================
	# 7) Uzun metin taşmaz: kesilen düğmelerde yazı küçülerek sığar
	# =========================================================================
	var b := Button.new()
	b.text = "ПРИКЛЮЧЕНИЕ  ·  1/200"
	b.clip_text = true
	b.custom_minimum_size = Vector2(200, 64)
	b.size = Vector2(200, 64)
	root.add_child(b)
	tm.autofit_text(b, 24, 10)
	await _frames(1)
	var fs: int = b.get_theme_font_size("font_size")
	var tw: float = b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var sb: StyleBox = b.get_theme_stylebox("normal")
	var avail: float = 200.0 - (sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT) if sb != null else 0.0)
	_assert(fs < 24 and tw <= avail, "Uzun metin puntosu küçülerek düğmeye sığdı (punto=%d)" % fs)
	b.queue_free()

	# =========================================================================
	# 8) Durum bildirimleri üst üste binmez (sıraya girer)
	# =========================================================================
	root.get_node("BoardSaveManager").clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)
	var g3: Control = GameScenePacked.instantiate()
	root.add_child(g3)
	await _frames(2)
	g3.show_status("BİRİNCİ")
	g3.show_status("İKİNCİ")
	g3.show_status("İKİNCİ")
	_assert(g3._status_label.text == "BİRİNCİ" and g3._status_queue.size() == 1, "İkinci durum yazısı birincinin üstüne yazılmadı, sıraya girdi (tekrarı eklenmedi)")
	await create_timer(1.1).timeout
	_assert(g3._status_label.text == "İKİNCİ", "Sıradaki durum yazısı sonra gösterildi")

	# =========================================================================
	# 9) Analitik: öğretici ve sezon hunisi olayları
	# =========================================================================
	an.recent_events.clear()
	g3.queue_free()
	await _frames(2)
	gs.active_mode = gs.PlayMode.CAMPAIGN
	gs.selected_stage = 1
	root.get_node("BoardSaveManager").clear_saved_run(int(gs.PlayMode.CAMPAIGN), 1)
	var g4: Control = GameScenePacked.instantiate()
	root.add_child(g4)
	await _frames(3)
	var has_tut_step: bool = false
	for e in an.recent_events:
		if str(e["name"]) == "tutorial_step" and int(e["params"].get("step", 0)) == 1:
			has_tut_step = true
	_assert(has_tut_step, "Öğretici: tutorial_step (adım 1) olayı yazıldı")
	g4.skip_tutorial()
	var has_skip: bool = false
	for e in an.recent_events:
		if str(e["name"]) == "tutorial_skip":
			has_skip = true
	_assert(has_skip, "Öğretici: tutorial_skip olayı yazıldı")
	g4.queue_free()
	await _frames(2)

	an.recent_events.clear()
	var tier_before: int = bp.get_tier()
	bp.add_bonus_xp(bp.XP_PER_TIER)
	var tier_ev: bool = false
	for e in an.recent_events:
		if str(e["name"]) == "bp_tier_reached" and int(e["params"].get("tier", 0)) == tier_before + 1:
			tier_ev = true
	_assert(tier_ev, "Sezon: bp_tier_reached olayı yeni kademe numarasıyla yazıldı")
	var claim_ok: bool = bp.claim(tier_before + 1, false)
	var claim_ev: bool = false
	for e in an.recent_events:
		if str(e["name"]) == "bp_claim" and str(e["params"].get("track", "")) == "free":
			claim_ev = true
	_assert(claim_ok and claim_ev, "Sezon: bp_claim olayı (ücretsiz yol) yazıldı")
	var bps: Node = (load("res://scenes/BattlePassScene.tscn") as PackedScene).instantiate()
	root.add_child(bps)
	await _frames(2)
	var open_ev: bool = false
	for e in an.recent_events:
		if str(e["name"]) == "bp_open":
			open_ev = true
	_assert(open_ev, "Sezon: bp_open olayı yazıldı")
	bps.queue_free()
	await _frames(2)

	# Zorluk oyuncuya gösterilmiyor (bilinçli karar): oyun ekranında zorluk yazısı yok
	root.get_node("BoardSaveManager").clear_saved_run(int(gs.PlayMode.MODE_NORMAL_ENDLESS), 0)
	gs.active_mode = gs.PlayMode.MODE_NORMAL_ENDLESS
	var g5: Control = GameScenePacked.instantiate()
	root.add_child(g5)
	await _frames(3)
	var diff_txt: bool = false
	var st2: Array = [g5]
	while not st2.is_empty():
		var nd: Node = st2.pop_back()
		for ch in nd.get_children():
			st2.append(ch)
		if nd is Label or nd is Button:
			var tx: String = str(nd.text).to_upper()
			if tx.contains("ZORLUK") or tx.contains("DIFFICULTY"):
				diff_txt = true
	_assert(not diff_txt, "Oyun ekranında zorluk göstergesi yok")
	g5.queue_free()
	await _frames(2)

	print("")
	if _failures.is_empty():
		print("ALL GROUP 7 TESTS PASSED")
		quit(0)
	else:
		print("FAILED: %d" % _failures.size())
		for f in _failures:
			print("  - " + f)
		quit(1)
