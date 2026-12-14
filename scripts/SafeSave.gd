extends RefCounted
## Güvenli ve İmzalı JSON Kaydı (Anti-Tamper SafeSave v2).
## 1) Veri cihaza ve dosya adına bağlı SHA-256 anahtarıyla XOR+Base64 karıştırılır
##    ve HMAC-SHA256 (_sig) ile imzalanır: düz metin "coins"/"vip" görünmez, tek bayt
##    değişiklik imza doğrulamasından geçemez ve reddedilir.
## 2) Atomik yazma: önce "<dosya>.tmp" yazılır ve boyut doğrulanır, eski sağlam dosya
##    "<dosya>.bak" olur, .tmp asıl dosyanın yerine geçer.
## 3) Yayın (release) derlemelerinde imzasız düz JSON dosyaları reddedilir.
## 4) Durum tutmaz (thread-safe): arka plan iş parçacığından güvenle çağrılır.

const ENVELOPE_VER: int = 2
## Yalnızca güvenlik testlerinin release davranışını doğrulaması için bayrak.
static var _test_strict_release: bool = false


static func _derive_key(path: String) -> PackedByteArray:
	var p1: String = "RG#9xK2"
	var p2: String = "mV7!qL4p"
	var p3: String = "Odyssey$26"
	var dev_id: String = OS.get_unique_id()
	if dev_id == "":
		dev_id = "RG_FALLBACK_DEV"
	var fname: String = path.get_file()
	var material: String = "%s|%s|%s|%s|%s" % [p1, dev_id, p2, fname, p3]
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(material.to_utf8_buffer())
	return ctx.finish()


static func _xor_bytes(data: PackedByteArray, key: PackedByteArray) -> PackedByteArray:
	var n: int = data.size()
	var kn: int = key.size()
	if n == 0 or kn == 0:
		return data
	var out := PackedByteArray()
	out.resize(n)
	for i in range(n):
		out[i] = data[i] ^ key[i % kn] ^ ((i * 131 + 17) & 0xFF)
	return out


static func _compute_hmac_hex(key: PackedByteArray, msg: String) -> String:
	var hmac := HMACContext.new()
	hmac.start(HashingContext.HASH_SHA256, key)
	hmac.update(msg.to_utf8_buffer())
	return hmac.finish().hex_encode()


static func _ct_eq(a: String, b: String) -> bool:
	if a.length() != b.length():
		return false
	var diff: int = 0
	for i in range(a.length()):
		diff |= a.unicode_at(i) ^ b.unicode_at(i)
	return diff == 0


static func _pack_envelope(path: String, data: Dictionary) -> Dictionary:
	var key: PackedByteArray = _derive_key(path)
	var raw: PackedByteArray = JSON.stringify(data).to_utf8_buffer()
	var scrambled: PackedByteArray = _xor_bytes(raw, key)
	var b64: String = Marshalls.raw_to_base64(scrambled)
	var sig: String = _compute_hmac_hex(key, "RG2|" + path.get_file() + "|" + b64)
	return {
		"_rg_v": ENVELOPE_VER,
		"_sig": sig,
		"_p": b64
	}


static func _unpack_envelope(path: String, parsed: Variant) -> Variant:
	if not (parsed is Dictionary):
		return null
	var d: Dictionary = parsed
	if d.has("_rg_v") and d.has("_sig") and d.has("_p"):
		if typeof(d["_sig"]) != TYPE_STRING or typeof(d["_p"]) != TYPE_STRING:
			push_warning("SafeSave: %s imza biçimi bozuk (tamper)" % path)
			return null
		var b64: String = str(d["_p"])
		var sig: String = str(d["_sig"])
		var key: PackedByteArray = _derive_key(path)
		var expected: String = _compute_hmac_hex(key, "RG2|" + path.get_file() + "|" + b64)
		if not _ct_eq(sig, expected):
			push_warning("SafeSave: %s HMAC-SHA256 doğrulaması başarısız (dosya kurcalanmış!)" % path)
			return null
		var scrambled: PackedByteArray = Marshalls.base64_to_raw(b64)
		var raw: PackedByteArray = _xor_bytes(scrambled, key)
		var inner: Variant = JSON.parse_string(raw.get_string_from_utf8())
		if inner is Dictionary:
			return inner
		return null
	# İmzasız düz JSON: release sürümde kesinlikle reddedilir (düz metin altın hilesini engeller).
	if (not OS.is_debug_build()) or _test_strict_release:
		push_warning("SafeSave: %s imzasız düz kayıt yayın sürümünde reddedildi" % path)
		return null
	return d


static func write_json(path: String, data: Dictionary) -> bool:
	var tmp: String = path + ".tmp"
	var env: Dictionary = _pack_envelope(path, data)
	var raw: PackedByteArray = JSON.stringify(env).to_utf8_buffer()
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(raw)
	f.flush()
	var written: int = f.get_length()
	var err: int = f.get_error()
	f.close()
	if err != OK or written != raw.size():
		return false
	var abs_path: String = ProjectSettings.globalize_path(path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp)
	# Mevcut dosya geçerli (ve imzalıysa imzası sağlam) ise .bak'a taşı; bozuk/kurcalanmışsa .bak'ı ezme.
	if FileAccess.file_exists(path):
		var existing_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		var existing_ok: bool = _unpack_envelope(path, existing_parsed) is Dictionary
		if existing_ok:
			if FileAccess.file_exists(path + ".bak"):
				if DirAccess.remove_absolute(abs_path + ".bak") != OK:
					return false
			if DirAccess.rename_absolute(abs_path, abs_path + ".bak") != OK:
				return false
		else:
			if FileAccess.file_exists(path + ".corrupt"):
				if DirAccess.remove_absolute(abs_path + ".corrupt") != OK:
					return false
			if DirAccess.rename_absolute(abs_path, abs_path + ".corrupt") != OK:
				return false
			push_warning("SafeSave: %s bozuk/kurcalanmış, .bak korunup .corrupt olarak saklandı" % path)
	if DirAccess.rename_absolute(abs_tmp, abs_path) != OK:
		if FileAccess.file_exists(path):
			if DirAccess.remove_absolute(abs_path) != OK:
				return false
		if DirAccess.rename_absolute(abs_tmp, abs_path) != OK:
			return false
	return true


