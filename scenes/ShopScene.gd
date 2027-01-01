extends "res://scripts/MenuPage.gd"
## Pazar (Market): No Ads altın kartı, Güçlendiriciler (Çekiç, Yenile, Bomba)
## ve Temalar (Zümrüt Tapınak, Obsidyen Altın, Buzul Rünü).
## Hem tam ekran sahne hem de oyun içi modal katman olarak çalışır.

signal shop_closed

const InviteCardModalScript := preload("res://scripts/InviteCardModal.gd")

const EXCHANGE_ART := preload("res://assets/art/relic_exchange.webp")
const ITEM_ART := preload("res://assets/art/market_boosters.webp")
enum Shelf { SUPPLIES, COLLECTION, OFFERS }
var _active_shelf := Shelf.SUPPLIES
var _scroll: ScrollContainer
var _shelf_offsets := [0, 0, 0]
var _price_buttons: Dictionary = {}
var is_overlay: bool = false
var _bg_rect: ColorRect
var _main_vbox: VBoxContainer


func _ready() -> void:
	_bg_rect = ColorRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_bg_rect)
	move_child(_bg_rect, 0)

	_main_vbox = $SafeMargin/MainVBox
	ThemeManager.apply_safe_area_margins($SafeMargin)
	_main_vbox.add_theme_constant_override("separation", 16)

	BillingManager.purchase_pending.connect(_show_pending_payment)
	ThemeManager.theme_changed.connect(_on_theme_changed)
	if not BillingManager.sku_details_loaded.is_connected(_on_sku_prices_loaded):
		BillingManager.sku_details_loaded.connect(_on_sku_prices_loaded)
	_rebuild_shop()


var _odds_modal: Control = null


func _page_blocked() -> bool:
	return is_overlay or is_instance_valid(_odds_modal)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _paging():
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _odds_modal != null and is_instance_valid(_odds_modal):
			AudioManager.play_sfx("ui_click")
			_odds_modal.queue_free()
			_odds_modal = null
			return
		AudioManager.play_sfx("ui_click")
		if is_overlay:
			shop_closed.emit()
			queue_free()
		elif not slide_to_page("res://scenes/MainMenu.tscn"):
			ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")


func _on_theme_changed(_tid: String) -> void:
	_rebuild_shop.call_deferred()


func _show_pending_payment(sku: String) -> void:
	var button: Button = _price_buttons.get(sku)
	if is_instance_valid(button):
		button.disabled = true
		button.text = ThemeManager.localize("Ödeme bekleniyor")


func _on_sku_prices_loaded(prices: Dictionary) -> void:
	for sku in prices:
		var button: Button = _price_buttons.get(sku)
		if is_instance_valid(button) and not BillingManager.pending_payment_skus.has(sku) and not str(prices[sku]).is_empty():
			button.text = str(prices[sku])


