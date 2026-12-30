extends SceneTree
## Grup 19 (UMP/KVKK onayı, AdMob sözleşmesi, Play Billing kalıcılık/güvenlik, yasal dosyalar) testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_yayin_19.gd

const SdkConfig := preload("res://scripts/platform/SdkConfig.gd")
const UmpConsentBackend := preload("res://scripts/platform/UmpConsentBackend.gd")
const AdMobBackendScript := preload("res://scripts/platform/AdMobBackend.gd")
const PlayBillingBackend := preload("res://scripts/platform/PlayBillingBackend.gd")

var _failures: Array[String] = []


class MockUmpPlugin extends Object:
	signal consent_info_updated(form_required: bool, can_request_ads: bool)
	signal consent_form_dismissed(can_request_personalized: bool)
	signal consent_error(code: int, msg: String)
	var update_called: int = 0
	var show_form_called: int = 0
	var auto_form_required: bool = true
	var auto_grant: bool = true

	func request_consent_info_update() -> void:
		update_called += 1
		consent_info_updated.emit(auto_form_required, auto_grant)

	func load_and_show_consent_form() -> void:
		show_form_called += 1
		consent_form_dismissed.emit(auto_grant)


class MockAdMobPlugin extends Object:
	signal on_rewarded_ad_earned_reward(type: String, amount: int)
	signal on_rewarded_ad_closed()
	signal on_rewarded_ad_failed_to_load(code: int)
	signal on_rewarded_interstitial_earned_reward(type: String, amount: int)
	signal on_rewarded_interstitial_closed()
	signal on_rewarded_interstitial_failed_to_load(code: int)

	var last_unit_id: String = ""
	var last_npa: bool = true
	var show_rewarded_calls: int = 0
	var show_ri_calls: int = 0
	var mode: String = "complete" # "complete" | "early_close" | "fail" | "hang" | "double_signal"

	func set_non_personalized_ads(npa: bool) -> void:
		last_npa = npa

	func show_rewarded(unit_id: String, npa: bool) -> void:
		show_rewarded_calls += 1
		last_unit_id = unit_id
		last_npa = npa
		if mode == "complete":
			on_rewarded_ad_earned_reward.emit("coins", 1)
			on_rewarded_ad_closed.emit()
		elif mode == "early_close":
			on_rewarded_ad_closed.emit()
		elif mode == "fail":
			on_rewarded_ad_failed_to_load.emit(3)
		elif mode == "double_signal":
			on_rewarded_ad_earned_reward.emit("coins", 1)
			on_rewarded_ad_closed.emit()
			on_rewarded_ad_closed.emit()
			on_rewarded_ad_failed_to_load.emit(1)

	func show_rewarded_interstitial(unit_id: String, npa: bool) -> void:
		show_ri_calls += 1
		last_unit_id = unit_id
		last_npa = npa
		if mode == "complete":
			on_rewarded_interstitial_earned_reward.emit("gift", 1)
			on_rewarded_interstitial_closed.emit()
		elif mode == "fail":
			on_rewarded_interstitial_failed_to_load.emit(2)


