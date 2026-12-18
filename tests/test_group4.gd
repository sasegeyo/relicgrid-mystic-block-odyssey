extends SceneTree
## Grup 4 (Arayüz tutarlılığı) doğrulama testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tests/test_group4.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _collect_labels(node: Node, out: Array[Label]) -> void:
	if node is Label:
		out.append(node)
	for ch in node.get_children():
		_collect_labels(ch, out)


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	if node is Button:
		out.append(node)
	for ch in node.get_children():
		_collect_buttons(ch, out)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var tm = root.get_node("ThemeManager")
	var gs = root.get_node("GameState")
	var LocaleDataCls := load("res://scripts/LocaleData.gd")
	var GridBoardCls := load("res://scripts/GridBoard.gd")

	tm.lang = "tr"

	# 1) Booster ikonları altın konturlu SVG olmalı, çekiç ve bomba ayrı olmalı
	for bid in ["hammer", "rotate", "refresh", "bomb"]:
		_assert(tm.is_full_color_icon(bid) and tm.get_icon(bid).resource_path.ends_with(".svg"), "Booster '%s' altın konturlu SVG ikon kullanıyor" % bid)
		_assert(tm.get_icon(bid) != null, "Booster '%s' ikonu yüklendi" % bid)
	_assert(tm.get_icon("hammer") != tm.get_icon("bomb"), "Çekiç ve bomba ikonları farklı")

	# 2) ThemeManager.make_back_button tutarlılığı
	var bb: Button = tm.make_back_button()
	_assert(bb.custom_minimum_size == Vector2(64, 54), "make_back_button boyutu 64x54")
	_assert(bb.icon == tm.get_icon("back"), "make_back_button back ikonu kullanıyor")
	_assert(bb.text == "", "make_back_button sadece ikon")
	bb.free()

	# 3) GameScene kontrolleri: etiketsiz taç yok, booster etiketleri var, hedef satırı formatı, macera kaybı
	gs.active_mode = gs.PlayMode.CAMPAIGN
	gs.selected_stage = 7
	var game_scene: Control = (load("res://scenes/GameScene.tscn") as PackedScene).instantiate()
	root.add_child(game_scene)

	_assert(game_scene._joker_toggle_btn == null, "Etiketsiz taç butonu kaldırıldı")
	var g_labels: Array[Label] = []
	_collect_labels(game_scene, g_labels)
	var g_texts: Array[String] = []
	for l in g_labels:
		g_texts.append(l.text)
	for b_lbl in ["ÇEKİÇ", "DÖNDÜR", "YENİLE", "BOMBA"]:
		_assert(g_texts.has(b_lbl), "GameScene booster şeridinde '%s' etiketi var" % b_lbl)

	# _star_moves_hint TR ve EN
	game_scene.moves_used = 8
	var hint_tr: String = game_scene._star_moves_hint()
	_assert(hint_tr.begins_with("★★★ için 8/") and hint_tr.ends_with(" hamle"), "Hedef satırı TR: '%s'" % hint_tr)
	tm.lang = "en"
	var hint_en: String = game_scene._star_moves_hint()
	_assert(hint_en.begins_with("★★★ in 8/") and hint_en.ends_with(" moves"), "Hedef satırı EN: '%s'" % hint_en)
	tm.lang = "tr"

	# Macera kaybı penceresi: güçlü başlık + "Hedefe X puan kaldı"
	# Grup 12b: bölümün hedefi satır/mücevher olabilir; puan hedefini sabitle
	game_scene.target_score = 1000
	game_scene.target_lines = 0
	game_scene.target_gems = 0
	game_scene.current_score = maxi(0, game_scene.target_score - 340)
	game_scene._trigger_game_over()
	var m_labels: Array[Label] = []
	_collect_labels(game_scene._modal_box, m_labels)
	var has_strong_title: bool = false
	var has_goal_gap: bool = false
	for l in m_labels:
		if l.text == "BÖLÜM BİTMEDİ" or l.text == "ÇOK YAKLAŞTIN!":
			has_strong_title = true
		if l.text.find("340") != -1 and l.text.find("Hedefe") != -1:
			has_goal_gap = true
	_assert(has_strong_title, "Macera kaybı penceresi güçlü başlık gösteriyor")
	_assert(has_goal_gap, "Macera kaybı penceresi hedefe kalan puanı (340) gösteriyor")
	game_scene.queue_free()

	# 4) MainMenu: mozaik şeridi başlığı + alt menü yazı boyutu >= 17
	var menu_scene: Control = (load("res://scenes/MainMenu.tscn") as PackedScene).instantiate()
	root.add_child(menu_scene)
	var mm_labels: Array[Label] = []
	_collect_labels(menu_scene, mm_labels)
	var has_mosaic_title: bool = false
	var nav_font_ok: bool = false
	for l in mm_labels:
		if l.text == "HAFTALIK MOZAİK":
			has_mosaic_title = true
		if l.text == "GÖREV":
			nav_font_ok = l.get_theme_font_size("font_size") >= 17
	_assert(has_mosaic_title, "MainMenu mozaik şeridinde 'HAFTALIK MOZAİK' başlığı var")
	_assert(nav_font_ok, "MainMenu alt menü yazı boyutu >= 17")
	menu_scene.queue_free()

	# 5) ShopScene: koyu temada açılıyor, satın al butonları ikonlu, geri butonu 64x54
	tm.set_appearance_mode("dark", false)
	var shop_scene: Control = (load("res://scenes/ShopScene.tscn") as PackedScene).instantiate()
	root.add_child(shop_scene)
	var s_btns: Array[Button] = []
	_collect_buttons(shop_scene, s_btns)
	var shop_back_ok: bool = false
	var no_ads_icon_ok: bool = true
	for b in s_btns:
		if b.icon == tm.get_icon("back") and b.custom_minimum_size == Vector2(64, 54):
			shop_back_ok = true
		if b.text == "VIP AÇ" and b.icon == null:
			no_ads_icon_ok = false
	_assert(shop_back_ok, "ShopScene geri butonu ThemeManager.make_back_button (64x54) ile tutarlı")
	_assert(no_ads_icon_ok, "ShopScene satın al butonları ikonlu")
	shop_scene.queue_free()

	# 6) Diğer sahneler hatasız yükleniyor ve geri butonu 64x54
	for scene_path in ["res://scenes/BattlePassScene.tscn", "res://scenes/CampaignMap.tscn", "res://scenes/ClanScene.tscn", "res://scenes/WeeklyCohort.tscn"]:
		var sc: Control = (load(scene_path) as PackedScene).instantiate()
		root.add_child(sc)
		var btns: Array[Button] = []
		_collect_buttons(sc, btns)
		var found_back: bool = false
		for b in btns:
			if b.icon == tm.get_icon("back") and b.custom_minimum_size == Vector2(64, 54):
				found_back = true
				break
		_assert(found_back, "%s geri butonu 64x54 tutarlı" % scene_path.get_file())
		sc.queue_free()

	# 7) Uçan puan yazıları üst üste binmiyor
	var gb = GridBoardCls.new()
	gb._spawn_floating_text("+100", Vector2(200, 200), Color.WHITE, 26)
	gb._spawn_floating_text("+200", Vector2(200, 200), Color.WHITE, 26)
	_assert(gb._active_floating_labels.size() == 2, "2 uçan puan etiketi oluşturuldu")
	var y1: float = gb._active_floating_labels[0].position.y
	var y2: float = gb._active_floating_labels[1].position.y
	_assert(absf(y1 - y2) >= 35.0, "Uçan puan yazıları üst üste binmiyor (dy=%.1f)" % absf(y1 - y2))
	gb.free()

	# 8) LocaleData İngilizce karşılıkları
	for tr_key in [
		"★★★ için %d/%d hamle", "★★ için %d/%d hamle", "BÖLÜM BİTMEDİ",
		"ÇOK YAKLAŞTIN!", "Hedefe %d puan kaldı", "%d engel kaldı",
		"Hedefe %d puan · %d engel kaldı", "HAFTALIK MOZAİK", "%d gün seri"
	]:
		var en_val: String = LocaleDataCls.translate_text(tr_key, "en")
		_assert(en_val != tr_key, "LocaleData EN karşılığı var: '%s' -> '%s'" % [tr_key, en_val])

	if _failures.is_empty():
		print("ALL GROUP 4 TESTS PASSED!")
		quit(0)
	else:
		print("GROUP 4 TESTS FAILED: %d" % _failures.size())
		quit(1)
