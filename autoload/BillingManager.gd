extends Node
const PlayBillingBackend := preload("res://scripts/platform/PlayBillingBackend.gd")
## Google Play Billing (Uygulama İçi Satın Alma) Adaptörü.
## Android üzerinde GodotGooglePlayBilling eklentisi varsa gerçek faturalandırmayı kullanır;
## geliştirme / debug sürümlerinde test amaçlı yerel akışı güvenle çalıştırır.
## Release derlemede sahte/bedava satın alma KESİNLİKLE kapalıdır.

signal purchase_completed(sku: String, success: bool)
signal purchase_pending(sku: String)
var pending_payment_skus: Dictionary = {}

signal sku_details_loaded(prices: Dictionary)

const SKU_NO_ADS: String = "relicgrid_no_ads"
## VIP (tek seferlik, tüketilmez): reklamsız + Reklam Yolu ödüllerinin hepsi + günde 1 VIP Çarkı.
## Play Console'da aynı kimlikle açılmalı. Fiyat mağazadan okunur.
const SKU_VIP: String = "relicgrid_vip"
const SKU_PREMIUM_PASS: String = "relicgrid_premium_pass"
## Altın paketlerinin içeriği (SKU adları eski kalır). Büyük paket daha avantajlı:
## günlük ortalama kazanç ~300-400 altın; küçük paket ~3, orta ~11, büyük ~34 günlük kazanç (Grup 15.4 onayı).
const COINS_SMALL: int = 1200
const COINS_MEDIUM: int = 4000
const COINS_LARGE: int = 12000
const SKU_COINS_500: String = "relicgrid_coins_500"
const SKU_COINS_1500: String = "relicgrid_coins_1500"
const SKU_COINS_5000: String = "relicgrid_coins_5000"
## Başlangıç paketi (tek seferlik, tüketilmez). Play Console'da aynı kimlikle açılmalı.
const SKU_STARTER_PACK: String = "relicgrid_starter_pack"
## Mağazada gösterilecek fiyat. Gerçek fiyat Play Console'dan gelir; bağlanınca ondan okunmalı.

## Sezonluk Premium Pass (28 günlük) tüketilebilir olmalı ki sonraki sezonda tekrar alınabilsin.
const VALID_SKUS: Array[String] = [
	SKU_NO_ADS,
	SKU_VIP,
	SKU_PREMIUM_PASS,
	SKU_COINS_500,
	SKU_COINS_1500,
	SKU_COINS_5000,
	SKU_STARTER_PACK
]

const CONSUMABLE_SKUS: Array[String] = [
	SKU_PREMIUM_PASS,
	SKU_COINS_500,
	SKU_COINS_1500,
	SKU_COINS_5000
]

var _backend: RefCounted = null
var _billing: Object = null
var _connected: bool = false
var _pending_callbacks: Dictionary = {} # sku -> Callable
var _sku_prices: Dictionary = {} # sku -> formatted localized price
var _processed_tokens: Dictionary = {} # purchase_token -> true (bellek + kalıcı depo)
var _force_release_mode_for_test: bool = false


func _ready() -> void:
	_backend = PlayBillingBackend.new()
	_billing = _backend.get_plugin()
	if _billing != null:
		_connect_plugin_signals(_billing)
		_backend.start_connection()


func _connect_plugin_signals(plugin: Object) -> void:
	if plugin.has_signal("connected") and not plugin.is_connected("connected", _on_billing_connected):
		plugin.connect("connected", _on_billing_connected)
	if plugin.has_signal("disconnected") and not plugin.is_connected("disconnected", _on_billing_disconnected):
		plugin.connect("disconnected", _on_billing_disconnected)
	if plugin.has_signal("purchases_updated") and not plugin.is_connected("purchases_updated", _on_purchases_updated):
		plugin.connect("purchases_updated", _on_purchases_updated)
	if plugin.has_signal("purchase_error") and not plugin.is_connected("purchase_error", _on_purchase_error):
		plugin.connect("purchase_error", _on_purchase_error)
	if plugin.has_signal("sku_details_query_completed") and not plugin.is_connected("sku_details_query_completed", _on_sku_details_query_completed):
		plugin.connect("sku_details_query_completed", _on_sku_details_query_completed)