static func as_int(d: Dictionary, key: String, default_val: int = 0) -> int:
	var v: Variant = d.get(key, default_val)
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		var fv: float = float(v)
		if is_nan(fv) or is_inf(fv):
			return default_val
		return int(v)
	return default_val


static func as_float(d: Dictionary, key: String, default_val: float = 0.0) -> float:
	var v: Variant = d.get(key, default_val)
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		var fv: float = float(v)
		if is_nan(fv) or is_inf(fv):
			return default_val
		return fv
	return default_val


static func as_bool(d: Dictionary, key: String, default_val: bool = false) -> bool:
	var v: Variant = d.get(key, default_val)
	if typeof(v) == TYPE_BOOL:
		return bool(v)
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		var fv: float = float(v)
		if not is_nan(fv) and not is_inf(fv):
			return int(v) != 0
	return default_val


static func as_str(d: Dictionary, key: String, default_val: String = "") -> String:
	var v: Variant = d.get(key, default_val)
	return str(v) if typeof(v) == TYPE_STRING else default_val


## Yalnızca tek bir dosyayı (ör. .bak) okur ve doğrular; key_path boşsa file_path anahtarı kullanılır.
static func read_json_single(file_path: String, key_path: String = "") -> Variant:
	if not FileAccess.file_exists(file_path):
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	return _unpack_envelope(key_path if key_path != "" else file_path, parsed)


## Sağlam ve imzası doğrulanmış bir sözlük bulursa onu, bulamazsa null döndürür.
static func read_json(path: String) -> Variant:
	for p in [path, path + ".tmp", path + ".bak"]:
		if not FileAccess.file_exists(p):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		var unpacked: Variant = _unpack_envelope(path, parsed)
		if unpacked is Dictionary:
			if p != path:
				push_warning("SafeSave: %s okunamadı/doğrulanamadı, %s kullanıldı" % [path, p])
			return unpacked
	if FileAccess.file_exists(path):
		var abs_path: String = ProjectSettings.globalize_path(path)
		DirAccess.copy_absolute(abs_path, abs_path + ".corrupt")
		push_warning("SafeSave: %s bozuk/kurcalanmış, .corrupt olarak saklandı" % path)
	return null


static func exists(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".tmp") or FileAccess.file_exists(path + ".bak")


static func remove(path: String) -> void:
	for p in [path, path + ".tmp", path + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


# --- BULUT KAYIT ZARFI (Cihazdan bağımsız, Google Play Games hesap ID'sine bağlı) ---

static func _derive_cloud_key(account_id: String) -> PackedByteArray:
	var clean_id: String = account_id.strip_edges()
	if clean_id == "":
		clean_id = "RG_CLOUD_ANON"
	var material: String = "RG#Cloud9|%s|mV7!qL4p|Sync$26" % clean_id
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(material.to_utf8_buffer())
	return ctx.finish()


## Cihazdan bağımsız (hesap ID'sine bağlı) şifreli ve HMAC-SHA256 imzalı bulut kayıt zarfı üretir.
## Oyuncu başka bir telefonda aynı Google Play Oyunlar hesabıyla giriş yaptığında güvenle açılır.
static func pack_cloud_envelope(account_id: String, data: Dictionary) -> String:
	var key: PackedByteArray = _derive_cloud_key(account_id)
	var raw: PackedByteArray = JSON.stringify(data).to_utf8_buffer()
	var scrambled: PackedByteArray = _xor_bytes(raw, key)
	var b64: String = Marshalls.raw_to_base64(scrambled)
	var sig: String = _compute_hmac_hex(key, "RGC1|" + account_id.strip_edges() + "|" + b64)
	return JSON.stringify({
		"_rg_cv": 1,
		"_sig": sig,
		"_p": b64
	})


## Bulut kayıt zarfını doğrular ve açar. Başka bir hesaba aitse veya 1 bayt kurcalanmışsa null döner.
static func unpack_cloud_envelope(account_id: String, raw_str: String) -> Variant:
	if raw_str.strip_edges() == "":
		return null
	var parsed: Variant = JSON.parse_string(raw_str)
	if not (parsed is Dictionary):
		return null
	var d: Dictionary = parsed
	if not (d.has("_rg_cv") and d.has("_sig") and d.has("_p")):
		return null
	if typeof(d["_sig"]) != TYPE_STRING or typeof(d["_p"]) != TYPE_STRING:
		return null
	var b64: String = str(d["_p"])
	var sig: String = str(d["_sig"])
	var key: PackedByteArray = _derive_cloud_key(account_id)
	var expected: String = _compute_hmac_hex(key, "RGC1|" + account_id.strip_edges() + "|" + b64)
	if not _ct_eq(sig, expected):
		push_warning("SafeSave: Bulut kayıt HMAC-SHA256 doğrulaması başarısız!")
		return null
	var scrambled: PackedByteArray = Marshalls.base64_to_raw(b64)
	var raw: PackedByteArray = _xor_bytes(scrambled, key)
	var inner: Variant = JSON.parse_string(raw.get_string_from_utf8())
	return inner if inner is Dictionary else null