func _rebuild_shop() -> void:
	_price_buttons.clear()
	var td: Dictionary = ThemeManager.get_theme_data()
	_bg_rect.color = Color(0.02, 0.04, 0.03, 0.96) if is_overlay else td["bg_deep"]

	if is_instance_valid(_scroll):
		_shelf_offsets[_active_shelf] = _scroll.scroll_vertical
	for ch in _main_vbox.get_children():
		_main_vbox.remove_child(ch)
		ch.queue_free()

	# 1) ÜST BAR (Geri + PAZAR + Altın Bakiyesi)
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)

	var back_btn := ThemeManager.make_back_button(func() -> void:
		if is_overlay:
			shop_closed.emit()
			queue_free()
		elif not slide_to_page("res://scenes/MainMenu.tscn"):
			ThemeManager.change_scene_smooth("res://scenes/MainMenu.tscn")
	)
	top_bar.add_child(back_btn)

	var title_lbl := ThemeManager.make_title("PAZAR", 40, Color("#FFF1BF"), false)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_lbl)

	var coin_pill := ThemeManager.make_card_panel(true, 14, 8)
	coin_pill.custom_minimum_size = Vector2(140, 52)
	var coin_lbl := ThemeManager.make_label(str(GameState.coins), 22, "gold_light", true)
	var cp_hb := HBoxContainer.new()
	cp_hb.add_theme_constant_override("separation", 6)
	cp_hb.add_child(ThemeManager.make_icon("coin", 24, Color.WHITE))
	cp_hb.add_child(coin_lbl)
	coin_pill.add_child(cp_hb)
	top_bar.add_child(coin_pill)
	var masthead := MarginContainer.new()
	masthead.custom_minimum_size.y = 188
	for side in ["left", "right", "top", "bottom"]:
		masthead.add_theme_constant_override("margin_" + side, 16)
	masthead.draw.connect(func() -> void:
		var area := Rect2(Vector2.ZERO, masthead.size)
		var image_size := EXCHANGE_ART.get_size()
		var crop := Vector2(image_size.x, image_size.x * area.size.y / maxf(area.size.x, 1.0))
		masthead.draw_texture_rect_region(EXCHANGE_ART, area, Rect2((image_size - crop) * 0.5, crop))
		masthead.draw_rect(area.grow(-1), Color("#A78749"), false, 2)
	)
	top_bar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	masthead.add_child(top_bar)
	_main_vbox.add_child(masthead)
	var nav := HBoxContainer.new()
	_main_vbox.add_child(nav)
	var pages: Array[VBoxContainer] = []
	var tabs: Array[Button] = []


	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ThemeManager.enable_touch_scroll(scroll)

	var content_vb := VBoxContainer.new()
	content_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_vb.add_theme_constant_override("separation", 18)
	_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(content_vb)
	_main_vbox.add_child(scroll)

	var names := ["Malzemeler", "Koleksiyon", "Teklifler"]
	var icons := ["hammer", "gem", "gift"]
	for i in names.size():
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 14)
		page.visible = i == _active_shelf
		content_vb.add_child(page)
		pages.append(page)
		var tab := ThemeManager.make_button(names[i], 19, "stone", 12, icons[i])
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = 58
		nav.add_child(tab)
		tabs.append(tab)
		tab.pressed.connect(func() -> void:
			_shelf_offsets[_active_shelf] = scroll.scroll_vertical
			_active_shelf = i as Shelf
			for n in pages.size():
				pages[n].visible = n == i
				tabs[n].set_pressed_no_signal(n == i)
				tabs[n].self_modulate = Color("#E4C47F") if n == i else Color.WHITE
			scroll.set_deferred("scroll_vertical", _shelf_offsets[i])
		)
		tab.set_pressed_no_signal(i == _active_shelf)
		tab.self_modulate = Color("#E4C47F") if i == _active_shelf else Color.WHITE
	scroll.set_deferred("scroll_vertical", _shelf_offsets[_active_shelf])
	# 1b) VIP + GÜNLÜK ÇARK + HAFTALIK VIP BAYRAKLARI
	pages[Shelf.OFFERS].add_child(_make_vip_card())
	pages[Shelf.OFFERS].add_child(_make_daily_wheel_card())


	# 2) NO ADS (yalnızca reklamsız, VIP'den ucuz). VIP olan oyuncuda gizli.
	var no_ads_card := PanelContainer.new()
	no_ads_card.add_theme_stylebox_override(
		"panel",
		ThemeManager.make_card_style(ThemeManager.variant_bg("amber_solid", Color("#2D1F08")), Color("#F59E0B"), 18, 18, 16)
	)
	var na_hb := HBoxContainer.new()
	na_hb.add_theme_constant_override("separation", 14)

	var na_icon := ThemeManager.make_icon("noads", 44, "gold_light")
	na_icon.custom_minimum_size = Vector2(56, 0)
	na_hb.add_child(na_icon)

	var na_vb := VBoxContainer.new()
	na_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	na_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	na_vb.add_child(ThemeManager.make_label("NO ADS", 26, "gold_light"))
	# Eski metin "Banner reklam yok" diyordu; oyunda banner yok, kalkan şey oyun arası reklamlar.
	var na_sub := ThemeManager.make_label("Oyun arası reklamlar kalkar. Ödüllü reklamlar isteğe bağlı kalır.", 14, "text_dim")
	na_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	na_vb.add_child(na_sub)
	na_hb.add_child(na_vb)

	if GameState.no_ads:
		var badge := ThemeManager.make_button("AKTİF", 19, "emerald", 14, "check")
		badge.disabled = true
		badge.custom_minimum_size = Vector2(150, 56)
		na_hb.add_child(badge)
	else:
		var na_price: String = BillingManager.get_formatted_price(BillingManager.SKU_NO_ADS, "REKLAMSIZ AÇ")
		var buy_na := ThemeManager.make_button(na_price, 20, "amber_solid", 14, "star")
		_price_buttons[BillingManager.SKU_NO_ADS] = buy_na
		if BillingManager.pending_payment_skus.has(BillingManager.SKU_NO_ADS):
			_show_pending_payment(BillingManager.SKU_NO_ADS)
		buy_na.custom_minimum_size = Vector2(150, 56)
		buy_na.pressed.connect(func() -> void:
			buy_na.disabled = true
			BillingManager.purchase_product(BillingManager.SKU_NO_ADS, func(ok: bool) -> void:
				if ok:
					AudioManager.play_sfx("purchase")
				_rebuild_shop.call_deferred()
			)
		)
		na_hb.add_child(buy_na)

	no_ads_card.add_child(na_hb)
	if not GameState.vip:
		pages[Shelf.OFFERS].add_child(no_ads_card)

	pages[Shelf.COLLECTION].add_child(ThemeManager.make_title("Klan logoları", 24, "gold_light", false))
	var logos := HBoxContainer.new()
	for id in range(GameState.FREE_CLAN_LOGOS, GameState.CLAN_LOGO_NAMES.size()):
		var card := ThemeManager.make_card_panel(false, 8, 8)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var column := VBoxContainer.new()
		var emblem := Control.new()
		emblem.custom_minimum_size.y = 96
		var enamel: Color = [Color("#416BA2"), Color("#AA4940"), Color("#725198")][id - GameState.FREE_CLAN_LOGOS]
		emblem.draw.connect(func() -> void:
			var center := emblem.size * 0.5
			ClayArt.round_rect(emblem, Rect2(Vector2.ZERO, emblem.size), enamel.darkened(0.56), 10)
			emblem.draw_arc(center, 40, 0, TAU, 48, Color("#BAA479"), 1.6, true)
			ClayArt.shield(emblem, center, 67, enamel.lightened(0.15), id)
		)
		column.add_child(emblem)
		column.add_child(ThemeManager.make_label(GameState.CLAN_LOGO_NAMES[id], 18, "text_main", true))
		var buy := ThemeManager.make_button(str(GameState.CLAN_LOGO_PRICE), 16, "emerald", 10, "coin")
		var refresh := func() -> void:
			var owned := GameState.owns_clan_logo(id)
			buy.text = ThemeManager.localize("ALINDI") if owned else str(GameState.CLAN_LOGO_PRICE)
			buy.disabled = owned or GameState.coins < GameState.CLAN_LOGO_PRICE
			coin_lbl.text = str(GameState.coins)
		refresh.call()
		buy.tree_entered.connect(func() -> void:
			if not GameState.state_updated.is_connected(refresh):
				GameState.state_updated.connect(refresh)
		)
		buy.tree_exiting.connect(func() -> void:
			if GameState.state_updated.is_connected(refresh):
				GameState.state_updated.disconnect(refresh)
		)
		buy.pressed.connect(func() -> void:
			if GameState.buy_clan_logo(id):
				AudioManager.play_purchase()
		)
		column.add_child(buy)
		card.add_child(column)
		logos.add_child(card)
	pages[Shelf.COLLECTION].add_child(logos)
	pages[Shelf.COLLECTION].add_child(_make_weekly_vip_banners_section())

	# 2b) BAŞLANGIÇ PAKETİ (ilk günlerde, bir kez)
	if GameState.is_starter_pack_available():
		pages[Shelf.OFFERS].add_child(_make_starter_card())

	# 2c) REKLAM YOLU (izlenen reklamlarla açılan kalıcı ödüller)
	pages[Shelf.OFFERS].add_child(_make_ad_road_card())

	# 3) JOKER KARTLARI (2x2 RESİMLİ RÜN KARTLARI)
	pages[Shelf.SUPPLIES].add_child(ThemeManager.make_title("JOKER KARTLARI", 26, "gold_light", false))

	var boost_grid := GridContainer.new()
	boost_grid.columns = 2
	boost_grid.add_theme_constant_override("h_separation", 14)
	boost_grid.add_theme_constant_override("v_separation", 14)
	boost_grid.add_child(_make_booster_card("hammer", "card_hammer", "ÇEKİÇ"))
	boost_grid.add_child(_make_booster_card("rotate", "card_rotate", "DÖNDÜR"))
	boost_grid.add_child(_make_booster_card("refresh", "card_refresh", "YENİLE"))
	boost_grid.add_child(_make_booster_card("bomb", "card_bomb", "BOMBA"))
	pages[Shelf.SUPPLIES].add_child(boost_grid)

	# Ödüllü reklamla ücretsiz güçlendirici (günde sınırlı)
	var ads_left: int = AdManager.get_shop_rewarded_left()
	var free_btn := ThemeManager.make_button(
		("REKLAM İZLE · ÜCRETSİZ JOKER  (%d/%d)" % [ads_left, AdManager.DAILY_SHOP_REWARDED_LIMIT]) if ads_left > 0 else "BUGÜNLÜK BİTTİ · YARIN GEL",
		18, "emerald" if ads_left > 0 else "stone", 14, "video"
	)
	free_btn.custom_minimum_size = Vector2(0, 62)
	free_btn.disabled = ads_left <= 0
	free_btn.pressed.connect(func() -> void:
		free_btn.disabled = true
		AdManager.show_rewarded("shop_booster", func(completed: bool) -> void:
			if completed:
				AdManager.consume_shop_rewarded()
				GameState.grant_free_lowest_booster()
				AudioManager.play_purchase()
			_rebuild_shop.call_deferred()
		)
	)
	pages[Shelf.SUPPLIES].add_child(free_btn)

	# 3b) SERİ DONDURMA (altınla alınan günlük seri koruyucu)
	pages[Shelf.SUPPLIES].add_child(_make_streak_freeze_card())

	# 4) ALTIN PAKETLERİ (RESİMLİ KARTLAR)
	pages[Shelf.SUPPLIES].add_child(ThemeManager.make_title("ALTIN HAZİNESİ", 26, "gold_light", false))
	# 2x2: büyük paket de görünsün (eskiden COINS_LARGE hiç gösterilmiyordu)
	var coin_row := HBoxContainer.new()
	coin_row.add_theme_constant_override("separation", 12)
	coin_row.add_child(_make_coin_pack_card("coin_stack", "ALTIN YIĞINI", 25, true))
	coin_row.add_child(_make_coin_pack_card("coin_bag", "ALTIN KESESİ", BillingManager.COINS_SMALL, false))
	pages[Shelf.SUPPLIES].add_child(coin_row)
	var coin_row2 := HBoxContainer.new()
	coin_row2.add_theme_constant_override("separation", 12)
	coin_row2.add_child(_make_coin_pack_card("coin_chest", "HAZİNE SANDIĞI", BillingManager.COINS_MEDIUM, false))
	coin_row2.add_child(_make_coin_pack_card("coin_chest", "HAZİNE ODASI", BillingManager.COINS_LARGE, false))
	pages[Shelf.SUPPLIES].add_child(coin_row2)

	# 4b) TAŞ KAPLAMALARI (Grup 22: tamamen kozmetik, canlı 3 taş önizlemeli)
	pages[Shelf.COLLECTION].add_child(ThemeManager.make_title("TAŞ KAPLAMALARI", 26, "gold_light", false))
	var skins_vb := VBoxContainer.new()
	skins_vb.add_theme_constant_override("separation", 12)
	for sid_var in PieceLibrary.SKIN_ORDER:
		skins_vb.add_child(_make_skin_card(str(sid_var)))
	pages[Shelf.COLLECTION].add_child(skins_vb)

	# 5) TEMALAR
	pages[Shelf.COLLECTION].add_child(ThemeManager.make_title("TEMALAR", 26, "gold_light", false))

	var themes_vb := VBoxContainer.new()
	themes_vb.add_theme_constant_override("separation", 12)
	for tid_var in ThemeManager.THEME_ORDER:
		var tid: String = str(tid_var)
		themes_vb.add_child(_make_theme_card(tid))
	pages[Shelf.COLLECTION].add_child(themes_vb)

	# 6) SATIN ALIMLARI GERİ YÜKLE (Play Store zorunlu kullanıcı kontrolü)
	var restore_btn := ThemeManager.make_button("SATIN ALIMLARI GERİ YÜKLE", 16, "stone", 14, "refresh")
	restore_btn.custom_minimum_size = Vector2(0, 52)
	restore_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		BillingManager.restore_purchases()
		restore_btn.text = ThemeManager.localize("KONTROL EDİLDİ")
		restore_btn.disabled = true
	)
	pages[Shelf.OFFERS].add_child(restore_btn)