class MockBillingPlugin extends Object:
	signal connected()
	signal disconnected()
	signal purchases_updated(purchases: Array)
	signal purchase_error(code: int, msg: String)
	signal sku_details_query_completed(details: Array)

	var consumed_tokens: Array[String] = []
	var acknowledged_tokens: Array[String] = []
	var purchased_skus: Array[String] = []
	var query_purchases_calls: int = 0

	func startConnection() -> void:
		connected.emit()

	func querySkuDetails(_skus: Array, _t: String) -> void:
		pass

	func queryPurchases(_t: String) -> void:
		query_purchases_calls += 1

	func purchase(sku: String) -> void:
		purchased_skus.append(sku)

	func consumePurchase(token: String) -> void:
		consumed_tokens.append(token)

	func acknowledgePurchase(token: String) -> void:
		acknowledged_tokens.append(token)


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
	var gs := root.get_node_or_null("/root/GameState")
	var bp := root.get_node_or_null("/root/BattlePass")
	var am := root.get_node_or_null("/root/AnalyticsManager")
	var adm := root.get_node_or_null("/root/AdManager")
	var bm := root.get_node_or_null("/root/BillingManager")
	_assert(gs != null and bp != null and am != null and adm != null and bm != null, "Tüm gerekli autoloadlar yüklü")
	if gs == null or bp == null or am == null or adm == null or bm == null:
		quit(1)
		return

	# =========================================================================
	# 19.1 ONAY (UMP + KVKK)
	# =========================================================================
	am.clear_telemetry_data(true)
	_assert(not am.can_request_personalized_ads(), "Onay verilmeden kişiselleştirilmiş reklam kapalı")

	var mock_ump := MockUmpPlugin.new()
	var ump := UmpConsentBackend.new()
	ump.set_plugin_for_test(mock_ump)
	am._ump_backend = ump

	var kvkk_ui_opened: int = 0
	var flow_results: Array = []
	am.request_consent_flow(
		func() -> void: kvkk_ui_opened += 1,
		func(g: bool) -> void: flow_results.append(g)
	)
	_assert(mock_ump.update_called == 1 and mock_ump.show_form_called == 1, "AB/İngiltere için UMP formu çağrıldı")
	_assert(kvkk_ui_opened == 0, "UMP karar verince KVKK penceresi ikinci kez açılmadı")
	_assert(flow_results == [true], "UMP onayı flow callback'ine true döndü")
	_assert(am.has_consent_decision and am.consent_granted and am.consent_source == "ump", "AnalyticsManager UMP onayını kaydetti")
	_assert(am.can_request_personalized_ads(), "Onay sonrası kişiselleştirilmiş reklam açıldı")

	# Kullanıcı zaten onayladıysa tekrar sormamalı
	am.request_consent_flow(
		func() -> void: kvkk_ui_opened += 1,
		func(g: bool) -> void: flow_results.append(g)
	)
	_assert(mock_ump.update_called == 1 and kvkk_ui_opened == 0, "Aynı kullanıcıya ikinci kez onay sorulmadı")

	# Onay reddedilince kişiselleştirme kapalı kalmalı
	am.set_consent(false, "kvkk")
	_assert(not am.can_request_personalized_ads(), "Onay reddedilince kişiselleştirilmiş reklam kapalı")

	# =========================================================================
	# 19.2 ADMOB BACKEND SÖZLEŞMESİ & REWARDED INTERSTITIAL
	# =========================================================================
	_assert(SdkConfig.get_rewarded_unit_id(true) == SdkConfig.TEST_ADMOB_REWARDED_ID, "Debug'da Google Rewarded test ID kullanılır")
	_assert(SdkConfig.get_rewarded_interstitial_unit_id(true) == SdkConfig.TEST_ADMOB_REWARDED_INTERSTITIAL_ID, "Debug'da Google Rewarded Interstitial test ID kullanılır")

	var mock_ad := MockAdMobPlugin.new()
	var backend := AdMobBackendScript.new()
	root.add_child(backend)
	backend.set_plugin_for_test(mock_ad)
	backend.set_personalized_ads(false)

	# Başarılı ödüllü reklam -> on_done(true) tam 1 kez
	mock_ad.mode = "complete"
	var res_ok: Array = []
	backend.show_rewarded(func(c: bool) -> void: res_ok.append(c))
	_assert(res_ok == [true], "AdMob rewarded başarıda on_done(true) tam 1 kez çağrıldı")
	_assert(mock_ad.last_npa == true, "Onay yokken NPA=true gönderildi")

	# Erken kapatma -> on_done(false) tam 1 kez
	mock_ad.mode = "early_close"
	var res_early: Array = []
	backend.show_rewarded(func(c: bool) -> void: res_early.append(c))
	_assert(res_early == [false], "AdMob erken kapatmada on_done(false) tam 1 kez çağrıldı")

	# Yüklenemedi -> on_done(false) tam 1 kez
	mock_ad.mode = "fail"
	var res_fail: Array = []
	backend.show_rewarded(func(c: bool) -> void: res_fail.append(c))
	_assert(res_fail == [false], "AdMob yükleme hatasında on_done(false) tam 1 kez çağrıldı")

	# Çift sinyal koruması -> on_done tam 1 kez
	mock_ad.mode = "double_signal"
	var res_dup: Array = []
	backend.show_rewarded(func(c: bool) -> void: res_dup.append(c))
	_assert(res_dup.size() == 1 and res_dup[0] == true, "Çift/karma SDK sinyalinde on_done yalnızca 1 kez çağrıldı")

	# Reklam etkinliği uygulamayı duraklatsa da ödül ve kapanış sinyalleri geçerli kalır.
	mock_ad.mode = "hang"
	var res_pause: Array = []
	backend.show_rewarded(func(c: bool) -> void: res_pause.append(c))
	var prior_backend = adm._admob_backend
	adm._admob_backend = backend
	adm.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	adm._admob_backend = prior_backend
	backend._on_reward_earned()
	backend._on_ad_closed()
	_assert(res_pause == [true], "Duraklama sonrası kazanılan reklam ödülü bir kez teslim edildi")

	# Zaman aşımı -> on_done(false) tam 1 kez
	mock_ad.mode = "hang"
	backend._timeout_seconds = 0.05
	var res_to: Array = []
	backend.show_rewarded(func(c: bool) -> void: res_to.append(c))
	await create_timer(0.12).timeout
	_assert(res_to == [false], "AdMob zaman aşımında on_done(false) tam 1 kez çağrıldı")

	# Hediyeli reklam -> Rewarded Interstitial birimi kullanılır
	mock_ad.mode = "complete"
	var res_ri: Array = []
	backend.show_rewarded_interstitial(func(c: bool) -> void: res_ri.append(c))
	_assert(res_ri == [true] and mock_ad.show_ri_calls == 1, "Hediyeli reklam Rewarded Interstitial biriminden çalıştı")
	_assert(mock_ad.last_unit_id == SdkConfig.TEST_ADMOB_REWARDED_INTERSTITIAL_ID, "Rewarded Interstitial birim kimliği doğru")
	backend.queue_free()

	# =========================================================================
	# 19.3 PLAY BILLING: KALICI JETON, PREMIUM KORUMA, GERİ YÜKLEME, RELEASE GÜVENLİĞİ
	# =========================================================================
	# A) Release derlemede SDK yokken bedava satın alma KESİNLİKLE KAPALI!
	gs.no_ads = false
	var coins_before_rel: int = gs.coins
	bm._backend = PlayBillingBackend.new()
	bm._billing = null
	bm._connected = false
	bm._force_release_mode_for_test = true
	var rel_results: Array = []
	bm.purchase_product(bm.SKU_NO_ADS, func(ok: bool) -> void: rel_results.append(ok))
	bm.purchase_product(bm.SKU_COINS_500, func(ok: bool) -> void: rel_results.append(ok))
	_assert(rel_results == [false, false], "Release derlemede SDK yokken satın alma reddedildi")
	_assert(not gs.no_ads and gs.coins == coins_before_rel, "Release derlemede bedava ürün/altın verilmedi")
	bm._force_release_mode_for_test = false

	# B) Mock Play Billing bağlantısı: fiyatlar, kalıcı jeton, consume, acknowledge
	var mock_bill := MockBillingPlugin.new()
	bm._backend.set_plugin_for_test(mock_bill, true)
	bm._billing = mock_bill
	bm._connected = true
	bm._connect_plugin_signals(mock_bill)
	_assert(str(bm._backend.TOKENS_SAVE_PATH).begins_with("user://_test/"), "Satın alma jetonları testte gerçek kayda değil user://_test/ altına yazılıyor")

	# Mağaza fiyatları
	mock_bill.sku_details_query_completed.emit([
		{"sku": bm.SKU_STARTER_PACK, "price": "₺49,99"},
		{"sku": bm.SKU_NO_ADS, "price": "₺129,99"}
	])
	_assert(bm.get_formatted_price(bm.SKU_NO_ADS, "AL") == "₺129,99", "get_formatted_price mağaza fiyatını döndürdü")

	# Altın paketi alımı -> consume + kalıcı jeton kaydı
	var coins_start: int = gs.coins
	mock_bill.purchases_updated.emit([{"sku": bm.SKU_COINS_500, "purchase_token": "tok_coins_1", "purchase_state": 2}])
	_assert(gs.coins == coins_start and bm.pending_payment_skus.has(bm.SKU_COINS_500), "Bekleyen ödeme ödül verilmeden ayrı gösterildi")
	mock_bill.purchases_updated.emit([
		{"sku": bm.SKU_COINS_500, "purchase_token": "tok_coins_1", "purchase_state": 1, "is_acknowledged": false}
	])
	_assert(gs.coins == coins_start + bm.COINS_SMALL, "Altın paketi doğru miktarda (COINS_SMALL) verildi")
	_assert(mock_bill.consumed_tokens.has("tok_coins_1"), "Tüketilebilir ürün consumePurchase ile tüketildi")

	# Uygulama yeniden açılış simülasyonu: bellek temizlenir, jeton diskten okunur -> çift kredi YOK
	bm._processed_tokens.clear()
	bm._backend.load_tokens()
	mock_bill.purchases_updated.emit([
		{"sku": bm.SKU_COINS_500, "purchase_token": "tok_coins_1", "purchase_state": 1, "is_acknowledged": false}
	])
	_assert(gs.coins == coins_start + bm.COINS_SMALL, "Yeniden açılışta aynı purchase_token ikinci kez altın vermedi")

	# Ödül yazıldıktan sonra Play bildirimi yarıda kalırsa kayıt tek başına yeterlidir.
	bm._processed_tokens.clear()
	bm._backend._processed_tokens.clear()
	gs.load_save()
	mock_bill.purchases_updated.emit([{"sku": bm.SKU_COINS_500, "purchase_token": "tok_coins_1", "purchase_state": 1}])
	_assert(gs.coins == coins_start + bm.COINS_SMALL, "Makbuz kaydı yeniden teslimde ikinci ödemeyi engelledi")

	# Premium zaten açıkken gelen alım consume EDİLMEMELİ ve reddedilmeli
	bp.premium = true
	var prem_cb: Array = []
	bm.purchase_product(bm.SKU_PREMIUM_PASS, func(ok: bool) -> void: prem_cb.append(ok))
	_assert(prem_cb == [false] and not mock_bill.purchased_skus.has(bm.SKU_PREMIUM_PASS), "Premium zaten açıkken yeni satın alma başlatılmadı")
	mock_bill.purchases_updated.emit([
		{"sku": bm.SKU_PREMIUM_PASS, "purchase_token": "tok_prem_dup", "purchase_state": 1, "is_acknowledged": false}
	])
	_assert(not mock_bill.consumed_tokens.has("tok_prem_dup"), "Premium zaten açıkken gelen alım boşa consume edilmedi")

	# Kalıcı ürün (NO ADS) acknowledge doğrulaması
	gs.no_ads = false
	mock_bill.purchases_updated.emit([
		{"sku": bm.SKU_NO_ADS, "purchase_token": "tok_noads_1", "purchase_state": 1, "is_acknowledged": false}
	])
	_assert(gs.no_ads == true, "NO ADS teslim edildi")
	_assert(mock_bill.acknowledged_tokens.has("tok_noads_1"), "Kalıcı ürün (NO ADS) acknowledgePurchase ile onaylandı")

	# Başlangıç Paketi geri yükleme: altın ikinci kez verilmemeli!
	gs.starter_pack_bought = false
	var coins_before_sp: int = gs.coins
	mock_bill.purchases_updated.emit([
		{"sku": bm.SKU_STARTER_PACK, "purchase_token": "tok_starter_1", "purchase_state": 1, "is_acknowledged": false}
	])
	_assert(gs.starter_pack_bought == true, "Başlangıç paketi açıldı")
	_assert(gs.coins == coins_before_sp + gs.STARTER_PACK_COINS, "Başlangıç paketi altını ilk seferde verildi")
	_assert(mock_bill.acknowledged_tokens.has("tok_starter_1"), "Başlangıç paketi acknowledge edildi")

	# Farklı cihazda geri yükleme senaryosu (token listede olmasa bile starter_pack_bought true iken ikinci kez altın YOK)
	bm._processed_tokens.clear()
	mock_bill.purchases_updated.emit([
		{"sku": bm.SKU_STARTER_PACK, "purchase_token": "tok_starter_restore_2", "purchase_state": 1, "is_acknowledged": true}
	])
	_assert(gs.coins == coins_before_sp + gs.STARTER_PACK_COINS, "Başlangıç paketi geri yüklemede ikinci kez altın vermedi")

	# =========================================================================
	# 19.4 YASAL DOSYALAR
	# =========================================================================
	_assert(FileAccess.file_exists("res://GIZLILIK_POLITIKASI.md"), "GIZLILIK_POLITIKASI.md mevcut")
	var gp_txt: String = FileAccess.get_file_as_string("res://GIZLILIK_POLITIKASI.md")
	_assert(gp_txt.find("UMP") >= 0 and gp_txt.find("AdMob") >= 0 and gp_txt.find("KVKK") >= 0, "Gizlilik politikası UMP, AdMob ve KVKK bilgilerini içeriyor")
	_assert(FileAccess.file_exists("res://store/veri_guvenligi.md"), "store/veri_guvenligi.md mevcut")
	_assert(FileAccess.file_exists("res://config/sdk_config.json"), "config/sdk_config.json mevcut")

	if _failures.is_empty():
		print("=== ALL GROUP 19 TESTS PASSED ===")
		quit(0)
	else:
		print("=== GROUP 19 TESTS FAILED (%d) ===" % _failures.size())
		for f in _failures:
			print("  - ", f)
		quit(1)
