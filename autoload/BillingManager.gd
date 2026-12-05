extends Node
## Google Play Billing (Uygulama İçi Satın Alma) Adaptörü.
## Android üzerinde GodotGooglePlayBilling eklentisi varsa gerçek faturalandırmayı kullanır;
## geliştirme / debug sürümlerinde test amaçlı yerel akışı güvenle çalıştırır.

signal purchase_completed(sku: String, success: bool)
signal sku_details_loaded(prices: Dictionary)

const SKU_NO_ADS: String = "relicgrid_no_ads"
const SKU_PREMIUM_PASS: String = "relicgrid_premium_pass"
## Altın paketlerinin içeriği (SKU adları eski kalır). Büyük paket daha avantajlı:
## günlük ortalama kazanç ~300-400 altın; küçük paket ~2, orta ~6, büyük ~18 günlük kazanç.
const COINS_SMALL: int = 800
const COINS_MEDIUM: int = 2500
const COINS_LARGE: int = 7000
const SKU_COINS_500: String = "relicgrid_coins_500"
const SKU_COINS_1500: String = "relicgrid_coins_1500"
const SKU_COINS_5000: String = "relicgrid_coins_5000"
## Başlangıç paketi (tek seferlik, tüketilmez). Play Console'da aynı kimlikle açılmalı.
const SKU_STARTER_PACK: String = "relicgrid_starter_pack"
## Mağazada gösterilecek fiyat. Gerçek fiyat Play Console'dan gelir; bağlanınca ondan okunmalı.
const STARTER_PACK_PRICE_LABEL: String = "₺49,99"

## Sezonluk Premium Pass (28 günlük) tüketilebilir olmalı ki sonraki sezonda tekrar alınabilsin.
const CONSUMABLE_SKUS: Array[String] = [
	SKU_PREMIUM_PASS,
	SKU_COINS_500,
	SKU_COINS_1500,
	SKU_COINS_5000
]

var _billing: Object = null
var _connected: bool = false
var _pending_callbacks: Dictionary = {} # sku -> Callable
var _sku_prices: Dictionary = {} # sku -> formatted localized price
var _processed_tokens: Dictionary = {} # purchase_token -> true (çift kredi koruması)


func _ready() -> void:
	if Engine.has_singleton("GodotGooglePlayBilling"):
		_billing = Engine.get_singleton("GodotGooglePlayBilling")
		if _billing != null:
			_billing.connect("connected", _on_billing_connected)
			_billing.connect("disconnected", _on_billing_disconnected)
			_billing.connect("purchases_updated", _on_purchases_updated)
			_billing.connect("purchase_error", _on_purchase_error)
			if _billing.has_signal("sku_details_query_completed"):
				_billing.connect("sku_details_query_completed", _on_sku_details_query_completed)
			_billing.startConnection()


func is_live_billing_available() -> bool:
	return _billing != null and _connected


func get_formatted_price(sku: String, fallback: String = "AL") -> String:
	var p: String = str(_sku_prices.get(sku, ""))
	return p if p != "" else fallback


func purchase_product(sku: String, on_done: Callable) -> void:
	if is_live_billing_available():
		_pending_callbacks[sku] = on_done
		_billing.purchase(sku)
		return

	# Yalnızca geliştirme (debug) derlemelerinde yerel test akışına izin ver;
	# yayın (release) sürümünde Play Billing bağlı değilse ücretsiz açılmasın!
	if OS.is_debug_build():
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
		_billing.queryPurchases("inapp")


func _on_billing_connected() -> void:
	_connected = true
	_billing.querySkuDetails(
		[SKU_NO_ADS, SKU_PREMIUM_PASS, SKU_COINS_500, SKU_COINS_1500, SKU_COINS_5000, SKU_STARTER_PACK],
		"inapp"
	)
	restore_purchases()


func _on_billing_disconnected() -> void:
	_connected = false


func _on_purchases_updated(purchases: Array) -> void:
	for p in purchases:
		var sku: String = str(p.get("sku", ""))
		var token: String = str(p.get("purchase_token", ""))
		var state: int = int(p.get("purchase_state", 0))
		if state == 1: # PURCHASED
			if token != "" and _processed_tokens.has(token):
				continue
			if token != "":
				_processed_tokens[token] = true
			if CONSUMABLE_SKUS.has(sku):
				_billing.consumePurchase(token)
			elif not bool(p.get("is_acknowledged", false)):
				_billing.acknowledgePurchase(token)
			_grant_entitlement(sku)
			_finish_callback(sku, true)


func _on_purchase_error(_code: int, _msg: String) -> void:
	for sku in _pending_callbacks.keys():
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


func _grant_entitlement_inner(sku: String) -> void:
	match sku:
		SKU_NO_ADS:
			GameState.purchase_no_ads()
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
