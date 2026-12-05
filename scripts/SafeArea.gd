extends RefCounted
## Tüm sahneler için tek güvenli alan (çentik, kamera deliği, alt hareket çubuğu) hesabı.
## Ekran koordinatındaki güvenli alanı, "canvas_items + expand" ölçeklemesindeki
## görüntü (viewport) birimine çevirir. Hesap saf fonksiyonlardadır, test edilebilir.

## Güvenli alanın kenarlarından sonra bırakılan küçük nefes payı (görüntü birimi).
const BREATH_TOP: int = 8
const BREATH_BOTTOM: int = 8
const BREATH_SIDE: int = 6


## Sadece telefon/tablette gerçek güvenli alan kullanılır. Masaüstünde pencere
## ekranın bir parçası olduğundan ekran güvenli alanı anlamsızdır.
static func uses_device_safe_area() -> bool:
	return OS.has_feature("mobile")


## Güvenli alan dışında kalan kenar payları (görüntü birimi, >= 0).
## safe: ekran pikselinde güvenli dikdörtgen; win: pencere/ekran pikseli; vp: görüntü boyutu.
static func compute_insets(safe: Rect2i, win: Vector2i, vp: Vector2) -> Dictionary:
	var out := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if win.x <= 0 or win.y <= 0 or vp.x <= 0.0 or vp.y <= 0.0:
		return out
	if safe.size.x <= 0 or safe.size.y <= 0:
		return out
	var sx: float = vp.x / float(win.x)
	var sy: float = vp.y / float(win.y)
	out["left"] = maxf(0.0, float(safe.position.x) * sx)
	out["top"] = maxf(0.0, float(safe.position.y) * sy)
	out["right"] = maxf(0.0, float(win.x - (safe.position.x + safe.size.x)) * sx)
	out["bottom"] = maxf(0.0, float(win.y - (safe.position.y + safe.size.y)) * sy)
	return out


## Taban kenar boşlukları ile güvenli alan paylarını birleştirir.
## Çentik yoksa taban değer kalır; varsa çentik + nefes payı (hangisi büyükse).
static func compute_margins(insets: Dictionary, base_left: int, base_top: int, base_right: int, base_bottom: int) -> Dictionary:
	var l: float = float(insets.get("left", 0.0))
	var t: float = float(insets.get("top", 0.0))
	var r: float = float(insets.get("right", 0.0))
	var b: float = float(insets.get("bottom", 0.0))
	return {
		"left": maxi(base_left, (int(ceil(l)) + BREATH_SIDE) if l > 0.5 else 0),
		"top": maxi(base_top, (int(ceil(t)) + BREATH_TOP) if t > 0.5 else 0),
		"right": maxi(base_right, (int(ceil(r)) + BREATH_SIDE) if r > 0.5 else 0),
		"bottom": maxi(base_bottom, (int(ceil(b)) + BREATH_BOTTOM) if b > 0.5 else 0),
	}


## Cihazın o anki güvenli alan payları (görüntü birimi).
static func current_insets(vp: Vector2) -> Dictionary:
	if not uses_device_safe_area():
		return compute_insets(Rect2i(), Vector2i.ZERO, vp)
	return compute_insets(DisplayServer.get_display_safe_area(), DisplayServer.window_get_size(), vp)


## MarginContainer'a güvenli kenar boşluklarını uygular; uygulanan değerleri döndürür.
static func apply(margin: MarginContainer, base_left: int = 24, base_top: int = 24, base_right: int = 24, base_bottom: int = 22) -> Dictionary:
	if margin == null:
		return {}
	var vp: Vector2 = margin.get_viewport_rect().size if margin.is_inside_tree() else Vector2(720, 1280)
	var m: Dictionary = compute_margins(current_insets(vp), base_left, base_top, base_right, base_bottom)
	margin.add_theme_constant_override("margin_left", int(m["left"]))
	margin.add_theme_constant_override("margin_top", int(m["top"]))
	margin.add_theme_constant_override("margin_right", int(m["right"]))
	margin.add_theme_constant_override("margin_bottom", int(m["bottom"]))
	return m
