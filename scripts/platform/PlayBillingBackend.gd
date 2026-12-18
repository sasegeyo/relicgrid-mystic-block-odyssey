extends RefCounted
## Google Play Billing Android arka ucu + kalıcı satın alma jetonu deposu.
## Gerçek GodotGooglePlayBilling eklentisini sarar; masaüstü/test ortamında mock eklenti ile test edilebilir.

const SafeSave := preload("res://scripts/SafeSave.gd")
const SavePaths := preload("res://scripts/SavePaths.gd")

## Testlerde user://_test/ altına gider (TestMode); gerçek oyuncu kaydına dokunulmaz.
var TOKENS_SAVE_PATH: String = SavePaths.p("user://billing_tokens.json")
const MAX_PROCESSED_TOKENS: int = 500

var _plugin: Object = null
var _connected: bool = false
var _processed_tokens: Array[String] = []


func _init() -> void:
	load_tokens()
	if Engine.has_singleton("GodotGooglePlayBilling"):
		_plugin = Engine.get_singleton("GodotGooglePlayBilling")


func set_plugin_for_test(plugin: Object, connected: bool = true) -> void:
	_plugin = plugin
	_connected = connected


func get_plugin() -> Object:
	return _plugin


func is_available() -> bool:
	return _plugin != null and _connected


func set_connected(val: bool) -> void:
	_connected = val


func start_connection() -> void:
	if _plugin != null and _plugin.has_method("startConnection"):
		_plugin.call("startConnection")


func query_sku_details(skus: Array, item_type: String = "inapp") -> void:
	if is_available() and _plugin.has_method("querySkuDetails"):
		_plugin.call("querySkuDetails", skus, item_type)


func query_purchases(item_type: String = "inapp") -> void:
	if is_available() and _plugin.has_method("queryPurchases"):
		_plugin.call("queryPurchases", item_type)


func purchase(sku: String) -> void:
	if is_available() and _plugin.has_method("purchase"):
		_plugin.call("purchase", sku)


func consume_purchase(token: String) -> void:
	if is_available() and token != "" and _plugin.has_method("consumePurchase"):
		_plugin.call("consumePurchase", token)


func acknowledge_purchase(token: String) -> void:
	if is_available() and token != "" and _plugin.has_method("acknowledgePurchase"):
		_plugin.call("acknowledgePurchase", token)


# --- KALICI JETON DEPOSU (çift kredi koruması) ---

func has_processed_token(token: String) -> bool:
	return token != "" and _processed_tokens.has(token)


func mark_token_processed(token: String) -> void:
	if token == "" or _processed_tokens.has(token):
		return
	_processed_tokens.append(token)
	while _processed_tokens.size() > MAX_PROCESSED_TOKENS:
		_processed_tokens.pop_front()
	save_tokens()


func save_tokens() -> void:
	SafeSave.write_json(TOKENS_SAVE_PATH, {"tokens": _processed_tokens})


func load_tokens() -> void:
	_processed_tokens.clear()
	var parsed: Variant = SafeSave.read_json(TOKENS_SAVE_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var raw: Variant = (parsed as Dictionary).get("tokens", [])
	if typeof(raw) == TYPE_ARRAY:
		for t in raw:
			if typeof(t) == TYPE_STRING:
				var s: String = str(t)
				if s != "" and not _processed_tokens.has(s):
					_processed_tokens.append(s)
	while _processed_tokens.size() > MAX_PROCESSED_TOKENS:
		_processed_tokens.pop_front()