## Koyu temalarda kart/satır kontrastını artıran ortak mağaza kartı.
func _make_shop_card(gold_border: bool = false, pad_h: int = 16, pad_v: int = 12) -> PanelContainer:
	var td: Dictionary = ThemeManager.get_theme_data()
	var pc := PanelContainer.new()
	if not ThemeManager.is_light_theme():
		var bg_col: Color = td["card_bg"].lightened(0.08)
		var b_col: Color = td["border_gold"] if gold_border else td["border_stone"].lightened(0.22)
		var sb := ThemeManager.make_card_style(bg_col, b_col, 16, pad_h, pad_v)
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 5
		sb.border_color = b_col
		pc.add_theme_stylebox_override("panel", sb)
	else:
		var b_col: Color = td["border_gold"] if gold_border else td["border_stone"]
		pc.add_theme_stylebox_override("panel", ThemeManager.make_card_style(td["card_bg"], b_col, 16, pad_h, pad_v))
	return pc


func _make_booster_card(booster_id: String, _art_name: String, short_name: String) -> PanelContainer:
	var cost: int = int(GameState.BOOSTER_COSTS[booster_id])
	var owned: int = GameState.get_booster_count(booster_id)
	var can_afford: bool = (GameState.coins >= cost)

	var card := _make_shop_card(can_afford, 12, 12)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 8)

	# Üst adet rozeti (sağa hizalı)
	var head_hb := HBoxContainer.new()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_hb.add_child(spacer)
	head_hb.add_child(ThemeManager.make_label("x%d" % owned, 20, Color("#34D399") if owned > 0 else "text_dim"))
	vb.add_child(head_hb)

	var slot: int = {"hammer": 0, "rotate": 1, "refresh": 2, "bomb": 3}[booster_id]
	var illustration := TextureRect.new()
	var asset := AtlasTexture.new()
	asset.atlas = ITEM_ART
	asset.region = Rect2((slot % 2) * 384, floori(slot / 2.0) * 384, 384, 384)
	asset.filter_clip = true
	illustration.texture = asset
	illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	illustration.custom_minimum_size.y = 202
	illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var well := PanelContainer.new()
	var inset := StyleBoxFlat.new()
	inset.bg_color = [Color("#062E30"), Color("#0B1831"), Color("#270E36"), Color("#321620")][slot]
	inset.set_corner_radius_all(7)
	well.add_theme_stylebox_override("panel", inset)
	well.add_child(illustration)
	vb.add_child(well)

	# İkonun hemen altında kısa etiket
	var name_lbl := ThemeManager.make_title(short_name, 20, "gold_light", true)
	vb.add_child(name_lbl)

	var buy_btn := ThemeManager.make_button("%d" % cost, 21, "amber_solid" if can_afford else "stone", 14, "coin")
	buy_btn.custom_minimum_size = Vector2(0, 56)
	buy_btn.disabled = not can_afford
	buy_btn.pressed.connect(func() -> void:
		if GameState.buy_booster(booster_id):
			AudioManager.play_sfx("purchase")
			_rebuild_shop.call_deferred()
		else:
			AudioManager.play_sfx("cancel")
	)
	vb.add_child(buy_btn)
	card.add_child(vb)
	return card


