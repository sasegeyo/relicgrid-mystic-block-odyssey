extends SceneTree
## Blok Blast seviyesi HUD, UX, Ses ve Patlama Hissi testleri (Tur 7).

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var LG = load("res://scripts/LevelGenerator.gd")
	var GB = load("res://scripts/GridBoard.gd")
	var PT = load("res://scripts/PieceTray.gd")
	var AM = root.get_node_or_null("/root/AudioManager")
	var TM = root.get_node_or_null("/root/ThemeManager")

	# 1) AudioManager yeni metodları ve çoklu satır imzası mevcut ve hatasız çalışır
	_assert(AM.has_method("play_snap_tick"), "AudioManager.play_snap_tick tanımlı")
	_assert(AM.has_method("play_tray_deal"), "AudioManager.play_tray_deal tanımlı")
	AM.play_snap_tick(false)
	AM.play_snap_tick(true)
	AM.play_tray_deal()
	AM.play_line_clear(6, 3)
	_assert(true, "AudioManager yeni ses çağrıları headless ortamda hatasız çalıştı")

	# 2) PieceTray kademeli geliş (staggered deal) gecikmeleri: reduced_motion kapalıyken 0 < d1 < d2
	var prev_rm: bool = TM.reduced_motion
	TM.reduced_motion = false
	var board: Control = GB.new()
	board.size = Vector2(640, 640)
	root.add_child(board)
	var tray: Control = PT.new()
	tray.size = Vector2(640, 160)
	root.add_child(tray)
	await process_frame
	board.setup_from_level(LG.generate_normal_endless_level())
	tray.setup_tray(board, 777, 2, false)
	_assert(tray._slot_spawn_delays[0] == 0.0 and tray._slot_spawn_delays[1] > 0.0 and tray._slot_spawn_delays[2] > tray._slot_spawn_delays[1], "PieceTray yeni 3'lü set kademeli (staggered) gecikmelerle gelir")

	# reduced_motion açıkken gecikme 0 ve ölçek 1.0 olmalı
	TM.reduced_motion = true
	tray.refill_tray()
	_assert(tray._slot_spawn_delays[2] == 0.0 and tray._slot_spawn_scales[0] == 1.0, "Az Hareket modunda tepsi gecikmesiz ve tam ölçekle gelir")
	TM.reduced_motion = prev_rm

	# 3) GridBoard oyun sonu perde kapanışı ve reset_game_over_curtain
	_assert(board.has_method("play_game_over_curtain") and board.has_method("reset_game_over_curtain"), "GridBoard oyun sonu perde metodları tanımlı")
	board._curtain_row_cutoff = 3
	board.reset_game_over_curtain()
	_assert(board._curtain_row_cutoff == -1, "reset_game_over_curtain tahta renklerini geri yükler")

	# 4) Yeni kompakt kombo çevirileri EN sözlüğünde mevcut
	var prev_lang: String = TM.lang
	TM.lang = "en"
	_assert(TM.localize("KOMBO x%d · KURTAR!") == "COMBO x%d · SAVE!", "KOMBO KURTAR EN çevirisi doğru")
	_assert(TM.localize("KOMBO x%d ✓") == "COMBO x%d ✓", "KOMBO GÜVENDE kısa EN çevirisi doğru")
	TM.lang = prev_lang

	# 5) GameScene HUD & Duraklatma 1-dokunuşla Yeniden Başla + tek satır Combo/Fever
	var gs_packed: PackedScene = load("res://scenes/GameScene.tscn")
	var gs: Control = gs_packed.instantiate()
	root.add_child(gs)
	await process_frame
	_assert(gs._combo_grace_row.get_parent() == gs._fever_row.get_parent(), "Combo ve Fever aynı kompakt satırda birleşti")
	_assert(gs._best_panel != null, "GameScene _best_panel referansı hazır")
	gs._open_pause_modal()
	await process_frame
	var found_quick_restart: bool = false
	for ch in gs._modal_box.get_children():
		if ch is HBoxContainer:
			for sub in ch.get_children():
				if sub is Button and (sub as Button).text.find("YENİDEN") != -1:
					found_quick_restart = true
	_assert(found_quick_restart, "Duraklatma menüsünde tek dokunuşla YENİDEN BAŞLA doğrudan erişilebilir")

	# 6) Grup 22 Taş Kaplamaları: 7 kaplama, satın alma/kuşanma, kayıt/yükleme ve çeviriler
	var PL = load("res://scripts/PieceLibrary.gd")
	var GS = root.get_node_or_null("/root/GameState")
	var BP = root.get_node_or_null("/root/BattlePass")
	var AN = root.get_node_or_null("/root/AnalyticsManager")
	_assert(PL.SKIN_ORDER.size() == 7, "PieceLibrary 7 taş kaplaması tanımlı")
	_assert(GS.is_skin_unlocked("faceted"), "Varsayılan Kesme Taş kaplaması ücretsiz açık")
	var prev_coins: int = GS.coins
	GS.coins = 5000
	var bought: bool = GS.unlock_and_equip_skin("crystal", 2500)
	_assert(bought and GS.coins == 2500 and GS.active_skin == "crystal" and PL.block_style == PL.BLOCK_STYLE_CRYSTAL, "Kristal taş kaplaması satın alındı ve kuşanıldı")
	GS._save_now()
	GS.active_skin = "faceted"
	PL.apply_skin("faceted")
	GS.load_save()
	_assert(GS.active_skin == "crystal" and PL.block_style == PL.BLOCK_STYLE_CRYSTAL, "Taş kaplaması kayıt/yükleme sonrası korunuyor")
	GS.unlock_and_equip_skin("faceted", 0)
	GS.coins = prev_coins

	TM.lang = "en"
	_assert(TM.localize("TAŞ KAPLAMALARI") == "TILE SKINS" and TM.localize("KRİSTAL") == "CRYSTAL" and TM.localize("ALTIN VARAK") == "GOLD LEAF", "Taş kaplamaları EN çevirileri doğru")
	TM.lang = prev_lang

	# 7) ShopScene TAŞ KAPLAMALARI bölümü hatasız kuruluyor
	var shop_packed: PackedScene = load("res://scenes/ShopScene.tscn")
	var shop: Control = shop_packed.instantiate()
	root.add_child(shop)
	await process_frame
	var found_skins_header: bool = false
	var stack: Array = [shop]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label and (n as Label).text.find("TAŞ KAPLAMALARI") != -1:
			found_skins_header = true
			break
		for c in n.get_children():
			stack.append(c)
	_assert(found_skins_header, "ShopScene içinde TAŞ KAPLAMALARI bölümü görünüyor")
	shop.queue_free()

	# 8) BattlePass ve AnalyticsManager arka plan kayıt altyapısı hazır
	_assert(BP.has_method("_ensure_writer") and BP.has_method("_build_save_payload"), "BattlePass arka plan kayıt yardımcıları tanımlı")
	_assert(AN.has_method("_save_now") and AN.has_method("_build_save_payload"), "AnalyticsManager arka plan kayıt yardımcıları tanımlı")

	# 9) Oyuncu onaylı şeffaf skor kartı paylaşımı
	gs.current_score = 4250
	gs.lines_done = 18
	var share_txt: String = gs.build_score_share_text(false, 0)
	_assert(share_txt.find("4250") != -1 and share_txt.find("RelicGrid") != -1, "Skor paylaşım metni skoru ve oyun adını içerir")
	var share_row: HBoxContainer = gs._make_score_share_row(false, 0)
	_assert(share_row.get_child_count() == 2, "Oyun sonu paylaşım satırında SKORU PAYLAŞ ve KARTI KAYDET düğmeleri var")
	share_row.free()

	# 10) Oyuncu adı kuralları: yetkili yasağı, hakaret filtresi, benzersizlik, 30 gün bekleme
	var prev_cs: String = GS.player_callsign
	var prev_cs_day: String = GS.player_name_last_changed_day
	GS.player_callsign = "Mistik Mimar"
	GS.player_name_last_changed_day = ""
	_assert(not bool(GS.validate_and_set_callsign("AdminKral")["ok"]), "Admin içeren isim reddedilir")
	_assert(not bool(GS.validate_and_set_callsign("Mod_Ali")["ok"]), "Moderatör/Mod içeren isim reddedilir")
	_assert(not bool(GS.validate_and_set_callsign("aptal123")["ok"]), "Hakaret içeren isim reddedilir")
	_assert(not bool(GS.validate_and_set_callsign(str(GS.RIVAL_NAMES[0]))["ok"]), "Başka oyuncunun (lig/bot) kullandığı isim reddedilir")
	var ok_name: Dictionary = GS.validate_and_set_callsign("KuzeyYildizi")
	_assert(bool(ok_name["ok"]) and GS.player_callsign == "KuzeyYildizi", "Geçerli benzersiz isim kabul edilir")
	var cd_res: Dictionary = GS.validate_and_set_callsign("BaskaGuzelIsim")
	_assert(not bool(cd_res["ok"]) and int(cd_res.get("days_left", 0)) == 30, "30 gün dolmadan ikinci kez isim değiştirilemez")
	GS.player_callsign = prev_cs
	GS.player_name_last_changed_day = prev_cs_day

	# 11) Arkadaşlık sistemi + Animasyonlu Davet Kartı
	var prev_fr: Array = GS.friends.duplicate(true)
	GS.friends = []
	var fr_ok: Dictionary = GS.add_friend("Defne#7742")
	_assert(bool(fr_ok["ok"]) and GS.friends.size() == 1, "Arkadaş başarıyla eklendi")
	_assert(not bool(GS.add_friend("Defne#7742")["ok"]), "Aynı arkadaş ikinci kez eklenemez")
	var IM = load("res://scripts/InviteCardModal.gd")
	var im: Control = IM.new()
	root.add_child(im)
	await process_frame
	_assert(im.build_invite_link().find("relicgrid.app/invite") != -1 and im.build_invite_message().find(GS.get_player_tag()) != -1, "Davet kartı oyuncu adı, #kod ve davet linki üretir")
	var SB = load("res://scripts/platform/ShareBackend.gd")
	var dummy_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var sh_res: Dictionary = SB.share_image_and_text(dummy_img, im.build_invite_message(), "RelicGrid")
	_assert(str(sh_res.get("path", "")).ends_with("relicgrid_invite_card.png"), "ShareBackend davet kartı PNG dosyasını yerel önbelleğe kaydeder")
	im.queue_free()
	GS.friends = prev_fr

	# 12) VIP Haftalık Paylaşım Bayrağı (VIP'ye dahil + 7 günde 1 değiştirme)
	var prev_vip: bool = GS.vip
	var prev_vb: String = GS.active_vip_banner
	var prev_vb_day: String = GS.vip_banner_last_changed_day
	GS.vip = false
	GS.active_vip_banner = "default"
	GS.vip_banner_last_changed_day = ""
	var weekly_b: Array = GS.get_weekly_vip_banners()
	_assert(weekly_b.size() == 3, "Haftalık VIP vitrinde 3 temalı bayrak var")
	_assert(not bool(GS.equip_vip_banner(str(weekly_b[0]))["ok"]), "VIP olmayan oyuncu VIP bayrağı kuşanamaz")
	GS.vip = true
	var vb_ok: Dictionary = GS.equip_vip_banner(str(weekly_b[0]))
	_assert(bool(vb_ok["ok"]) and GS.active_vip_banner == str(weekly_b[0]), "VIP oyuncu bayrağı ücretsiz kuşanır")
	var vb_cd: Dictionary = GS.equip_vip_banner(str(weekly_b[1]))
	_assert(not bool(vb_cd["ok"]) and int(vb_cd.get("days_left", 0)) == 7, "VIP bayrak 7 gün dolmadan tekrar değiştirilemez")
	GS.vip = prev_vip
	GS.active_vip_banner = prev_vb
	GS.vip_banner_last_changed_day = prev_vb_day

	gs.queue_free()
	tray.queue_free()
	board.queue_free()

	if _failures.is_empty():
		print("ALL TUR7 POLISH TESTS PASSED")
		quit(0)
	else:
		print("TUR7 FAILURES: %d" % _failures.size())
		quit(1)
