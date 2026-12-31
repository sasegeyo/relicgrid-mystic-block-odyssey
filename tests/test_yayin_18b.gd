extends SceneTree
## Grup 18b (TR/EN dil tutarlılığı) doğrulama testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_yayin_18b.gd

const LocaleDataScript := preload("res://scripts/LocaleData.gd")

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _collect_texts(root_node: Node) -> Array[String]:
	var out: Array[String] = []
	var st: Array = [root_node]
	while not st.is_empty():
		var n: Node = st.pop_back()
		if n is Label:
			var t: String = (n as Label).text.strip_edges()
			if t != "" and not out.has(t):
				out.append(t)
		elif n is Button:
			var t2: String = (n as Button).text.strip_edges()
			if t2 != "" and not out.has(t2):
				out.append(t2)
		for ch in n.get_children():
			st.append(ch)
	return out


func _has_turkish_chars(s: String) -> bool:
	for ch in ["Ş", "ş", "Ğ", "ğ", "İ", "ı", "Ö", "ö", "Ü", "ü", "Ç", "ç"]:
		if s.find(ch) >= 0:
			return true
	return false


func _run() -> void:
	await process_frame
	var tm := root.get_node_or_null("/root/ThemeManager")
	var gs := root.get_node_or_null("/root/GameState")
	var am := root.get_node_or_null("/root/AnalyticsManager")
	_assert(tm != null and gs != null, "ThemeManager ve GameState erişilebilir")
	if tm == null or gs == null:
		quit(1)
		return
	if am:
		am.set_consent(true)
	gs.first_launch_done = true
	gs.best_normal_endless = gs.CLAN_CREATE_MIN_RECORD
	gs.coins = maxi(gs.coins, gs.CLAN_CREATE_MIN_COINS)
	gs.create_clan("Test Klan")
	gs.no_ads = false

	# 1. Doğrudan LocaleData TR çevirileri (TR ekranda İngilizce kalmamalı)
	_assert(LocaleDataScript.translate_text("NO ADS", "tr") == "REKLAMSIZ", "TR: NO ADS -> REKLAMSIZ")
	_assert(LocaleDataScript.translate_text("REKLAM  ·  NO ADS", "tr") == "REKLAMSIZ OYNA", "TR: REKLAM · NO ADS -> REKLAMSIZ OYNA")
	_assert(LocaleDataScript.translate_text("VIP AÇ", "tr") == "REKLAMSIZ AÇ", "TR: VIP AÇ -> REKLAMSIZ AÇ")
	_assert(LocaleDataScript.translate_text("FEVER", "tr") == "ATEŞ MODU", "TR: FEVER -> ATEŞ MODU")
	_assert(LocaleDataScript.translate_text("FEVER 40%", "tr") == "ATEŞ 40%", "TR: FEVER 40% -> ATEŞ 40%")
	_assert(LocaleDataScript.translate_text("HARİKA!  COMBO x3!", "tr") == "HARİKA!  KOMBO x3!", "TR: COMBO -> KOMBO")

	# 2. Doğrudan LocaleData EN çevirileri (EN ekranda Türkçe kalmamalı)
	_assert(LocaleDataScript.translate_text("HARİKA!  COMBO x3!", "en") == "GREAT!  COMBO x3!", "EN: HARİKA! COMBO -> GREAT! COMBO")
	_assert(LocaleDataScript.translate_text("GÖREV", "en") == "QUESTS", "EN: GÖREV -> QUESTS")
	_assert(LocaleDataScript.translate_text("TEMANI SEÇ", "en") == "CHOOSE YOUR THEME", "EN: TEMANI SEÇ -> CHOOSE YOUR THEME")
	_assert(LocaleDataScript.translate_text("SATIN ALIMLARI GERİ YÜKLE", "en") == "RESTORE PURCHASES", "EN: SATIN ALIMLARI GERİ YÜKLE")
	_assert(LocaleDataScript.translate_text("SENİN LİGİN", "en") == "YOUR LEAGUE", "EN: SENİN LİGİN -> YOUR LEAGUE")

	# 3. Sahne taraması: EN modunda Türkçe sızıntı = 0 (dil adları hariç)
	var lang_names := ["TÜRKÇE", "FRANÇAIS", "ESPAÑOL", "PORTUGUÊS", "DEUTSCH"]
	var scenes := [
		["MainMenu", "res://scenes/MainMenu.tscn"],
		["ShopScene", "res://scenes/ShopScene.tscn"],
		["WeeklyCohort", "res://scenes/WeeklyCohort.tscn"],
		["ClanScene", "res://scenes/ClanScene.tscn"],
		["BattlePassScene", "res://scenes/BattlePassScene.tscn"],
		["CampaignMap", "res://scenes/CampaignMap.tscn"]
	]
	var panels := [
		["SettingsPanel", "res://scripts/SettingsPanel.gd"],
		["ThemePickerModal", "res://scripts/ThemePickerModal.gd"],
		["QuestsPanel", "res://scripts/QuestsPanel.gd"],
		["AchievementsPanel", "res://scripts/AchievementsPanel.gd"],
		["DailyLoginPanel", "res://scripts/DailyLoginPanel.gd"]
	]

	tm.lang = "en"
	for item in scenes:
		var node: Node = (load(item[1]) as PackedScene).instantiate()
		root.add_child(node)
		await process_frame
		var leaks: Array[String] = []
		for t in _collect_texts(node):
			if t in lang_names:
				continue
			if _has_turkish_chars(t):
				leaks.append(t)
		_assert(leaks.is_empty(), "EN %s sahnesinde Türkçe sızıntı yok (bulunan: %s)" % [item[0], str(leaks)])
		node.queue_free()
		await process_frame

	for p in panels:
		var pnode: Node = (load(p[1])).new()
		root.add_child(pnode)
		await process_frame
		var leaks2: Array[String] = []
		for t in _collect_texts(pnode):
			if t in lang_names:
				continue
			if _has_turkish_chars(t):
				leaks2.append(t)
		_assert(leaks2.is_empty(), "EN %s panelinde Türkçe sızıntı yok (bulunan: %s)" % [p[0], str(leaks2)])
		pnode.queue_free()
		await process_frame

	# 4. Sahne taraması: TR modunda NO ADS / VIP AÇ / MIDNIGHT AMOLED sızıntısı = 0
	tm.lang = "tr"
	for item in [["MainMenu", "res://scenes/MainMenu.tscn"], ["ShopScene", "res://scenes/ShopScene.tscn"]]:
		var node: Node = (load(item[1]) as PackedScene).instantiate()
		root.add_child(node)
		await process_frame
		var tr_leaks: Array[String] = []
		for t in _collect_texts(node):
			if t.find("NO ADS") >= 0 or t.find("VIP AÇ") >= 0:
				tr_leaks.append(t)
		_assert(tr_leaks.is_empty(), "TR %s sahnesinde NO ADS / VIP AÇ sızıntısı yok (bulunan: %s)" % [item[0], str(tr_leaks)])
		node.queue_free()
		await process_frame

	if _failures.is_empty():
		print("=== ALL GROUP 18b TESTS PASSED ===")
		quit(0)
	else:
		print("=== GROUP 18b TESTS FAILED (%d) ===" % _failures.size())
		for f in _failures:
			print("  - ", f)
		quit(1)