func _make_coin_pack_card(art_name: String, title_txt: String, amount: int, is_ad_pack: bool) -> PanelContainer:
	var card := _make_shop_card(not is_ad_pack, 10, 12)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 8)

	var art_rect := TextureRect.new()
	art_rect.texture = ThemeManager.get_art(art_name)
	art_rect.custom_minimum_size = Vector2(0, 104)
	art_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(art_rect)

	vb.add_child(ThemeManager.make_label(title_txt, 15, "text_dim", true))
	vb.add_child(ThemeManager.make_title("+%d" % amount, 24, "gold_light", true))

	if is_ad_pack:
		var coin_ads_left: int = AdManager.get_shop_rewarded_left()
		var ad_btn := ThemeManager.make_button(
			("İZLE (%d)" % coin_ads_left) if coin_ads_left > 0 else "BİTTİ",
			17, "emerald" if coin_ads_left > 0 else "stone", 12, "video"
		)
		ad_btn.custom_minimum_size = Vector2(0, 50)
		ad_btn.disabled = coin_ads_left <= 0
		ad_btn.pressed.connect(func() -> void:
			ad_btn.disabled = true
			AdManager.show_rewarded("shop_coins", func(completed: bool) -> void:
				if completed:
					AdManager.consume_shop_rewarded()
					GameState.add_coins(amount, true)
					AudioManager.play_purchase()
				_rebuild_shop.call_deferred()
			)
		)
		vb.add_child(ad_btn)
	else:
		var sku: String = BillingManager.SKU_COINS_500 if amount <= BillingManager.COINS_SMALL else (BillingManager.SKU_COINS_1500 if amount <= BillingManager.COINS_MEDIUM else BillingManager.SKU_COINS_5000)
		var price_lbl: String = BillingManager.get_formatted_price(sku, "SATIN AL")
		var get_btn := ThemeManager.make_button(price_lbl, 18, "amber_solid", 12, "shop")
		_price_buttons[sku] = get_btn
		if BillingManager.pending_payment_skus.has(sku):
			_show_pending_payment(sku)
		get_btn.custom_minimum_size = Vector2(0, 50)
		get_btn.pressed.connect(func() -> void:
			get_btn.disabled = true
			BillingManager.purchase_product(sku, func(ok: bool) -> void:
				if ok:
					AudioManager.play_purchase()
				_rebuild_shop.call_deferred()
			)
		)
		vb.add_child(get_btn)

	card.add_child(vb)
	return card