func is_live_billing_available() -> bool:
	if _backend != null and _backend.is_available():
		return true
	return _billing != null and _connected


func _allow_debug_purchase() -> bool:
	return OS.is_debug_build() and not _force_release_mode_for_test


func get_formatted_price(sku: String, fallback: String = "AL") -> String:
	var p: String = str(_sku_prices.get(sku, ""))
	return p if p != "" else fallback


func purchase_product(sku: String, on_done: Callable) -> void:
	# Bilinmeyen / sahte SKU enjeksiyonunu reddet
	if not VALID_SKUS.has(sku):
		purchase_completed.emit(sku, false)
		if on_done.is_valid():
			on_done.call(false)
		return
	# Premium sezon kartı zaten açıksa tekrar satma / boşa tüketme
	if sku == SKU_PREMIUM_PASS and BattlePass.premium:
		purchase_completed.emit(sku, false)
		if on_done.is_valid():
			on_done.call(false)
		return
	# Kalıcı ürünler zaten sahiplenildiyse tekrar satma
	if (sku == SKU_NO_ADS and GameState.no_ads) or (sku == SKU_VIP and GameState.vip):
		purchase_completed.emit(sku, false)
		if on_done.is_valid():
			on_done.call(false)
		return
	if sku == SKU_STARTER_PACK and GameState.starter_pack_bought:
		purchase_completed.emit(sku, false)
		if on_done.is_valid():
			on_done.call(false)
		return

	if is_live_billing_available():
		_pending_callbacks[sku] = on_done
		_backend.purchase(sku)
		return

	# Yalnızca geliştirme (debug) derlemelerinde yerel test akışına izin ver;
	# yayın (release) sürümünde Play Billing bağlı değilse ücretsiz açılmasın!
	if _allow_debug_purchase():
		_grant_entitlement(sku)
		_finish_callback(sku, true)
		if on_done.is_valid():
			on_done.call(true)
	else:
		purchase_completed.emit(sku, false)
		if on_done.is_valid():
			on_done.call(false)


func restore_purchases() -> void:
	if is_live_billing_available():
		_backend.query_purchases("inapp")


func _on_billing_connected() -> void:
	_connected = true
	if _backend != null:
		_backend.set_connected(true)
		_backend.query_sku_details(
			[SKU_VIP, SKU_NO_ADS, SKU_PREMIUM_PASS, SKU_COINS_500, SKU_COINS_1500, SKU_COINS_5000, SKU_STARTER_PACK],
			"inapp"
		)
	restore_purchases()


func _on_billing_disconnected() -> void:
	_connected = false
	if _backend != null:
		_backend.set_connected(false)


