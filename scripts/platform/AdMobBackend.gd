extends Node
## Google AdMob Android arka ucu (PoingGodotAdMob / GodotAdMob).
## Ödüllü (rewarded) ve oyun ortası hediyeli (rewarded_interstitial) birimleri yönetir.
## Sözleşme: show_rewarded / show_rewarded_interstitial çağrılarında on_done(completed: bool)
## HER DURUMDA TAM BİR KEZ çağrılır (başarı, erken kapatma, yüklenemedi, zaman aşımı, arka plan).

const SdkConfig := preload("res://scripts/platform/SdkConfig.gd")

const AD_TIMEOUT_SECONDS: float = 12.0

var _plugin: Object = null
var _personalized_ads: bool = false
var _active: bool = false
var _ad_serial: int = 0
var _reward_earned: bool = false
var _done_called: bool = false
var _on_done: Callable = Callable()
var _timeout_timer: SceneTreeTimer = null
var _timeout_seconds: float = AD_TIMEOUT_SECONDS
var _force_release_mode_for_test: bool = false


func _ready() -> void:
	_detect_plugin()


func _detect_plugin() -> void:
	if Engine.has_singleton("PoingGodotAdMob"):
		_attach_plugin(Engine.get_singleton("PoingGodotAdMob"))
	elif Engine.has_singleton("GodotAdMob"):
		_attach_plugin(Engine.get_singleton("GodotAdMob"))


func set_plugin_for_test(plugin: Object) -> void:
	_attach_plugin(plugin)


func _attach_plugin(plugin: Object) -> void:
	_plugin = plugin
	if _plugin == null:
		return
	_connect_if_present("on_rewarded_ad_earned_reward", _on_reward_earned)
	_connect_if_present("rewarded_ad_earned_reward", _on_reward_earned)
	_connect_if_present("on_rewarded_ad_closed", _on_ad_closed)
	_connect_if_present("rewarded_ad_closed", _on_ad_closed)
	_connect_if_present("on_rewarded_ad_failed_to_load", _on_ad_failed)
	_connect_if_present("on_rewarded_ad_failed_to_show", _on_ad_failed)
	_connect_if_present("rewarded_ad_failed_to_load", _on_ad_failed)
	_connect_if_present("rewarded_ad_failed_to_show", _on_ad_failed)
	_connect_if_present("on_rewarded_interstitial_earned_reward", _on_reward_earned)
	_connect_if_present("on_rewarded_interstitial_closed", _on_ad_closed)
	_connect_if_present("on_rewarded_interstitial_failed_to_load", _on_ad_failed)
	_connect_if_present("on_rewarded_interstitial_failed_to_show", _on_ad_failed)


func _connect_if_present(sig_name: String, cb: Callable) -> void:
	if _plugin != null and _plugin.has_signal(sig_name) and not _plugin.is_connected(sig_name, cb):
		_plugin.connect(sig_name, cb)


func is_available() -> bool:
	return _plugin != null


func set_personalized_ads(allowed: bool) -> void:
	_personalized_ads = allowed
	if _plugin != null and _plugin.has_method("set_non_personalized_ads"):
		_plugin.call("set_non_personalized_ads", not allowed)


func is_personalized_ads_allowed() -> bool:
	return _personalized_ads


func get_active_unit_id(kind: String) -> String:
	var is_debug: bool = OS.is_debug_build() and not _force_release_mode_for_test
	if kind == "rewarded_interstitial":
		return SdkConfig.get_rewarded_interstitial_unit_id(is_debug)
	return SdkConfig.get_rewarded_unit_id(is_debug)


func show_rewarded(on_done: Callable) -> void:
	_show_ad("rewarded", on_done)


func show_rewarded_interstitial(on_done: Callable) -> void:
	_show_ad("rewarded_interstitial", on_done)


func _show_ad(kind: String, on_done: Callable) -> void:
	if _active or _plugin == null:
		if on_done.is_valid():
			on_done.call(false)
		return
	var unit_id: String = get_active_unit_id(kind)
	if unit_id == "":
		if on_done.is_valid():
			on_done.call(false)
		return

	_active = true
	_reward_earned = false
	_done_called = false
	_on_done = on_done
	_ad_serial += 1
	var my_serial: int = _ad_serial

	# Güvenlik zaman aşımı: yalnızca bu reklam oturumuna bağlı (eski zamanlayıcı yeni reklamı iptal edemez)
	if is_inside_tree() and _timeout_seconds > 0.0:
		var t: SceneTreeTimer = get_tree().create_timer(_timeout_seconds)
		_timeout_timer = t
		t.timeout.connect(func() -> void:
			if my_serial == _ad_serial:
				_on_timeout()
		)

	var started: bool = false
	if kind == "rewarded_interstitial":
		if _plugin.has_method("show_rewarded_interstitial"):
			_plugin.call("show_rewarded_interstitial", unit_id, not _personalized_ads)
			started = true
		elif _plugin.has_method("show_rewarded"):
			_plugin.call("show_rewarded", unit_id, not _personalized_ads)
			started = true
	else:
		if _plugin.has_method("show_rewarded"):
			_plugin.call("show_rewarded", unit_id, not _personalized_ads)
			started = true
		elif _plugin.has_method("show_rewarded_video"):
			_plugin.call("show_rewarded_video")
			started = true

	if not started:
		_complete_once(false)


func on_app_paused() -> void:
	# Reklam gösterilirken uygulama arka plana atılırsa açık callback kilitli kalmasın.
	if _active and not _done_called:
		_complete_once(_reward_earned)


func _on_reward_earned(_arg1: Variant = null, _arg2: Variant = null) -> void:
	if not _active:
		return
	_reward_earned = true


func _on_ad_closed(_arg1: Variant = null) -> void:
	if not _active:
		return
	_complete_once(_reward_earned)


func _on_ad_failed(_arg1: Variant = null, _arg2: Variant = null) -> void:
	if not _active:
		return
	_complete_once(false)


func _on_timeout() -> void:
	if not _active:
		return
	_complete_once(false)


func _complete_once(completed: bool) -> void:
	if _done_called:
		return
	_done_called = true
	_active = false
	_ad_serial += 1
	_timeout_timer = null
	var cb: Callable = _on_done
	_on_done = Callable()
	if cb.is_valid():
		cb.call(completed)