func _make_skin_card(skin_id: String) -> PanelContainer:
	var s_data: Dictionary = PieceLibrary.get_skin_data(skin_id)
	var cost: int = int(s_data.get("cost", 0))
	var style_id: int = int(s_data.get("style", PieceLibrary.BLOCK_STYLE_FACETED))
	var unlocked: bool = GameState.is_skin_unlocked(skin_id)
	var equipped: bool = (GameState.active_skin == skin_id)
	var can_afford: bool = (GameState.coins >= cost)

	var card := _make_shop_card(equipped, 14, 10)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)

	# Canlı 3 taş önizlemesi (yeşim, yakut, safir)
	var preview := Control.new()
	preview.custom_minimum_size = Vector2(128, 44)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.draw.connect(func() -> void:
		var pals: Array = ["jade", "ruby", "sapphire"]
		for k in range(3):
			var r := Rect2(Vector2(float(k) * 43.0, 2.0), Vector2(40.0, 40.0))
			PieceLibrary.draw_relic_tile(preview, r, str(pals[k]), k, 1.0, 0.0, false, style_id)
	)
	hb.add_child(preview)

	var name_lbl := ThemeManager.make_label(str(s_data.get("name", skin_id)), 19, "gold_light" if equipped else "text_main")
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(name_lbl)

	if equipped:
		var eq_btn := ThemeManager.make_button("AKTİF", 17, "emerald", 14, "check")
		eq_btn.disabled = true
		eq_btn.custom_minimum_size = Vector2(138, 48)
		hb.add_child(eq_btn)
	elif unlocked:
		var use_btn := ThemeManager.make_button("KUŞAN", 18, "gold", 14, "palette")
		use_btn.custom_minimum_size = Vector2(138, 48)
		use_btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			GameState.unlock_and_equip_skin(skin_id, 0)
			_rebuild_shop.call_deferred()
		)
		hb.add_child(use_btn)
	else:
		var buy_btn := ThemeManager.make_button("%d" % cost, 19, "amber_solid" if can_afford else "stone", 14, "coin")
		buy_btn.custom_minimum_size = Vector2(138, 48)
		buy_btn.disabled = not can_afford
		buy_btn.pressed.connect(func() -> void:
			if GameState.unlock_and_equip_skin(skin_id, cost):
				AudioManager.play_sfx("purchase")
				_rebuild_shop.call_deferred()
			else:
				AudioManager.play_sfx("cancel")
		)
		hb.add_child(buy_btn)

	card.add_child(hb)
	return card


