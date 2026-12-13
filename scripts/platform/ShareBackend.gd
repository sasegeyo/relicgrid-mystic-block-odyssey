extends RefCounted
## Şeffaf, oyuncu onaylı yerel paylaşım arka ucu (ShareBackend).
## Yalnızca oyuncu "PAYLAŞ" düğmesine dokunduğunda çalışır:
## Android'de Godot 4.4+ AndroidRuntime + FileProvider üzerinden yerel paylaşım menüsünü
## (WhatsApp, Telegram, Instagram vb.) görsel (PNG) + davet metni ile birlikte açar.
## Masaüstünde veya eklenti/çalışma zamanı yoksa metni panoya kopyalar ve görseli yerel kaydeder.


## PNG görselini + davet metnini Android paylaşım menüsüyle (WhatsApp vb.) paylaşır.
## Dönüş: {"shared": bool, "mode": "android_intent" | "plugin" | "clipboard", "path": String}
static func share_image_and_text(img: Image, share_text: String, chooser_title: String = "RelicGrid") -> Dictionary:
	if share_text != "":
		DisplayServer.clipboard_set(share_text)

	var saved_path: String = _save_share_png(img)
	if OS.get_name() != "Android" or DisplayServer.get_name() == "headless":
		return {"shared": false, "mode": "clipboard", "path": saved_path}

	# 1) Opsiyonel harici paylaşım eklentisi varsa onu kullan
	if Engine.has_singleton("GodotShare"):
		var plugin = Engine.get_singleton("GodotShare")
		if saved_path != "" and plugin.has_method("sharePic"):
			plugin.call("sharePic", saved_path, chooser_title, chooser_title, share_text)
			return {"shared": true, "mode": "plugin", "path": saved_path}

	# 2) Godot 4.4+ yerleşik AndroidRuntime + JavaClassWrapper ile yerel ACTION_SEND (WhatsApp vb.)
	if Engine.has_singleton("AndroidRuntime") and saved_path != "":
		var ok: bool = _launch_android_image_intent(saved_path, share_text, chooser_title)
		if ok:
			return {"shared": true, "mode": "android_intent", "path": saved_path}

	return {"shared": false, "mode": "clipboard", "path": saved_path}


static func _save_share_png(img: Image) -> String:
	if img == null or img.is_empty():
		return ""
	# Android FileProvider (res/xml/godot_provider_paths.xml) cache dizinini güvenle paylaşır
	var base_dir: String = OS.get_cache_dir()
	if base_dir == "":
		base_dir = OS.get_user_data_dir()
	var share_dir: String = base_dir.path_join("shares")
	DirAccess.make_dir_recursive_absolute(share_dir)
	var full_path: String = share_dir.path_join("relicgrid_invite_card.png")
	if img.save_png(full_path) == OK:
		return full_path
	return ""


static func _launch_android_image_intent(abs_png_path: String, share_text: String, chooser_title: String) -> bool:
	var runtime = Engine.get_singleton("AndroidRuntime")
	if runtime == null:
		return false
	var activity = runtime.getActivity()
	if activity == null:
		return false

	var IntentCls = JavaClassWrapper.wrap("android.content.Intent")
	var FileCls = JavaClassWrapper.wrap("java.io.File")
	var FileProviderCls = JavaClassWrapper.wrap("androidx.core.content.FileProvider")
	if IntentCls == null or FileCls == null or FileProviderCls == null:
		return false

	var jfile = FileCls.File(abs_png_path)
	if jfile == null:
		return false
	var pkg: String = str(activity.getPackageName())
	var uri = FileProviderCls.getUriForFile(activity, pkg + ".fileprovider", jfile)
	if uri == null:
		return false

	var intent = IntentCls.Intent("android.intent.action.SEND")
	intent.setType("image/png")
	intent.putExtra("android.intent.extra.STREAM", uri)
	if share_text != "":
		intent.putExtra("android.intent.extra.TEXT", share_text)
	# FLAG_GRANT_READ_URI_PERMISSION = 1
	intent.addFlags(1)

	var chooser = IntentCls.createChooser(intent, chooser_title)
	if chooser != null:
		activity.startActivity(chooser)
		return true
	activity.startActivity(intent)
	return true