func _on_purchases_updated(purchases: Array) -> void:
	for p in purchases:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var sku: String = str(p.get("sku", ""))
		var token: String = str(p.get("purchase_token", ""))
		var state: int = int(p.get("purchase_state", 0))
		if state == 2:
			if VALID_SKUS.has(sku):
				pending_payment_skus[sku] = true
				purchase_pending.emit(sku)
			continue
		if state != 1: # PURCHASED
			continue
		# Güvenlik: geçersiz SKU veya boş purchase_token ile ücretsiz kredi açılmasını engelle
		if not VALID_SKUS.has(sku) or token == "":
			push_warning("BillingManager: geçersiz SKU veya boş jeton reddedildi (%s)" % sku)
			_finish_callback(sku, false)
			continue
		pending_payment_skus.erase(sku)
		# Kalıcı jeton kontrolü: uygulama yeniden açılınca aynı alım iki kez işlenmez.
		var already_processed: bool = (token != "" and (_processed_tokens.has(token) or (_backend != null and _backend.has_processed_token(token))))
		if already_processed:
			# Tüketilebilir ürün verildi ama consume eksik kaldıysa (ağ koptu, uygulama kapandı) yeniden tüket;
			# yoksa Play "zaten sahip" der ve oyuncu o paketi bir daha alamaz. Ödül ikinci kez verilmez.
			if CONSUMABLE_SKUS.has(sku) and _backend != null:
				_backend.consume_purchase(token)
			# Kalıcı ürünlerde (NO ADS, başlangıç paketi) onaylama eksik kaldıysa tamamla ama ödülü ikinci kez verme.
			if not CONSUMABLE_SKUS.has(sku) and not bool(p.get("is_acknowledged", false)) and _backend != null:
				_backend.acknowledge_purchase(token)
			continue
		# Premium zaten açıkken gelen bir alımı boşa consume etme!
		var is_pass := sku == SKU_PREMIUM_PASS
		var receipts := BattlePass.purchase_receipts if is_pass else GameState.purchase_receipts
		var receipt := token.sha256_text()
		if is_pass and BattlePass.premium and not receipts.has(receipt):
			push_warning("BillingManager: Premium zaten açık, alım consume edilmedi: " + token)
			_finish_callback(sku, false)
			continue
		# Ödül ve makbuz aynı kayıt dosyasına yazılır. Kesintide Play aynı işlemi yeniden bildirir.
		if not receipts.has(receipt):
			_grant_entitlement_inner(sku)
			receipts[receipt] = true
		if is_pass:
			BattlePass._save_now()
			if not BattlePass.last_save_ok:
				continue
		else:
			GameState.save_game_now()
			if not GameState.last_save_ok:
				continue
		if token != "":
			_processed_tokens[token] = true
			if _backend != null:
				_backend.mark_token_processed(token)
		if CONSUMABLE_SKUS.has(sku):
			if _backend != null:
				_backend.consume_purchase(token)
		elif not bool(p.get("is_acknowledged", false)):
			if _backend != null:
				_backend.acknowledge_purchase(token)
		_upload_purchase_progress()
		_finish_callback(sku, true)


func _on_purchase_error(_code: int, _msg: String) -> void:
	for sku in _pending_callbacks.keys():
		pending_payment_skus.erase(sku)
		_finish_callback(str(sku), false)


func _on_sku_details_query_completed(details: Array) -> void:
	for item in details:
		if typeof(item) == TYPE_DICTIONARY:
			var sku: String = str(item.get("sku", ""))
			var price: String = str(item.get("price", ""))
			if sku != "" and price != "":
				_sku_prices[sku] = price
	sku_details_loaded.emit(_sku_prices)


func _grant_entitlement(sku: String) -> void:
	_grant_entitlement_inner(sku)
	GameState.save_game_now()
	BattlePass._save_now()
	_upload_purchase_progress()


func _upload_purchase_progress() -> void:
	var cam: Node = get_node_or_null("/root/CloudAccountManager")
	if cam != null and bool(cam.get("is_signed_in")) and not bool(cam.get("is_busy")):
		cam.call("upload_progress_now")


func _grant_entitlement_inner(sku: String) -> void:
	match sku:
		SKU_NO_ADS:
			GameState.purchase_no_ads()
		SKU_VIP:
			GameState.purchase_vip()
		SKU_PREMIUM_PASS:
			BattlePass.purchase_premium()
		SKU_COINS_500:
			GameState.add_coins(COINS_SMALL, true, false)
		SKU_COINS_1500:
			GameState.add_coins(COINS_MEDIUM, true, false)
		SKU_COINS_5000:
			GameState.add_coins(COINS_LARGE, true, false)
		SKU_STARTER_PACK:
			GameState.grant_starter_pack()


func _finish_callback(sku: String, ok: bool) -> void:
	purchase_completed.emit(sku, ok)
	if ok:
		AnalyticsManager.log_event("purchase_completed", {"sku": sku})
	if _pending_callbacks.has(sku):
		var cb: Callable = _pending_callbacks[sku]
		_pending_callbacks.erase(sku)
		if cb.is_valid():
			cb.call(ok)