func _make_theme_card(theme_id: String) -> PanelContainer:
	var t_data: Dictionary = ThemeManager.get_theme_data(theme_id)
	var cost: int = int(t_data["cost"])
	var unlocked: bool = GameState.is_theme_unlocked(theme_id)
	var active_tid: String = ThemeManager.get_active_theme_id()
	var equipped: bool = (active_tid == theme_id) or (theme_id == "pastel_light" and (active_tid == "pastel_dark" or active_tid == "pastel_midnight"))

	var card := PanelContainer.new()
	var is_dark: bool = not ThemeManager.is_light_theme()
	var card_bg: Color = t_data["card_bg"].lightened(0.08) if is_dark else t_data["card_bg"]
	var border_col: Color = t_data["border_gold"] if equipped else (t_data["border_stone"].lightened(0.24) if is_dark else t_data["border_stone"])
	var t_sb := ThemeManager.make_card_style(card_bg, border_col, 16, 16, 12)
	if is_dark:
		t_sb.border_width_left = 2
		t_sb.border_width_top = 2
		t_sb.border_width_right = 2
		t_sb.border_color = border_col
	card.add_theme_stylebox_override("panel", t_sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)

	# Canlı renk önizleme kutusu
	var swatch := Control.new()
	swatch.custom_minimum_size = Vector2(54, 54)
	var swatch_bg: Color = t_data["bg_deep"]
	var swatch_accent: Color = t_data["accent_secondary"]
	swatch.draw.connect(func() -> void:
		swatch.draw_rect(Rect2(Vector2.ZERO, swatch.size), swatch_bg, true)
		swatch.draw_rect(Rect2(Vector2(6, 6), Vector2(42, 42)), swatch_accent, true)
		swatch.draw_rect(Rect2(Vector2.ZERO, swatch.size), Color("#F59E0B"), false, 2.0)
	)
	hb.add_child(swatch)

	var name_lbl := ThemeManager.make_label(ThemeManager.tr_upper(ThemeManager.localize(str(t_data["name"]))), 20, "gold_light" if equipped else "text_main")
	# Kart, temanın kendi rengindedir (açık modda koyu temalar koyu satır): yazı rengi o zemine göre seçilir.
	name_lbl.add_theme_color_override("font_color", Color("#FDF4E7") if card_bg.get_luminance() < 0.45 else Color("#4A2E22"))
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(name_lbl)

	if equipped:
		var eq_btn := ThemeManager.make_button("AKTİF", 17, "emerald", 14, "check")
		eq_btn.disabled = true
		eq_btn.custom_minimum_size = Vector2(146, 50)
		hb.add_child(eq_btn)
	elif unlocked:
		var use_btn := ThemeManager.make_button("KUŞAN", 18, "gold", 14, "palette")
		use_btn.custom_minimum_size = Vector2(146, 50)
		use_btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			ThemeManager.apply_theme(theme_id)
		)
		hb.add_child(use_btn)
	else:
		var can_buy: bool = (GameState.coins >= cost)
		var unlock_btn := ThemeManager.make_button("%d" % cost, 18, "amber_solid" if can_buy else "stone", 14, "coin")
		unlock_btn.disabled = not can_buy
		unlock_btn.custom_minimum_size = Vector2(146, 50)
		unlock_btn.pressed.connect(func() -> void:
			if GameState.unlock_and_equip_theme(theme_id, cost):
				AudioManager.play_sfx("purchase")
				ThemeManager.apply_theme(theme_id)
		)
		hb.add_child(unlock_btn)

	card.add_child(hb)
	return card


func _make_streak_freeze_card() -> PanelContainer:
	var owned: int = GameState.streak_freezes
	var max_f: int = GameState.MAX_STREAK_FREEZES
	var cost: int = GameState.STREAK_FREEZE_COST
	var is_full: bool = owned >= max_f
	var can_afford: bool = (not is_full) and (GameState.coins >= cost)

	var card := _make_shop_card(can_afford, 18, 14)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)

	var icon := ThemeManager.make_icon("flame", 40, Color("#60A5FA"))
	icon.custom_minimum_size = Vector2(52, 0)
	hb.add_child(icon)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	vb.add_child(ThemeManager.make_label("SERİ DONDURMA", 22, "gold_light"))
	var sub := ThemeManager.make_label(ThemeManager.localize("Günlük oyunu kaçırdığın günde serini korur (%d/%d)") % [owned, max_f], 14, "text_dim")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sub)
	hb.add_child(vb)

	if is_full:
		var full_btn := ThemeManager.make_button("DOLU", 18, "emerald", 14, "check")
		full_btn.disabled = true
		full_btn.custom_minimum_size = Vector2(146, 52)
		hb.add_child(full_btn)
	else:
		var buy_btn := ThemeManager.make_button("%d" % cost, 19, "amber_solid" if can_afford else "stone", 14, "coin")
		buy_btn.disabled = not can_afford
		buy_btn.custom_minimum_size = Vector2(146, 52)
		buy_btn.pressed.connect(func() -> void:
			if GameState.buy_streak_freeze():
				AudioManager.play_sfx("purchase")
				_rebuild_shop.call_deferred()
			else:
				AudioManager.play_sfx("cancel")
		)
		hb.add_child(buy_btn)

	card.add_child(hb)
	return card


func _make_starter_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ThemeManager.make_card_style(ThemeManager.variant_bg("emerald", Color("#0F2E22")), Color("#34D399"), 18, 18, 16))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	var icon := ThemeManager.make_icon("gift", 44, "gold_light")
	icon.custom_minimum_size = Vector2(56, 0)
	hb.add_child(icon)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(ThemeManager.make_label("BAŞLANGIÇ PAKETİ", 24, "gold_light"))
	vb.add_child(ThemeManager.make_label(ThemeManager.localize("%d Altın + 4x%d güçlendirici · %d gün kaldı") % [GameState.STARTER_PACK_COINS, GameState.STARTER_PACK_BOOSTERS, GameState.starter_pack_days_left()], 15, "text_dim"))
	hb.add_child(vb)
	var buy := ThemeManager.make_button(BillingManager.get_formatted_price(BillingManager.SKU_STARTER_PACK, "SATIN AL"), 20, "emerald", 14, "gift")
	_price_buttons[BillingManager.SKU_STARTER_PACK] = buy
	if BillingManager.pending_payment_skus.has(BillingManager.SKU_STARTER_PACK):
		_show_pending_payment(BillingManager.SKU_STARTER_PACK)
	buy.custom_minimum_size = Vector2(150, 56)
	buy.pressed.connect(func() -> void:
		buy.disabled = true
		AnalyticsManager.log_event("starter_pack_buy_tapped", {"from": "shop"})
		BillingManager.purchase_product(BillingManager.SKU_STARTER_PACK, func(ok: bool) -> void:
			if ok and GameState.starter_pack_bought:  # paketi _grant_entitlement zaten verdi
				AudioManager.play_sfx("purchase")
			_rebuild_shop.call_deferred()
		)
	)
	hb.add_child(buy)
	card.add_child(hb)
	return card


func _make_vip_card() -> PanelContainer:
	var card := PanelContainer.new()
	var vip_sb := ThemeManager.make_card_style(Color("#2A1450"), Color("#FACC15") if GameState.vip else Color("#C084FC"), 18, 18, 16)
	if GameState.vip:
		vip_sb.set_border_width_all(3)
		vip_sb.shadow_color = Color(0.98, 0.80, 0.25, 0.36)
		vip_sb.shadow_size = 16
	card.add_theme_stylebox_override("panel", vip_sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(ThemeManager.make_icon("star", 40, "gold_light"))
	var title := ThemeManager.make_label("✦ VIP ✦" if GameState.vip else "VIP", 30, "gold_light")
	title.add_theme_color_override("font_color", Color("#FDE68A"))  # koyu mor zeminde okunur altın
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	if GameState.vip:
		var active := ThemeManager.make_label("★ VIP ÜYE ★", 18, "text_main", true)
		active.add_theme_color_override("font_color", Color("#FDE047"))
		head.add_child(active)
	vb.add_child(head)
	for line in ["Oyun arası reklam yok", "Reklam Yolu'nun bütün ödülleri hemen açılır", "Her gün 1 VIP Çarkı: günlük çarktan ~4,5 kat daha büyük ödüller + VIP şovu", "Haftalık temalı VIP Paylaşım Bayrağı (7 günde 1 değiştirme)"]:
		var l := ThemeManager.make_label("✓  " + ThemeManager.localize(line), 18, "text_main")
		l.add_theme_color_override("font_color", Color("#F3E8FF"))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(l)
	if GameState.vip:
		var can_spin: bool = GameState.is_vip_wheel_available()
		var spin_btn := ThemeManager.make_button("✦ VIP ÇARKINI ÇEVİR ✦" if can_spin else "YARIN YENİ ÇEVİRME", 20, "purple" if can_spin else "stone", 14, "gift")
		spin_btn.custom_minimum_size = Vector2(0, 58)
		spin_btn.disabled = not can_spin
		spin_btn.pressed.connect(func() -> void:
			spin_btn.disabled = true
			if not AdManager.show_vip_wheel(func() -> void: _rebuild_shop.call_deferred()):
				_rebuild_shop.call_deferred()
		)
		vb.add_child(spin_btn)
		if can_spin and not JuicyEffectsManager.reduced_motion():
			spin_btn.resized.connect(func() -> void: spin_btn.pivot_offset = spin_btn.size * 0.5)
			var tw_v := spin_btn.create_tween().set_loops()
			tw_v.tween_property(spin_btn, "scale", Vector2(1.025, 1.025), 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw_v.tween_property(spin_btn, "scale", Vector2.ONE, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		var price: String = BillingManager.get_formatted_price(BillingManager.SKU_VIP, "VIP OL")
		var buy := ThemeManager.make_button(price, 22, "purple", 14, "star")
		_price_buttons[BillingManager.SKU_VIP] = buy
		if BillingManager.pending_payment_skus.has(BillingManager.SKU_VIP):
			_show_pending_payment(BillingManager.SKU_VIP)
		buy.custom_minimum_size = Vector2(0, 58)
		buy.pressed.connect(func() -> void:
			buy.disabled = true
			BillingManager.purchase_product(BillingManager.SKU_VIP, func(ok: bool) -> void:
				if ok:
					AudioManager.play_new_best()
					JuicyEffectsManager.play_record_confetti()
				_rebuild_shop.call_deferred()
			)
		)
		vb.add_child(buy)
	# VIP Çarkı parayla alınan bir ürünün parçası: oranlar satın almadan önce görülebilir.
	# Küçük, ikincil düğme: VIP OL'dan daha çok dikkat çekmesin.
	var odds_btn := ThemeManager.make_button("VIP Çarkı oranları", 14, "stone", 8)
	odds_btn.custom_minimum_size = Vector2(240, 40)
	odds_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	odds_btn.pressed.connect(func() -> void:
		if _odds_modal != null and is_instance_valid(_odds_modal):
			return
		AudioManager.play_ui_click()
		var m: Control = load("res://scripts/NoticeModal.gd").new()
		m.title_text = "VIP ÇARKI ORANLARI"
		m.body_lines = load("res://scripts/GiftWheel.gd").odds_lines(true)
		m.primary_text = "TAMAM"
		m.icon_name = "gift"
		_odds_modal = m
		m.tree_exited.connect(func() -> void:
			if _odds_modal == m:
				_odds_modal = null
		)
		add_child(m)
	)
	vb.add_child(odds_btn)
	card.add_child(vb)
	return card


func _make_daily_wheel_card() -> PanelContainer:
	var can_spin: bool = GameState.is_daily_wheel_available()
	var card := _make_shop_card(can_spin, 16, 12)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)

	var ic := ThemeManager.make_icon("gift", 36, "gold_light" if can_spin else "text_dim")
	ic.custom_minimum_size = Vector2(46, 0)
	hb.add_child(ic)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	vb.add_child(ThemeManager.make_label("GÜNLÜK ÇARK", 21, "gold_light" if can_spin else "text_main"))
	var sub := ThemeManager.make_label("Her gün 1 ücretsiz çevirme · Mütevazı ödüller", 14, "text_dim")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sub)
	hb.add_child(vb)

	var spin_btn := ThemeManager.make_button("ÇEVİR" if can_spin else "YARIN", 18, "emerald" if can_spin else "stone", 14, "gift")
	spin_btn.custom_minimum_size = Vector2(138, 50)
	spin_btn.disabled = not can_spin
	spin_btn.pressed.connect(func() -> void:
		spin_btn.disabled = true
		if not AdManager.show_daily_wheel(func() -> void: _rebuild_shop.call_deferred()):
			_rebuild_shop.call_deferred()
	)
	hb.add_child(spin_btn)

	card.add_child(hb)
	return card


func _make_weekly_vip_banners_section() -> VBoxContainer:
	var sec := VBoxContainer.new()
	sec.add_theme_constant_override("separation", 10)
	var head_hb := HBoxContainer.new()
	var h_lbl := ThemeManager.make_title("HAFTALIK VIP BAYRAKLARI", 23, "gold_light", false)
	h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_hb.add_child(h_lbl)
	var cd_days: int = GameState.days_until_vip_banner_change()
	var cd_txt: String = (ThemeManager.localize("%d gün kaldı") % cd_days) if (GameState.vip and cd_days > 0) else ThemeManager.localize("7 günde 1 · VIP'ye dahil")
	head_hb.add_child(ThemeManager.make_label(cd_txt, 14, "text_dim"))
	sec.add_child(head_hb)

	var weekly_ids: Array = GameState.get_weekly_vip_banners()
	for bid_var in weekly_ids:
		var bid: String = str(bid_var)
		var bdata: Dictionary = GameState.get_vip_banner_data(bid)
		var equipped: bool = GameState.vip and (GameState.active_vip_banner == bid)
		var card := _make_shop_card(equipped, 14, 10)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)

		var prev := Control.new()
		prev.custom_minimum_size = Vector2(96, 52)
		prev.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prev.draw.connect(func() -> void:
			InviteCardModalScript.draw_banner_preview(prev, Rect2(Vector2.ZERO, prev.size), bdata, 0.4, true)
		)
		hb.add_child(prev)

		var info_vb := VBoxContainer.new()
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		info_vb.add_theme_constant_override("separation", 2)
		info_vb.add_child(ThemeManager.make_label(str(bdata.get("name", bid)), 18, "gold_light" if equipped else "text_main"))
		info_vb.add_child(ThemeManager.make_label(str(bdata.get("theme", "")), 14, "text_dim"))
		hb.add_child(info_vb)

		if equipped:
			var eq_b := ThemeManager.make_button("AKTİF", 16, "emerald", 12, "check")
			eq_b.disabled = true
			eq_b.custom_minimum_size = Vector2(130, 48)
			hb.add_child(eq_b)
		elif GameState.vip:
			var can_chg: bool = GameState.can_change_vip_banner()
			var use_b := ThemeManager.make_button("KUŞAN" if can_chg else (ThemeManager.localize("%d GÜN") % cd_days), 16, "purple" if can_chg else "stone", 12, "star")
			use_b.disabled = not can_chg
			use_b.custom_minimum_size = Vector2(130, 48)
			use_b.pressed.connect(func() -> void:
				var res: Dictionary = GameState.equip_vip_banner(bid)
				if bool(res.get("ok", false)):
					AudioManager.play_new_best()
					JuicyEffectsManager.play_record_confetti()
					_rebuild_shop.call_deferred()
				else:
					AudioManager.play_invalid()
			)
			hb.add_child(use_b)
		else:
			var lock_b := ThemeManager.make_button("VIP", 16, "stone", 12, "star")
			lock_b.disabled = true
			lock_b.custom_minimum_size = Vector2(130, 48)
			hb.add_child(lock_b)

		card.add_child(hb)
		sec.add_child(card)
	return sec


func _make_ad_road_card() -> PanelContainer:
	var card := _make_shop_card(false, 18, 14)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(ThemeManager.make_icon("star", 28, "gold_light"))
	var t := ThemeManager.make_label("REKLAM YOLU", 22, "gold_light")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(ThemeManager.make_label(ThemeManager.localize("%d reklam") % AdManager.get_ads_total(), 18, "text_dim"))
	vb.add_child(head)

	var nxt: Dictionary = AdManager.get_next_milestone()
	if nxt.is_empty():
		vb.add_child(ThemeManager.make_label("Tüm kalıcı ödüller açıldı. Teşekkürler!", 16, "text_main"))
	else:
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 16)
		bar.max_value = float(int(nxt["ads"]))
		bar.value = float(AdManager.get_ads_total())
		vb.add_child(bar)
		vb.add_child(ThemeManager.make_label(ThemeManager.localize("Sıradaki (%d): %s") % [int(nxt["ads"]), ThemeManager.localize(str(nxt["text"]))], 16, "text_main"))
	var bonus: int = AdManager.get_coin_bonus_pct()
	var got: Array = AdManager.get_unlocked_milestones()
	if not got.is_empty():
		# Altın bonusu tek satırda toplam olarak gösterilir (eskiden "+%5, +%5 (toplam %10)" diye tekrar ediyordu)
		var names: Array = []
		if bonus > 0:
			names.append(ThemeManager.localize("Oyunda kazanılan altına +%d%%") % bonus)
		for m in got:
			if str(m["type"]) == "daily_booster":
				names.append(ThemeManager.localize(str(m["text"])))
		if not names.is_empty():
			var l := ThemeManager.make_label(ThemeManager.localize("Açık: ") + ", ".join(names), 14, "text_dim")
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vb.add_child(l)
	vb.add_child(ThemeManager.make_label("İzlediğin bütün reklamlar sayılır.", 13, "text_dim"))
	card.add_child(vb)
	return card
