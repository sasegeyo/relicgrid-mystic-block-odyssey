extends Node
## Ortak 3B tok (chunky) StyleBoxFlat üreteci, buton basılma Tween animasyonları
## ve dinamik oyun temaları (Zümrüt Tapınak, Obsidyen Altın, Buzul Rünü) yöneticisi.

signal theme_changed(theme_id: String)
signal locale_changed(lang_code: String)

const THEMES: Dictionary = {
	# Varsayılan ücretsiz tema: aydınlık pastel. Karanlık mod açıkken pastel_dark kullanılır.
	# Varsayılan ücretsiz tema: hamur (clay) görünümü, aydınlık. Karanlık mod açıkken pastel_dark.
	"pastel_light": {
		"id": "pastel_light",
		"name": "Hamur",
		"cost": 0,
		"is_light": true,
		"clay": true,
		"shadow_a": 0.12,
		"bg_deep": Color("#F1EFE7"),
		"card_bg": Color("#FFFEF8"),
		"card_dark": Color("#DDDCD2"),
		"border_gold": Color("#AB813B"),
		"gold_light": Color("#785321"),
		"border_stone": Color("#D3D4C8"),
		"text_main": Color("#172E2B"),
		"text_dim": Color("#586961"),
		"cell_a": Color("#F6E3CB"),
		"cell_b": Color("#F6E3CB"),
		"cell_stroke": Color("#E5CBA9"),
		"void_hole": Color("#EBD4B6"),
		"accent_secondary": Color("#3F9A5B"),
		"variants": {
			"emerald": [Color("#226354"), Color("#3D846D"), Color("#FFFFFF")],
			"purple": [Color("#DAE5E1"), Color("#9BB7AC"), Color("#173D35")],
			"amber_solid": [Color("#EAD3A0"), Color("#BE9B55"), Color("#4B3819")],
			"danger": [Color("#EEDDD4"), Color("#CD9B86"), Color("#633A2F")]
		}
	},
	"pastel_dark": {
		"id": "pastel_dark",
		"name": "Hamur Gece",
		"cost": 0,
		"is_light": false,
		"clay": true,
		"shadow_a": 0.35,
		"bg_deep": Color("#101D22"),
		"card_bg": Color("#1B2C31"),
		"card_dark": Color("#14242A"),
		"border_gold": Color("#F0B357"),
		"gold_light": Color("#FFD58A"),
		"border_stone": Color("#33454B"),
		"text_main": Color("#F6ECE4"),
		"text_dim": Color("#A8B9B5"),
		"cell_a": Color("#3E3447"),
		"cell_b": Color("#3E3447"),
		"cell_stroke": Color("#33454B"),
		"void_hole": Color("#221B27"),
		"accent_secondary": Color("#8FD9A6"),
		"variants": {
			"emerald": [Color("#286557"), Color("#86D39A"), Color("#EAFBEF")],
			"purple": [Color("#30404D"), Color("#859AA8"), Color("#F1EBFF")],
			"amber_solid": [Color("#7A5A22"), Color("#F6CB47"), Color("#FFF3D6")],
			"danger": [Color("#7A3A42"), Color("#F08A97"), Color("#FFE6E9")]
		}
	},
	"pastel_midnight": {
		"id": "pastel_midnight",
		"name": "Midnight AMOLED",
		"cost": 0,
		"is_light": false,
		"clay": true,
		"shadow_a": 0.0,
		"bg_deep": Color("#000000"),
		"card_bg": Color("#0D0F14"),
		"card_dark": Color("#07080B"),
		"border_gold": Color("#D9A84E"),
		"gold_light": Color("#F5D896"),
		"border_stone": Color("#1E232E"),
		"text_main": Color("#F0F2F5"),
		"text_dim": Color("#8A93A5"),
		"cell_a": Color("#11141C"),
		"cell_b": Color("#0D1017"),
		"cell_stroke": Color("#1F2533"),
		"void_hole": Color("#000000"),
		"accent_secondary": Color("#5CC99A"),
		"variants": {
			"emerald": [Color("#143326"), Color("#5CC99A"), Color("#E6FBF1")],
			"purple": [Color("#1E1833"), Color("#A584E6"), Color("#F2EBFF")],
			"amber_solid": [Color("#2E210A"), Color("#E5B44A"), Color("#FFF2D1")],
			"danger": [Color("#301318"), Color("#E37A88"), Color("#FFE6EA")]
		}
	},
	"emerald_temple": {
		"id": "emerald_temple",
		"name": "Zümrüt Tapınak",
		"cost": 0,
		"bg_deep": Color("#141B19"),
		"card_bg": Color("#1D2724"),
		"card_dark": Color("#17201D"),
		"border_gold": Color("#C4A874"),
		"gold_light": Color("#E6D7B8"),
		"border_stone": Color("#2E3F39"),
		"text_main": Color("#E6ECE9"),
		"text_dim": Color("#8FA29B"),
		"cell_a": Color("#202D29"),
		"cell_b": Color("#1C2824"),
		"cell_stroke": Color("#2B3B35"),
		"void_hole": Color("#101614"),
		"accent_secondary": Color("#5BB89A")
	},
	"obsidian_gold": {
		"id": "obsidian_gold",
		"name": "Obsidyen Altın",
		"cost": 2000,
		"bg_deep": Color("#18151B"),
		"card_bg": Color("#231F28"),
		"card_dark": Color("#1C1820"),
		"border_gold": Color("#C9AA71"),
		"gold_light": Color("#EAE0C8"),
		"border_stone": Color("#3D3542"),
		"text_main": Color("#EAE6E1"),
		"text_dim": Color("#A39A94"),
		"cell_a": Color("#28232E"),
		"cell_b": Color("#231E29"),
		"cell_stroke": Color("#383140"),
		"void_hole": Color("#131016"),
		"accent_secondary": Color("#D4AF6A")
	},
	"glacier_rune": {
		"id": "glacier_rune",
		"name": "Buzul Rünü",
		"cost": 3000,
		"bg_deep": Color("#131B22"),
		"card_bg": Color("#1B2731"),
		"card_dark": Color("#162029"),
		"border_gold": Color("#BFA97E"),
		"gold_light": Color("#E3DCCB"),
		"border_stone": Color("#2C3F4E"),
		"text_main": Color("#E6EDF2"),
		"text_dim": Color("#8FA7B8"),
		"cell_a": Color("#202F3B"),
		"cell_b": Color("#1C2A35"),
		"cell_stroke": Color("#2B3E4D"),
		"void_hole": Color("#0F161C"),
		"accent_secondary": Color("#6AAED6")
	},
	"crimson_palace": {
		"id": "crimson_palace",
		"name": "Yakut Saray",
		"cost": 4500,
		"bg_deep": Color("#1D1014"),
		"card_bg": Color("#2B171E"),
		"card_dark": Color("#221218"),
		"border_gold": Color("#E0A958"),
		"gold_light": Color("#F6DFB0"),
		"border_stone": Color("#4A2833"),
		"text_main": Color("#F4EAEB"),
		"text_dim": Color("#B99AA1"),
		"cell_a": Color("#311B23"),
		"cell_b": Color("#2A171E"),
		"cell_stroke": Color("#482833"),
		"void_hole": Color("#150B0E"),
		"accent_secondary": Color("#E56B7A")
	},
	"celestial_amethyst": {
		"id": "celestial_amethyst",
		"name": "Göksel Ametist",
		"cost": 6000,
		"bg_deep": Color("#151124"),
		"card_bg": Color("#211A36"),
		"card_dark": Color("#1A142B"),
		"border_gold": Color("#D8B4FE"),
		"gold_light": Color("#F3E8FF"),
		"border_stone": Color("#3B2E5E"),
		"text_main": Color("#EFEAFA"),
		"text_dim": Color("#A396C4"),
		"cell_a": Color("#261E3F"),
		"cell_b": Color("#201936"),
		"cell_stroke": Color("#3A2E5E"),
		"void_hole": Color("#0E0B19"),
		"accent_secondary": Color("#A855F7")
	}
}

## Mağazada gösterilen temalar. pastel_light/pastel_dark karanlık mod ayarına göre seçilir.
const THEME_ORDER: Array = ["pastel_light", "obsidian_gold", "glacier_rune", "crimson_palace", "celestial_amethyst"]
const FREE_THEME_IDS: Array = ["pastel_light", "pastel_dark", "pastel_midnight", "emerald_temple", ""]


const SavePaths := preload("res://scripts/SavePaths.gd")
var SETTINGS_PATH: String = SavePaths.p("user://settings.cfg")
const ICON_DIR: String = "res://assets/icons/"
const ART_DIR: String = "res://assets/art/"
const ART_ICONS: Dictionary = {
	"coin": "icon_coin"
}
## Yazı tipleri (OFL): dosyalar yoksa Godot'un varsayılan yazı tipi kullanılır.
const FONT_BODY_PATH: String = "res://assets/fonts/Nunito-Variable.ttf"
const FONT_DISPLAY_PATH: String = FONT_BODY_PATH
const FONT_ROUND_PATH: String = FONT_BODY_PATH

const LANG_ORDER: Array = ["tr", "en", "es", "pt", "de", "fr", "ru", "ja", "ko", "zh"]
const LANG_NAMES: Dictionary = {
	"tr": "TÜRKÇE",
	"en": "ENGLISH",
	"es": "ESPAÑOL",
	"pt": "PORTUGUÊS",
	"de": "DEUTSCH",
	"fr": "FRANÇAIS",
	"ru": "РУССКИЙ",
	"ja": "日本語",
	"ko": "한국어",
	"zh": "中文"
}

const LOCALES: Dictionary = {
	"tr": {
		"shop": "Pazar",
		"stage": "BÖLÜM",
		"stars_suffix": "yıldız",
		"streak": "SERİ",
		"days_suffix": "gün",
		"best_prefix": "en iyi",
		"league_suffix": "LİG",
		"resume_prefix": "DEVAM ET  ·  ",
		"pts_suffix": "puan",
		"adventure_prefix": "MACERA  ·  ",
		"daily": "Günlük",
		"endless": "Sonsuz",
		"league": "Lig",
		"season_prefix": "Sezon · ",
		"clan_join": "KLAN  ·  KATIL / KUR",
		"clan_prefix": "KLAN  ·  ",
		"endless_title": "SONSUZ MOD",
		"normal": "NORMAL",
		"special": "ÖZEL",
		"rune_badge": "RÜN ×1.25",
		"best": "EN İYİ",
		"play": "OYNA",
		"settings": "AYARLAR",
		"resume": "DEVAM ET",
		"audio_settings": "SES AYARLARI",
		"gameplay": "OYNANIŞ",
		"sfx": "SES EFEKTLERİ",
		"haptics": "TİTREŞİM",
		"colorblind": "RENK KÖRÜ MODU",
		"reduced_motion": "AZ HAREKET",
		"restart": "YENİDEN BAŞLA",
		"market": "PAZAR",
		"stage_map": "BÖLÜM HARİTASI",
		"main_menu": "ANA MENÜ",
		"on": "AÇIK",
		"off": "KAPALI",
		"player_name": "OYUNCU ADI",
		"save": "KAYDET",
		"saved": "KAYDEDİLDİ",
		"language": "DİL",
		"lang_name": "TÜRKÇE",
		"privacy_policy": "GİZLİLİK POLİTİKASI",
		"privacy_title": "GİZLİLİK POLİTİKASI",
		"privacy_body": "RelicGrid: Mystic Block Odyssey, oyun ilerlemeni (bölüm, skor, altın ve ayarlar) cihazında yerel olarak saklar.\n\n• Kişisel kimlik, rehber veya konum verisi toplanmaz.\n• Reklam ve satın alma hizmetleri etkinleştirildiğinde yalnızca Google Play / reklam ağı standart anonim tanımlayıcıları kullanılır.\n• İstediğin zaman cihaz ayarlarından uygulama verilerini silebilirsin.\n\nİletişim: relicgrid.support@gmail.com",
		"close": "KAPAT",
		"exit_title": "OYUNDAN ÇIK?",
		"exit_body": "İlerlemen otomatik olarak kaydedildi.",
		"exit_confirm": "EVET, ÇIK",
		"cancel": "İPTAL",
		"audio_and_play": "SES & OYNANIŞ"
	},
	"en": {
		"shop": "Shop",
		"stage": "STAGE",
		"stars_suffix": "stars",
		"streak": "STREAK",
		"days_suffix": "days",
		"best_prefix": "best",
		"league_suffix": "LEAGUE",
		"resume_prefix": "RESUME  ·  ",
		"pts_suffix": "pts",
		"adventure_prefix": "ADVENTURE  ·  ",
		"daily": "Daily",
		"endless": "Endless",
		"league": "League",
		"season_prefix": "Season · ",
		"clan_join": "CLAN  ·  JOIN / CREATE",
		"clan_prefix": "CLAN  ·  ",
		"endless_title": "ENDLESS MODE",
		"normal": "NORMAL",
		"special": "SPECIAL",
		"rune_badge": "RUNE ×1.25",
		"best": "BEST",
		"play": "PLAY",
		"settings": "SETTINGS",
		"resume": "RESUME",
		"audio_settings": "AUDIO SETTINGS",
		"gameplay": "GAMEPLAY",
		"sfx": "SOUND EFFECTS",
		"haptics": "VIBRATION",
		"colorblind": "COLORBLIND MODE",
		"reduced_motion": "REDUCED MOTION",
		"restart": "RESTART",
		"market": "SHOP",
		"stage_map": "STAGE MAP",
		"main_menu": "MAIN MENU",
		"on": "ON",
		"off": "OFF",
		"player_name": "PLAYER NAME",
		"save": "SAVE",
		"saved": "SAVED",
		"language": "LANGUAGE",
		"lang_name": "ENGLISH",
		"privacy_policy": "PRIVACY POLICY",
		"privacy_title": "PRIVACY POLICY",
		"privacy_body": "RelicGrid: Mystic Block Odyssey stores your game progress (stages, scores, coins, and settings) locally on your device.\n\n• We do not collect personal identity, contacts, or location data.\n• When ads or in-app purchases are enabled, only standard anonymous Google Play / ad network identifiers are used.\n• You can clear all local app data anytime from your device settings.\n\nContact: relicgrid.support@gmail.com",
		"close": "CLOSE",
		"exit_title": "EXIT GAME?",
		"exit_body": "Your progress is saved automatically.",
		"exit_confirm": "YES, EXIT",
		"cancel": "CANCEL",
		"audio_and_play": "AUDIO & GAMEPLAY"
	},
	"es": {
		"shop": "Tienda",
		"stage": "NIVEL",
		"stars_suffix": "estrellas",
		"streak": "RACHA",
		"days_suffix": "días",
		"best_prefix": "mejor",
		"league_suffix": "LIGA",
		"resume_prefix": "CONTINUAR  ·  ",
		"pts_suffix": "pts",
		"adventure_prefix": "AVENTURA  ·  ",
		"daily": "Diario",
		"endless": "Infinito",
		"league": "Liga",
		"season_prefix": "Temp. · ",
		"clan_join": "CLAN  ·  UNIRSE / CREAR",
		"clan_prefix": "CLAN  ·  ",
		"endless_title": "MODO INFINITO",
		"normal": "NORMAL",
		"special": "ESPECIAL",
		"rune_badge": "RUNA ×1.25",
		"best": "RÉCORD",
		"play": "JUGAR",
		"settings": "AJUSTES",
		"resume": "CONTINUAR",
		"audio_settings": "AUDIO",
		"gameplay": "JUGABILIDAD",
		"sfx": "EFECTOS DE SONIDO",
		"haptics": "VIBRACIÓN",
		"colorblind": "MODO DALTÓNICO",
		"reduced_motion": "MOVIMIENTO REDUCIDO",
		"restart": "REINICIAR",
		"market": "TIENDA",
		"stage_map": "MAPA",
		"main_menu": "MENÚ PRINCIPAL",
		"on": "SÍ",
		"off": "NO",
		"player_name": "NOMBRE DEL JUGADOR",
		"save": "GUARDAR",
		"saved": "GUARDADO",
		"language": "IDIOMA",
		"lang_name": "ESPAÑOL",
		"privacy_policy": "POLÍTICA DE PRIVACIDAD",
		"privacy_title": "POLÍTICA DE PRIVACIDAD",
		"privacy_body": "RelicGrid guarda tu progreso (niveles, puntos, monedas y ajustes) localmente en tu dispositivo.\n\n• No recopilamos datos personales, contactos ni ubicación.\n• Al activar anuncios o compras se usan solo identificadores anónimos estándar de Google Play.\n• Puedes borrar tus datos en cualquier momento desde los ajustes del dispositivo.\n\nContacto: relicgrid.support@gmail.com",
		"close": "CERRAR",
		"exit_title": "¿SALIR DEL JUEGO?",
		"exit_body": "Tu progreso se ha guardado automáticamente.",
		"exit_confirm": "SÍ, SALIR",
		"cancel": "CANCELAR",
		"audio_and_play": "AUDIO Y JUEGO"
	},
	"pt": {
		"shop": "Loja",
		"stage": "FASE",
		"stars_suffix": "estrelas",
		"streak": "SEQUÊNCIA",
		"days_suffix": "dias",
		"best_prefix": "melhor",
		"league_suffix": "LIGA",
		"resume_prefix": "CONTINUAR  ·  ",
		"pts_suffix": "pts",
		"adventure_prefix": "AVENTURA  ·  ",
		"daily": "Diário",
		"endless": "Infinito",
		"league": "Liga",
		"season_prefix": "Temp. · ",
		"clan_join": "CLÃ  ·  ENTRAR / CRIAR",
		"clan_prefix": "CLÃ  ·  ",
		"endless_title": "MODO INFINITO",
		"normal": "NORMAL",
		"special": "ESPECIAL",
		"rune_badge": "RUNA ×1.25",
		"best": "RECORDE",
		"play": "JOGAR",
		"settings": "AJUSTES",
		"resume": "CONTINUAR",
		"audio_settings": "ÁUDIO",
		"gameplay": "JOGABILIDADE",
		"sfx": "EFEITOS SONOROS",
		"haptics": "VIBRAÇÃO",
		"colorblind": "MODO DALTÔNICO",
		"reduced_motion": "MOVIMENTO REDUZIDO",
		"restart": "REINICIAR",
		"market": "LOJA",
		"stage_map": "MAPA",
		"main_menu": "MENU PRINCIPAL",
		"on": "LIGADO",
		"off": "DESLIGADO",
		"player_name": "NOME DO JOGADOR",
		"save": "SALVAR",
		"saved": "SALVO",
		"language": "IDIOMA",
		"lang_name": "PORTUGUÊS",
		"privacy_policy": "POLÍTICA DE PRIVACIDADE",
		"privacy_title": "POLÍTICA DE PRIVACIDADE",
		"privacy_body": "RelicGrid salva seu progresso localmente no dispositivo.\n\n• Não coletamos dados pessoais, contatos ou localização.\n• Anúncios e compras usam apenas identificadores anônimos padrão do Google Play.\n\nContato: relicgrid.support@gmail.com",
		"close": "FECHAR",
		"exit_title": "SAIR DO JOGO?",
		"exit_body": "Seu progresso foi salvo automaticamente.",
		"exit_confirm": "SIM, SAIR",
		"cancel": "CANCELAR",
		"audio_and_play": "ÁUDIO E JOGO"
	},
	"de": {
		"shop": "Shop",
		"stage": "LEVEL",
		"stars_suffix": "Sterne",
		"streak": "SERIE",
		"days_suffix": "Tage",
		"best_prefix": "beste",
		"league_suffix": "LIGA",
		"resume_prefix": "WEITER  ·  ",
		"pts_suffix": "Pkt",
		"adventure_prefix": "ABENTEUER  ·  ",
		"daily": "Täglich",
		"endless": "Endlos",
		"league": "Liga",
		"season_prefix": "Saison · ",
		"clan_join": "CLAN  ·  BEITRETEN",
		"clan_prefix": "CLAN  ·  ",
		"endless_title": "ENDLOSMODUS",
		"normal": "NORMAL",
		"special": "SPEZIAL",
		"rune_badge": "RUNE ×1.25",
		"best": "REKORD",
		"play": "SPIELEN",
		"settings": "EINSTELLUNGEN",
		"resume": "WEITER",
		"audio_settings": "AUDIO",
		"gameplay": "SPIELWEISE",
		"sfx": "SOUNDEFFEKTE",
		"haptics": "VIBRATION",
		"colorblind": "FARBENBLIND-MODUS",
		"reduced_motion": "WENIGER BEWEGUNG",
		"restart": "NEUSTART",
		"market": "SHOP",
		"stage_map": "KARTE",
		"main_menu": "HAUPTMENÜ",
		"on": "AN",
		"off": "AUS",
		"player_name": "SPIELERNAME",
		"save": "SPEICHERN",
		"saved": "GESPEICHERT",
		"language": "SPRACHE",
		"lang_name": "DEUTSCH",
		"privacy_policy": "DATENSCHUTZ",
		"privacy_title": "DATENSCHUTZ",
		"privacy_body": "RelicGrid speichert deinen Spielfortschritt lokal auf deinem Gerät.\n\n• Es werden keine persönlichen Daten, Kontakte oder Standortdaten erfasst.\n• Werbung und Käufe nutzen nur anonyme Standard-IDs von Google Play.\n\nKontakt: relicgrid.support@gmail.com",
		"close": "SCHLIESSEN",
		"exit_title": "SPIEL BEENDEN?",
		"exit_body": "Dein Fortschritt wird automatisch gespeichert.",
		"exit_confirm": "JA, BEENDEN",
		"cancel": "ABBRECHEN",
		"audio_and_play": "AUDIO & SPIEL"
	},
	"fr": {
		"shop": "Boutique",
		"stage": "NIVEAU",
		"stars_suffix": "étoiles",
		"streak": "SÉRIE",
		"days_suffix": "jours",
		"best_prefix": "record",
		"league_suffix": "LIGUE",
		"resume_prefix": "REPRENDRE  ·  ",
		"pts_suffix": "pts",
		"adventure_prefix": "AVENTURE  ·  ",
		"daily": "Quotidien",
		"endless": "Infini",
		"league": "Ligue",
		"season_prefix": "Saison · ",
		"clan_join": "CLAN  ·  REJOINDRE",
		"clan_prefix": "CLAN  ·  ",
		"endless_title": "MODE INFINI",
		"normal": "NORMAL",
		"special": "SPÉCIAL",
		"rune_badge": "RUNE ×1.25",
		"best": "RECORD",
		"play": "JOUER",
		"settings": "PARAMÈTRES",
		"resume": "REPRENDRE",
		"audio_settings": "AUDIO",
		"gameplay": "JEU",
		"sfx": "EFFETS SONORES",
		"haptics": "VIBRATION",
		"colorblind": "MODE DALTONIEN",
		"reduced_motion": "MOUVEMENTS RÉDUITS",
		"restart": "RECOMMENCER",
		"market": "BOUTIQUE",
		"stage_map": "CARTE",
		"main_menu": "MENU PRINCIPAL",
		"on": "OUI",
		"off": "NON",
		"player_name": "NOM DU JOUEUR",
		"save": "SAUVER",
		"saved": "SAUVÉ",
		"language": "LANGUE",
		"lang_name": "FRANÇAIS",
		"privacy_policy": "CONFIDENTIALITÉ",
		"privacy_title": "CONFIDENTIALITÉ",
		"privacy_body": "RelicGrid enregistre votre progression localement sur votre appareil.\n\n• Aucune donnée personnelle, contact ou position n'est collectée.\n• Les annonces et achats utilisent uniquement les identifiants anonymes Google Play.\n\nContact : relicgrid.support@gmail.com",
		"close": "FERMER",
		"exit_title": "QUITTER LE JEU ?",
		"exit_body": "Votre progression est sauvegardée automatiquement.",
		"exit_confirm": "OUI, QUITTER",
		"cancel": "ANNULER",
		"audio_and_play": "AUDIO & JEU"
	},
	"ru": {
		"shop": "Магазин",
		"stage": "УРОВЕНЬ",
		"stars_suffix": "звёзд",
		"streak": "СЕРИЯ",
		"days_suffix": "дн.",
		"best_prefix": "рекорд",
		"league_suffix": "ЛИГА",
		"resume_prefix": "ПРОДОЛЖИТЬ  ·  ",
		"pts_suffix": "очк.",
		"adventure_prefix": "ПРИКЛЮЧЕНИЕ  ·  ",
		"daily": "День",
		"endless": "Бескон.",
		"league": "Лига",
		"season_prefix": "Сезон · ",
		"clan_join": "КЛАН  ·  ВСТУПИТЬ",
		"clan_prefix": "КЛАН  ·  ",
		"endless_title": "БЕСКОНЕЧНЫЙ",
		"normal": "ОБЫЧНЫЙ",
		"special": "ОСОБЫЙ",
		"rune_badge": "РУНА ×1.25",
		"best": "РЕКОРД",
		"play": "ИГРАТЬ",
		"settings": "НАСТРОЙКИ",
		"resume": "ПРОДОЛЖИТЬ",
		"audio_settings": "ЗВУК",
		"gameplay": "ИГРА",
		"sfx": "ЗВУКОВЫЕ ЭФФЕКТЫ",
		"haptics": "ВИБРАЦИЯ",
		"colorblind": "ДАЛЬТОНИЗМ",
		"reduced_motion": "МЕНЬШЕ АНИМАЦИИ",
		"restart": "ЗАНОВО",
		"market": "МАГАЗИН",
		"stage_map": "КАРТА",
		"main_menu": "ГЛАВНОЕ МЕНЮ",
		"on": "ВКЛ",
		"off": "ВЫКЛ",
		"player_name": "ИМЯ ИГРОКА",
		"save": "СОХРАНИТЬ",
		"saved": "СОХРАНЕНО",
		"language": "ЯЗЫК",
		"lang_name": "РУССКИЙ",
		"privacy_policy": "КОНФИДЕНЦИАЛЬНОСТЬ",
		"privacy_title": "КОНФИДЕНЦИАЛЬНОСТЬ",
		"privacy_body": "RelicGrid сохраняет прогресс локально на вашем устройстве.\n\n• Личные данные, контакты и геолокация не собираются.\n• Для рекламы и покупок используются только стандартные анонимные ID Google Play.\n\nКонтакт: relicgrid.support@gmail.com",
		"close": "ЗАКРЫТЬ",
		"exit_title": "ВЫЙТИ ИЗ ИГРЫ?",
		"exit_body": "Ваш прогресс сохранён автоматически.",
		"exit_confirm": "ДА, ВЫЙТИ",
		"cancel": "ОТМЕНА",
		"audio_and_play": "ЗВУК И ИГРА"
	},
	"ja": {
		"shop": "ショップ",
		"stage": "ステージ",
		"stars_suffix": "スター",
		"streak": "連続",
		"days_suffix": "日",
		"best_prefix": "最高",
		"league_suffix": "リーグ",
		"resume_prefix": "つづき  ·  ",
		"pts_suffix": "点",
		"adventure_prefix": "アドベンチャー  ·  ",
		"daily": "デイリー",
		"endless": "エンドレス",
		"league": "リーグ",
		"season_prefix": "シーズン · ",
		"clan_join": "クラン  ·  参加 / 作成",
		"clan_prefix": "クラン  ·  ",
		"endless_title": "エンドレス",
		"normal": "ノーマル",
		"special": "スペシャル",
		"rune_badge": "ルーン ×1.25",
		"best": "ベスト",
		"play": "プレイ",
		"settings": "設定",
		"resume": "再開",
		"audio_settings": "サウンド",
		"gameplay": "ゲームプレイ",
		"sfx": "効果音",
		"haptics": "振動",
		"colorblind": "色覚サポート",
		"reduced_motion": "視差効果を減らす",
		"restart": "やり直す",
		"market": "ショップ",
		"stage_map": "マップ",
		"main_menu": "メインメニュー",
		"on": "ON",
		"off": "OFF",
		"player_name": "プレイヤー名",
		"save": "保存",
		"saved": "保存済み",
		"language": "言語",
		"lang_name": "日本語",
		"privacy_policy": "プライバシーポリシー",
		"privacy_title": "プライバシーポリシー",
		"privacy_body": "RelicGridはゲームの進行状況を端末内にローカル保存します。\n\n• 個人識別情報・連絡先・位置情報は収集しません。\n• 広告および課金はGoogle Playの標準匿名IDのみを使用します。\n\nお問い合わせ: relicgrid.support@gmail.com",
		"close": "閉じる",
		"exit_title": "ゲームを終了しますか？",
		"exit_body": "進行状況は自動保存されています。",
		"exit_confirm": "終了する",
		"cancel": "キャンセル",
		"audio_and_play": "サウンド・設定"
	},
	"ko": {
		"shop": "상점",
		"stage": "스테이지",
		"stars_suffix": "별",
		"streak": "연속",
		"days_suffix": "일",
		"best_prefix": "최고",
		"league_suffix": "리그",
		"resume_prefix": "이어하기  ·  ",
		"pts_suffix": "점",
		"adventure_prefix": "모험  ·  ",
		"daily": "일일",
		"endless": "무한",
		"league": "리그",
		"season_prefix": "시즌 · ",
		"clan_join": "클랜  ·  가입 / 생성",
		"clan_prefix": "클랜  ·  ",
		"endless_title": "무한 모드",
		"normal": "일반",
		"special": "스페셜",
		"rune_badge": "룬 ×1.25",
		"best": "최고",
		"play": "플레이",
		"settings": "설정",
		"resume": "계속하기",
		"audio_settings": "오디오",
		"gameplay": "게임플레이",
		"sfx": "효과음",
		"haptics": "진동",
		"colorblind": "색약 모드",
		"reduced_motion": "동작 줄이기",
		"restart": "다시 시작",
		"market": "상점",
		"stage_map": "맵",
		"main_menu": "메인 메뉴",
		"on": "켜짐",
		"off": "꺼짐",
		"player_name": "플레이어 이름",
		"save": "저장",
		"saved": "저장됨",
		"language": "언어",
		"lang_name": "한국어",
		"privacy_policy": "개인정보 처리방침",
		"privacy_title": "개인정보 처리방침",
		"privacy_body": "RelicGrid는 게임 진행 데이터를 기기에 로컬로 저장합니다.\n\n• 개인정보, 연락처, 위치 정보는 수집하지 않습니다.\n• 광고 및 결제는 Google Play 표준 익명 ID만 사용합니다.\n\n문의: relicgrid.support@gmail.com",
		"close": "닫기",
		"exit_title": "게임을 종료할까요?",
		"exit_body": "진행 상황이 자동으로 저장되었습니다.",
		"exit_confirm": "종료",
		"cancel": "취소",
		"audio_and_play": "오디오 & 게임"
	},
	"zh": {
		"shop": "商店",
		"stage": "关卡",
		"stars_suffix": "星",
		"streak": "连胜",
		"days_suffix": "天",
		"best_prefix": "最高",
		"league_suffix": "联赛",
		"resume_prefix": "继续  ·  ",
		"pts_suffix": "分",
		"adventure_prefix": "冒险  ·  ",
		"daily": "每日",
		"endless": "无尽",
		"league": "联赛",
		"season_prefix": "赛季 · ",
		"clan_join": "部落  ·  加入 / 创建",
		"clan_prefix": "部落  ·  ",
		"endless_title": "无尽模式",
		"normal": "普通",
		"special": "特别",
		"rune_badge": "符文 ×1.25",
		"best": "最高",
		"play": "开始",
		"settings": "设置",
		"resume": "继续游戏",
		"audio_settings": "音效",
		"gameplay": "游戏玩法",
		"sfx": "音效",
		"haptics": "震动",
		"colorblind": "色盲模式",
		"reduced_motion": "减少动态效果",
		"restart": "重新开始",
		"market": "商店",
		"stage_map": "地图",
		"main_menu": "主菜单",
		"on": "开",
		"off": "关",
		"player_name": "玩家名称",
		"save": "保存",
		"saved": "已保存",
		"language": "语言",
		"lang_name": "中文",
		"privacy_policy": "隐私政策",
		"privacy_title": "隐私政策",
		"privacy_body": "RelicGrid 仅在您的设备本地保存游戏进度（关卡、分数、金币和设置）。\n\n• 不收集个人身份、通讯录或位置信息。\n• 广告和内购仅使用 Google Play 标准匿名标识符。\n\n联系: relicgrid.support@gmail.com",
		"close": "关闭",
		"exit_title": "退出游戏？",
		"exit_body": "您的进度已自动保存。",
		"exit_confirm": "确认退出",
		"cancel": "取消",
		"audio_and_play": "音效与玩法"
	}
}

const SafeAreaScript := preload("res://scripts/SafeArea.gd")

var colorblind_mode: bool = false
## Az hareket: ekran sarsıntısı, büyük parlamalar ve uzun animasyonlar kısılır. Oynanış/puan aynı kalır.
var reduced_motion: bool = false
## Ücretsiz pastel temanın görünüm modu: "light" (Aydınlık), "dark" (Karanlık), "midnight" (Midnight AMOLED)
var appearance_mode: String = "light"
var has_chosen_appearance: bool = false
var dark_mode: bool = false
var lang: String = "tr"
var font_body: Font = null
var font_display: Font = null
var _icon_cache: Dictionary = {}


## Dokunma alanı alt sınırı (görüntü birimi; 720 genişlikte ~37 dp). Her düğmeye
## otomatik uygulanır; küçük kalması gereken bir düğme "touch_exempt" meta'sı ile çıkarılır.
const TOUCH_MIN: float = 64.0


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added_touch)
	_load_accessibility_settings()
	RenderingServer.set_default_clear_color(get_color("bg_deep"))
	_setup_fonts()


func _on_node_added_touch(n: Node) -> void:
	if n is BaseButton:
		_enforce_touch_min.call_deferred(n)


func _enforce_touch_min(b: BaseButton) -> void:
	if not is_instance_valid(b) or b.has_meta("touch_exempt"):
		return
	var m: Vector2 = b.custom_minimum_size
	if m.x < TOUCH_MIN or m.y < TOUCH_MIN:
		b.custom_minimum_size = Vector2(maxf(m.x, TOUCH_MIN), maxf(m.y, TOUCH_MIN))
	# Görünüşü değiştirmeden dokunma alanını ~48 dp'ye büyüten görünmez halka
	if not b.has_meta("hit_reg"):
		b.set_meta("hit_reg", true)
		_hit_buttons.append(b)
	if b.get_node_or_null("HitPad") == null:
		var pad: Control = HitPadScript.new()
		pad.name = "HitPad"
		b.add_child(pad, false, Node.INTERNAL_MODE_BACK)


# --- 48 dp dokunma alanı ---

const HitPadScript := preload("res://scripts/HitPad.gd")
## Android'in önerdiği en küçük dokunma alanı.
const HIT_TARGET_DP: float = 48.0
## Masaüstünde/bilinmeyen cihazda referans: 360 dp genişlikli telefon, 720 birim → 48 dp ≈ 96 birim.
const HIT_REF_UNITS: float = 96.0
var _hit_buttons: Array = []
var _hit_blockers: Array = []


## 48 dp'nin görüntü birimi karşılığı. Telefonda ekran yoğunluğundan hesaplanır.
func hit_min_units() -> float:
	if not OS.has_feature("mobile"):
		return HIT_REF_UNITS
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var win: Vector2i = DisplayServer.window_get_size()
	var dpi: int = DisplayServer.screen_get_dpi()
	if win.x <= 0 or dpi <= 0:
		return HIT_REF_UNITS
	var units: float = HIT_TARGET_DP * (float(dpi) / 160.0) * (vp.x / float(win.x))
	return clampf(units, TOUCH_MIN, 120.0)


## Tahta, tepsi gibi sürükleme alanları: dokunma halkaları bunların üstüne taşmaz.
func register_hit_blocker(c: Control) -> void:
	if c != null and not _hit_blockers.has(c):
		_hit_blockers.append(c)


## Bir ekran noktasına hangi düğmenin dokunma halkası sahip? (yoksa null)
## Gerçek düğme alanı ve engel alanları her zaman önceliklidir; halkalar çakışırsa en yakın düğme kazanır.
func hit_owner_at(gp: Vector2) -> BaseButton:
	var best: BaseButton = null
	var best_d: float = INF
	_hit_blockers = _hit_blockers.filter(func(c: Variant) -> bool: return is_instance_valid(c))
	for c in _hit_blockers:
		if (c as Control).is_visible_in_tree() and (c as Control).get_global_rect().has_point(gp):
			return null
	var need: float = hit_min_units()
	var kept: Array = []
	for o in _hit_buttons:
		if not is_instance_valid(o):
			continue
		kept.append(o)
		var b: BaseButton = o
		if not b.is_visible_in_tree():
			continue
		var r: Rect2 = b.get_global_rect()
		if r.has_point(gp):
			best = b if not b.disabled else null
			best_d = -1.0
			continue
		if best_d < 0.0:
			continue
		var pad: Vector2 = Vector2(maxf(0.0, (need - r.size.x) * 0.5), maxf(0.0, (need - r.size.y) * 0.5))
		if not r.grow_individual(pad.x, pad.y, pad.x, pad.y).has_point(gp):
			continue
		var d: float = Vector2(maxf(0.0, maxf(r.position.x - gp.x, gp.x - r.end.x)), maxf(0.0, maxf(r.position.y - gp.y, gp.y - r.end.y))).length()
		if d < best_d:
			best_d = d
			best = b
	_hit_buttons = kept
	return best


## Lig/klan rakiplerinin gerçek oyuncu olmadığını dürüstçe söyleyen sade not satırı.
func make_bot_notice(txt: String) -> Label:
	var l := make_label(localize(txt), 15, "text_dim", true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.name = "BotNotice"
	return l


## Uzun metin (ör. Rusça/Almanca) kesilmesin: yazı sığana kadar punto küçülür
## (en az min_size). Boyut değişince kendini yeniler. Button ve Label için.
func autofit_text(ctrl: Control, base_size: int, min_size: int = 13) -> void:
	if ctrl == null:
		return
	ctrl.set_meta("fit_base", base_size)
	ctrl.set_meta("fit_min", min_size)
	if not ctrl.has_meta("fit_hooked"):
		ctrl.set_meta("fit_hooked", true)
		ctrl.resized.connect(_refit_text.bind(ctrl))
	_refit_text(ctrl)


func fit_font_size(ctrl: Control, txt: String, avail_w: float, base_size: int, min_size: int) -> int:
	var font: Font = ctrl.get_theme_font("font")
	if font == null or avail_w <= 1.0 or txt == "":
		return base_size
	var fs: int = base_size
	while fs > min_size:
		var w: float = 0.0
		for line in txt.split("
"):
			w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		if w <= avail_w:
			break
		fs -= 1
	return fs


func _refit_text(ctrl: Control) -> void:
	if not is_instance_valid(ctrl):
		return
	var txt: String = ""
	var avail: float = ctrl.size.x
	if ctrl is Button:
		var b: Button = ctrl
		txt = b.text
		var sb: StyleBox = b.get_theme_stylebox("normal")
		if sb != null:
			avail -= sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)
		if b.icon != null:
			var iw: float = float(b.icon.get_width())
			var maxw: int = b.get_theme_constant("icon_max_width")
			if maxw > 0:
				iw = minf(iw, float(maxw))
			avail -= iw + float(b.get_theme_constant("h_separation"))
	elif ctrl is Label:
		txt = (ctrl as Label).text
	else:
		return
	var fs: int = fit_font_size(ctrl, txt, avail - 2.0, int(ctrl.get_meta("fit_base", 20)), int(ctrl.get_meta("fit_min", 13)))
	if ctrl.get_theme_font_size("font_size") != fs:
		ctrl.add_theme_font_size_override("font_size", fs)


func _detect_device_lang() -> String:
	var sys_l: String = OS.get_locale_language().to_lower()
	if LOCALES.has(sys_l):
		return sys_l
	return "en"


func _load_accessibility_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		colorblind_mode = bool(cfg.get_value("accessibility", "colorblind_mode", false))
		var rm_v: Variant = cfg.get_value("accessibility", "reduced_motion", false)
		reduced_motion = bool(rm_v) if typeof(rm_v) in [TYPE_BOOL, TYPE_INT] else false
		dark_mode = bool(cfg.get_value("display", "dark_mode", false))
		appearance_mode = str(cfg.get_value("display", "appearance_mode", "dark" if dark_mode else "light"))
		if not (appearance_mode in ["light", "dark", "midnight"]):
			appearance_mode = "dark" if dark_mode else "light"
		dark_mode = (appearance_mode != "light")
		has_chosen_appearance = bool(cfg.get_value("display", "has_chosen_appearance", false))
		var saved_lang: String = str(cfg.get_value("general", "lang", ""))
		lang = saved_lang if LOCALES.has(saved_lang) else _detect_device_lang()
	else:
		lang = _detect_device_lang()


const LocaleDataScript := preload("res://scripts/LocaleData.gd")

func localize(txt: String) -> String:
	return LocaleDataScript.translate_text(txt, lang)


## Türkçe uyumlu büyük harf dönüşümü: GDScript .to_upper() "i" harfini "I" yapar ("MISTIK");
## Türkçe dilinde "i" -> "İ" ve "ı" -> "I" dönüşümüyle doğru görünüm sağlanır.
func tr_upper(txt: String) -> String:
	if lang == "tr":
		return txt.replace("i", "İ").replace("ı", "I").to_upper()
	return txt.to_upper()


func t(key: String) -> String:
	var tbl: Dictionary = LOCALES.get(lang, LOCALES["en"])
	if tbl.has(key):
		return str(tbl[key])
	return str(LOCALES["en"].get(key, key))


func set_language(new_lang: String) -> void:
	if not LOCALES.has(new_lang) or new_lang == lang:
		return
	lang = new_lang
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("general", "lang", lang)
	cfg.save(SETTINGS_PATH)
	locale_changed.emit(lang)
	theme_changed.emit(GameState.active_theme)


func toggle_language() -> String:
	var idx: int = LANG_ORDER.find(lang)
	var next_code: String = str(LANG_ORDER[(idx + 1) % LANG_ORDER.size()])
	set_language(next_code)
	return lang


func set_appearance_mode(mode: String, mark_chosen: bool = true) -> void:
	if not (mode in ["light", "dark", "midnight"]):
		mode = "light"
	appearance_mode = mode
	dark_mode = (appearance_mode != "light")
	if mark_chosen:
		has_chosen_appearance = true
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("display", "appearance_mode", appearance_mode)
	cfg.set_value("display", "dark_mode", dark_mode)
	cfg.set_value("display", "has_chosen_appearance", has_chosen_appearance)
	cfg.save(SETTINGS_PATH)
	RenderingServer.set_default_clear_color(get_color("bg_deep"))
	theme_changed.emit(get_active_theme_id())


func get_appearance_label() -> String:
	match appearance_mode:
		"dark": return localize("KARANLIK")
		"midnight": return "MIDNIGHT AMOLED"
		_: return localize("AYDINLIK")


func toggle_dark_mode() -> bool:
	var order: Array[String] = ["light", "dark", "midnight"]
	var idx: int = order.find(appearance_mode)
	set_appearance_mode(order[(idx + 1) % order.size()], true)
	return dark_mode


## Pastel temalardaki buton/kart zemin rengi (variant: emerald, purple, amber_solid, danger); yoksa fallback.
func variant_bg(variant: String, fallback: Color) -> Color:
	var v: Dictionary = get_theme_data().get("variants", {})
	return v[variant][0] if v.has(variant) else fallback


## Aydınlık temada okunabilir koyu tonu, koyu temada parlak tonu seçer.
func pick(dark_theme_col: Color, light_theme_col: Color) -> Color:
	return light_theme_col if is_light_theme() else dark_theme_col


func is_light_theme() -> bool:
	return bool(get_theme_data().get("is_light", false))


func toggle_colorblind_mode() -> bool:
	colorblind_mode = not colorblind_mode
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("accessibility", "colorblind_mode", colorblind_mode)
	cfg.save(SETTINGS_PATH)
	theme_changed.emit(GameState.active_theme)
	return colorblind_mode


func toggle_reduced_motion() -> bool:
	reduced_motion = not reduced_motion
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("accessibility", "reduced_motion", reduced_motion)
	cfg.save(SETTINGS_PATH)
	return reduced_motion




func _make_cjk_fallback_font() -> SystemFont:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray([
		"Noto Sans CJK JP", "Noto Sans CJK KR", "Noto Sans CJK SC",
		"Noto Sans", "Roboto", "Malgun Gothic", "Yu Gothic UI",
		"Microsoft YaHei", "Segoe UI", "sans-serif"
	])
	sf.multichannel_signed_distance_field = false
	return sf


func _setup_fonts() -> void:
	var cjk_fb: SystemFont = _make_cjk_fallback_font()
	font_body = _load_font(FONT_BODY_PATH, 650)
	font_display = _load_font(FONT_DISPLAY_PATH, 900)
	if font_body != null:
		font_body.fallbacks = [cjk_fb]
	if font_display != null:
		font_display.fallbacks = [font_body, cjk_fb] if font_body != null else [cjk_fb]
	if font_body != null:
		var t := Theme.new()
		t.default_font = font_body
		get_tree().root.theme = t


func _load_font(path: String, weight: int) -> Font:
	if not ResourceLoader.exists(path):
		return null
	var base: Font = load(path)
	if base == null:
		return null
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return fv


func is_full_color_icon(icon_name: String) -> bool:
	return ART_ICONS.has(icon_name) or ResourceLoader.exists(ICON_DIR + icon_name + ".svg")


func get_art(art_name: String) -> Texture2D:
	var cache_key: String = "art:" + art_name
	if _icon_cache.has(cache_key):
		return _icon_cache[cache_key]
	var path: String = ART_DIR + art_name + ".png"
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_icon_cache[cache_key] = tex
	return tex


## İkon dokusunu döndürür: resimli PNG varsa tam renkli onu, yoksa SVG çizgi ikonu.
func get_icon(icon_name: String) -> Texture2D:
	if ART_ICONS.has(icon_name):
		var art_tex: Texture2D = get_art(str(ART_ICONS[icon_name]))
		if art_tex != null:
			return art_tex
	if _icon_cache.has(icon_name):
		return _icon_cache[icon_name]
	var path: String = ICON_DIR + icon_name + ".svg"
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_icon_cache[icon_name] = tex
	return tex


func make_icon(icon_name: String, px: int = 22, col_key_or_color: Variant = "gold_light") -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = get_icon(icon_name)
	tr.custom_minimum_size = Vector2(px, px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_full_color_icon(icon_name):
		tr.modulate = Color.WHITE
	else:
		tr.modulate = _resolve_color(col_key_or_color, get_color("gold_light"))
	return tr


## Oyma taş başlık (Cinzel varsa onunla).
func make_title(txt: String, font_sz: int = 28, col_key_or_color: Variant = "gold_light", centered: bool = true) -> Label:
	var l := make_label(txt, font_sz, col_key_or_color, centered)
	if font_display != null:
		l.add_theme_font_override("font", font_display)
	return l


## Altın sayacı: [madeni para ikonu] 420 — altın çerçeveli hap.
func make_coin_pill(amount: int, font_sz: int = 17) -> Dictionary:
	var td: Dictionary = get_theme_data()
	var panel := PanelContainer.new()
	var sb := make_card_style(td["card_bg"], td["border_gold"], 14, 10, 4)
	sb.border_width_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var coin := make_icon("coin", 20, Color.WHITE)
	hb.add_child(coin)
	var lbl := make_label(str(amount), font_sz, "gold_light")
	hb.add_child(lbl)
	panel.add_child(hb)
	return {"panel": panel, "label": lbl}


func _resolve_color(v: Variant, fallback: Color) -> Color:
	if typeof(v) == TYPE_COLOR:
		return v
	if typeof(v) == TYPE_STRING and str(v) != "":
		return get_color(str(v))
	return fallback


func _free_theme_id_for_mode() -> String:
	match appearance_mode:
		"dark": return "pastel_dark"
		"midnight": return "pastel_midnight"
		_: return "pastel_light"


func get_active_theme_id() -> String:
	var tid: String = GameState.active_theme
	if FREE_THEME_IDS.has(tid) or not THEMES.has(tid):
		return _free_theme_id_for_mode()
	return tid


func get_theme_data(theme_id: String = "") -> Dictionary:
	var use_id: String = theme_id if theme_id != "" else get_active_theme_id()
	if use_id in ["pastel_light", "pastel_dark", "pastel_midnight"]:
		use_id = _free_theme_id_for_mode()
	if THEMES.has(use_id):
		return THEMES[use_id]
	return THEMES["pastel_light"]


func get_color(key: String) -> Color:
	var td: Dictionary = get_theme_data()
	if td.has(key):
		return td[key]
	return Color("#F3EFE6")


func apply_theme(theme_id: String) -> void:
	if not THEMES.has(theme_id):
		return
	GameState.active_theme = "pastel_light" if FREE_THEME_IDS.has(theme_id) else theme_id
	GameState.save_game()
	RenderingServer.set_default_clear_color(get_color("bg_deep"))
	_setup_fonts()
	theme_changed.emit(theme_id)


## Kalın yuvarlatılmış kenarlı, alt gölgeli (3D tok hissiyatlı) ortak kart stili üretir.
func make_card_style(
	bg_col: Color = Color(0, 0, 0, 0),
	border_col: Color = Color(0, 0, 0, 0),
	corner_radius: int = 16,
	pad_h: int = 16,
	pad_v: int = 12
) -> StyleBoxFlat:
	var td: Dictionary = get_theme_data()
	var use_bg: Color = td["card_bg"] if bg_col.a == 0.0 else bg_col
	var use_border: Color = td["border_gold"] if border_col.a == 0.0 else border_col

	var sb := StyleBoxFlat.new()
	sb.bg_color = use_bg
	sb.border_color = use_border
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(corner_radius)
	# Hamur temasında sıradan kartlar tombul: yan çizgi yok, altta kendi renginin koyusu
	if bool(td.get("clay", false)) and use_border == td["border_stone"]:
		sb.border_color = use_bg.darkened(0.12)
		sb.border_width_left = 0
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.set_corner_radius_all(corner_radius)
	sb.shadow_color = Color(0, 0, 0, float(td.get("shadow_a", 0.42)))
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v + 2
	return sb


func make_card_panel(gold_border: bool = false, pad_h: int = 16, pad_v: int = 12) -> PanelContainer:
	var td: Dictionary = get_theme_data()
	var b_col: Color = td["border_gold"] if gold_border else td["border_stone"]
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", make_card_style(td["card_bg"], b_col, 16, pad_h, pad_v))
	return pc


# Sadece aynı temadaki eş görünümlü düğmelerin değiştirilmeyen kaynaklarını paylaş.
var _button_style_cache := {}
var _button_style_theme := ""


const ACTION_ENAMEL := {
	"emerald": Color("#168668"), "amber_solid": Color("#F2B84F"),
	"purple": Color("#6553A1"), "danger": Color("#AF4858")
}
const BUTTON_PLATE := preload("res://assets/icons/market_button.svg")


func _button_styles(td: Dictionary, bg_col: Color, border_col: Color, corner_radius: int, is_icon_only: bool) -> Dictionary:
	var theme_id := get_active_theme_id()
	if theme_id != _button_style_theme or _button_style_cache.size() >= 64:
		_button_style_theme = theme_id
		_button_style_cache.clear()
	var key := Vector4i(bg_col.to_rgba32(), border_col.to_rgba32(), corner_radius, int(is_icon_only))
	if _button_style_cache.has(key):
		return _button_style_cache[key]
	var colors := {"normal": bg_col, "hover": bg_col.lightened(0.1), "pressed": bg_col.darkened(0.1), "disabled": td["card_dark"]}
	var styles := {}
	for state in colors:
		var plate := StyleBoxTexture.new()
		plate.texture = BUTTON_PLATE
		plate.modulate_color = colors[state]
		var bevel := clampf(corner_radius * 0.65, 6.0, 14.0)
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			plate.set_texture_margin(side, 15.0)
		plate.content_margin_left = maxf(bevel, 8.0 if is_icon_only else 14.0)
		plate.content_margin_right = plate.content_margin_left
		plate.content_margin_top = 11.0 if state == "pressed" else 7.0
		plate.content_margin_bottom = 7.0 if state == "pressed" else 11.0
		styles[state] = plate
	_button_style_cache[key] = styles
	return styles


## Tok 3B görünümlü, basıldığında hafif küçülme Tween animasyonlu ortak buton üretir.
func make_button(
	text_val: String,
	font_sz: int = 20,
	variant: String = "gold",
	corner_radius: int = 14,
	icon_name: String = ""
) -> Button:
	var td: Dictionary = get_theme_data()
	var bg_col: Color = td["card_bg"]
	var border_col: Color = td["border_gold"]
	var txt_col: Color = td["text_main"]

	match variant:
		"gold":
			bg_col = td["card_bg"].lightened(0.04)
			border_col = td["border_gold"]
			txt_col = td["gold_light"]
		"stone":
			bg_col = td["card_bg"]
			border_col = td["border_stone"]
			txt_col = td["text_main"]
		"emerald":
			bg_col = Color("#1F3B31")
			border_col = Color("#5BB89A")
			txt_col = Color("#E8F2EE")
		"purple":
			bg_col = Color("#282236")
			border_col = Color("#9B82C4")
			txt_col = Color("#ECE8F5")
		"amber_solid":
			bg_col = Color("#362C1B")
			border_col = Color("#C4A874")
			txt_col = Color("#EFE4CC")
		"danger":
			bg_col = Color("#301F22")
			border_col = Color("#C97A7A")
			txt_col = Color("#F2DFDF")
	# Pastel temalar kendi buton renklerini taşır
	var tv: Dictionary = td.get("variants", {})
	if tv.has(variant):
		bg_col = tv[variant][0]
		border_col = tv[variant][1]
		txt_col = tv[variant][2]

	if ACTION_ENAMEL.has(variant):
		bg_col = bg_col.lerp(ACTION_ENAMEL[variant], 0.76)
		txt_col = Color("#32230F") if variant == "amber_solid" else Color("#FFFFFF")
		border_col = txt_col

	var b := Button.new()
	b.text = localize(text_val)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", txt_col)
	b.add_theme_color_override("font_hover_color", txt_col)
	b.add_theme_color_override("font_pressed_color", txt_col)
	b.add_theme_color_override("font_disabled_color", td["text_dim"])

	var styles := _button_styles(td, bg_col, border_col, corner_radius, b.text == "" and icon_name != "")
	for state in styles:
		b.add_theme_stylebox_override(state, styles[state])

	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	if icon_name != "":
		b.icon = get_icon(icon_name)
		var is_art: bool = is_full_color_icon(icon_name)
		b.add_theme_constant_override("icon_max_width", int(font_sz * (1.45 if is_art else 1.22)))
		if b.text == "":
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.add_theme_constant_override("h_separation", 0)
		else:
			b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_constant_override("h_separation", 8)
		var icon_col: Color = Color.WHITE if is_art else (border_col if variant in ["emerald", "purple"] else txt_col)
		for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(state, icon_col)
		b.add_theme_color_override("icon_disabled_color", Color(0.65, 0.65, 0.65, 0.72) if is_art else Color(0.55, 0.60, 0.58, 0.65))

	attach_press_tween(b)
	return b


## Tüm ekranlarda aynı tip, konum ve boyutta tutarlı geri butonu üretir.
func make_back_button(on_press: Callable = Callable()) -> Button:
	var btn := make_button("", 22, "stone", 18, "back")
	btn.custom_minimum_size = Vector2(64, 54)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if on_press.is_valid():
		btn.pressed.connect(func() -> void:
			AudioManager.play_sfx("ui_click")
			on_press.call()
		)
	return btn


func attach_press_tween(btn: Button) -> void:
	btn.resized.connect(func() -> void:
		btn.pivot_offset = Vector2(btn.size.x * 0.5, btn.size.y * 0.82)
	)
	btn.button_down.connect(func() -> void:
		if btn.disabled or not btn.is_inside_tree() or reduced_motion:
			return
		var prev_tw: Variant = btn.get_meta("_press_tw") if btn.has_meta("_press_tw") else null
		if prev_tw is Tween and (prev_tw as Tween).is_valid():
			(prev_tw as Tween).kill()
		# Fiziksel 3B tuş hissi: alt gölge dudağına doğru hafifçe çöker
		btn.pivot_offset = Vector2(btn.size.x * 0.5, btn.size.y * 0.82)
		var tw := btn.create_tween()
		btn.set_meta("_press_tw", tw)
		tw.tween_property(btn, "scale", Vector2(0.96, 0.92), 0.055).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.button_up.connect(func() -> void:
		if not btn.is_inside_tree() or reduced_motion:
			btn.scale = Vector2.ONE
			return
		var prev_tw: Variant = btn.get_meta("_press_tw") if btn.has_meta("_press_tw") else null
		if prev_tw is Tween and (prev_tw as Tween).is_valid():
			(prev_tw as Tween).kill()
		btn.pivot_offset = Vector2(btn.size.x * 0.5, btn.size.y * 0.82)
		var tw := btn.create_tween()
		btn.set_meta("_press_tw", tw)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)


func make_label(
	txt: String,
	font_sz: int = 20,
	col_key_or_color: Variant = null,
	centered: bool = false
) -> Label:
	var l := Label.new()
	l.text = localize(txt)
	l.add_theme_font_size_override("font_size", font_sz)
	var use_col: Color = get_color("text_main")
	if typeof(col_key_or_color) == TYPE_COLOR:
		use_col = col_key_or_color
	elif typeof(col_key_or_color) == TYPE_STRING and str(col_key_or_color) != "":
		use_col = get_color(str(col_key_or_color))
	l.add_theme_color_override("font_color", use_col)
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Tüm sahnelerde çentik / durum çubuğu / alt navigasyon boşluğunu güvenli uygular.
## Hesap tek yerde: scripts/SafeArea.gd. Ekran boyutu/yönü değişince kendini yeniler.
func apply_safe_area_margins(
	margin: MarginContainer,
	base_left: int = 24,
	base_top: int = 24,
	base_right: int = 24,
	base_bottom: int = 22
) -> void:
	if margin == null:
		return
	SafeAreaScript.apply(margin, base_left, base_top, base_right, base_bottom)
	margin.set_meta("safe_base", [base_left, base_top, base_right, base_bottom])
	if margin.is_inside_tree() and not margin.has_meta("safe_hooked"):
		margin.set_meta("safe_hooked", true)
		var vp: Viewport = margin.get_viewport()
		var cb := func() -> void:
			if is_instance_valid(margin) and margin.is_inside_tree():
				var b: Array = margin.get_meta("safe_base", [24, 24, 24, 22])
				SafeAreaScript.apply(margin, int(b[0]), int(b[1]), int(b[2]), int(b[3]))
		vp.size_changed.connect(cb)
		margin.tree_exiting.connect(func() -> void:
			if is_instance_valid(vp) and vp.size_changed.is_connected(cb):
				vp.size_changed.disconnect(cb)
		)


const TouchScrollHelperScript := preload("res://scripts/TouchScrollHelper.gd")

var _transition_layer: CanvasLayer = null
var _transition_rect: ColorRect = null
var _transitioning: bool = false
var _fx_ui_layer: CanvasLayer = null


static func was_recent_scroll_drag(window_ms: int = 120) -> bool:
	return TouchScrollHelperScript.was_recent_drag(window_ms)


var _tabular_font_cache: Dictionary = {}


## Rakamları sabit genişlikli (tabular / tnum) ve ince koyu konturlu yapar (skor, altın, fiyat).
func apply_tabular_num(lbl: Label, outline_sz: int = 3) -> Label:
	if lbl == null:
		return lbl
	var base_f: Font = lbl.get_theme_font("font")
	if base_f == null:
		base_f = font_body
	if base_f != null:
		var fid: int = base_f.get_instance_id()
		var tf: FontVariation = _tabular_font_cache.get(fid, null)
		if tf == null:
			tf = FontVariation.new()
			tf.base_font = base_f
			tf.opentype_features = {"tnum": 1}
			_tabular_font_cache[fid] = tf
		lbl.add_theme_font_override("font", tf)
	if outline_sz > 0:
		lbl.add_theme_color_override("font_outline_color", Color("#07101C"))
		lbl.add_theme_constant_override("outline_size", outline_sz)
		lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.48))
		lbl.add_theme_constant_override("shadow_offset_y", 2)
	return lbl


## Yarı-gerçekçi metalik kalıntı madalyonu içinde ikon döndürür (Ana Menü ve Pazar tek malzeme dili).
func make_relic_medallion(icon_name: String, box_sz: int = 44, icon_sz: int = 24, rim_col: Color = Color("#D8B058"), icon_tint: Variant = "gold_light") -> PanelContainer:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.custom_minimum_size = Vector2(box_sz, box_sz)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#112136").lerp(rim_col.darkened(0.68), 0.35)
	sb.border_color = rim_col
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 2)
	box.add_theme_stylebox_override("panel", sb)

	var deco := Control.new()
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(func() -> void:
		var sz := deco.size
		if sz.x < 10.0:
			return
		var c := sz * 0.5
		deco.draw_circle(c, sz.x * 0.42, Color(rim_col.r, rim_col.g, rim_col.b, 0.16))
		deco.draw_circle(c, sz.x * 0.25, Color(1.0, 0.98, 0.90, 0.10))
		deco.draw_rect(Rect2(3.0, 2.0, sz.x - 6.0, maxf(3.0, sz.y * 0.18)), Color(1.0, 1.0, 1.0, 0.14), true)
		deco.draw_rect(Rect2(3.0, sz.y - 5.0, sz.x - 6.0, 3.0), Color(0.0, 0.0, 0.0, 0.28), true)
	)
	box.add_child(deco)

	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := make_icon(icon_name, icon_sz, icon_tint)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(ic)
	box.add_child(cc)
	return box


## ScrollContainer'a parmakla basılı tutup aşağı/yukarı sürükleme (ve kaydırma çubuğunu gizleme) ekler.
func enable_touch_scroll(scroll: ScrollContainer) -> void:
	if scroll == null or not is_instance_valid(scroll):
		return
	if scroll.has_meta("touch_scroll_enabled"):
		return
	scroll.set_meta("touch_scroll_enabled", true)
	var helper: Node = TouchScrollHelperScript.new()
	scroll.add_child(helper)
	scroll.set_meta("_touch_scroll_helper", helper)
	helper.call("attach", scroll)


## ScrollContainer ve TouchScrollHelper iç sayacını aynı dikey konuma eşler (en üste atmayı önler).
func sync_touch_scroll(scroll: ScrollContainer, target_y: int) -> void:
	if scroll == null or not is_instance_valid(scroll):
		return
	var helper: Variant = scroll.get_meta("_touch_scroll_helper", null)
	if helper != null and is_instance_valid(helper) and helper.has_method("set_scroll_vertical"):
		helper.call("set_scroll_vertical", target_y)
	else:
		scroll.scroll_vertical = maxi(0, target_y)


## Ödül kartının herhangi bir yerine dokunarak ödülü almayı sağlar (15px sürükleme korumalı).
func bind_card_tap(card: Control, on_tap: Callable, drag_threshold_px: float = 15.0) -> void:
	if card == null or not is_instance_valid(card):
		return
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_set_card_children_pass(card)
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if not (ev is InputEventMouseButton):
			return
		var mb: InputEventMouseButton = ev
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed and not mb.is_echo():
			card.set_meta("_card_tap_start", mb.position)
			return
		if mb.pressed:
			return
		var start_v: Variant = card.get_meta("_card_tap_start", Vector2.INF)
		card.set_meta("_card_tap_start", Vector2.INF)
		if not (start_v is Vector2) or (start_v as Vector2) == Vector2.INF:
			return
		if mb.canceled or was_recent_scroll_drag():
			return
		if mb.position.distance_to(start_v as Vector2) > drag_threshold_px:
			return
		if not Rect2(Vector2.ZERO, card.size).has_point(mb.position):
			return
		var now_ms: int = Time.get_ticks_msec()
		if now_ms - int(card.get_meta("_card_tap_last_ms", -1000)) < 220:
			return
		card.set_meta("_card_tap_last_ms", now_ms)
		card.accept_event()
		if on_tap.is_valid():
			on_tap.call()
	)


func _set_card_children_pass(root_ctrl: Control) -> void:
	for ch in root_ctrl.get_children():
		if ch is BaseButton or ch is LineEdit or ch is TextEdit:
			continue
		if ch is Control:
			(ch as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
			_set_card_children_pass(ch as Control)


## Panel/modal arkasındaki boş karartılmış alana dokununca pencereyi kapatır;
## kartın (dialog) içine dokunulduğunda kapanmaz ve touch/mouse çift tetiklemeyi engeller.
func bind_backdrop_close(backdrop: Control, dialog: Control, on_close: Callable) -> void:
	if backdrop == null or not is_instance_valid(backdrop):
		return
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	if dialog != null and is_instance_valid(dialog):
		dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		var tapped: bool = false
		var tap_pos := Vector2.ZERO
		if ev is InputEventScreenTouch:
			var st: InputEventScreenTouch = ev
			if st.pressed:
				tapped = true
				tap_pos = backdrop.get_global_transform() * st.position
		elif ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not mb.is_echo():
				tapped = true
				tap_pos = backdrop.get_global_transform() * mb.position
		if not tapped:
			return
		var now_ms: int = Time.get_ticks_msec()
		if now_ms - int(backdrop.get_meta("_last_bd_close_ms", -1000)) < 260:
			return
		if dialog != null and is_instance_valid(dialog) and dialog.get_global_rect().has_point(tap_pos):
			return
		backdrop.set_meta("_last_bd_close_ms", now_ms)
		backdrop.accept_event()
		if on_close.is_valid():
			on_close.call()
	)


## Tüm panellerde ortak, yumuşak açılış animasyonu (reduced_motion ve headless uyumlu).
func animate_modal_open(dialog: Control, backdrop: Control = null) -> void:
	if dialog == null or not is_instance_valid(dialog):
		return
	if DisplayServer.get_name() == "headless" or reduced_motion:
		dialog.scale = Vector2.ONE
		dialog.modulate.a = 1.0
		if backdrop != null and is_instance_valid(backdrop):
			backdrop.modulate.a = 1.0
		return
	dialog.pivot_offset = dialog.size * 0.5
	dialog.resized.connect(func() -> void:
		if is_instance_valid(dialog):
			dialog.pivot_offset = dialog.size * 0.5
	, CONNECT_ONE_SHOT)
	dialog.scale = Vector2(0.93, 0.93)
	dialog.modulate.a = 0.0
	var tw := dialog.create_tween()
	tw.set_parallel(true)
	tw.tween_property(dialog, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(dialog, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if backdrop != null and is_instance_valid(backdrop):
		backdrop.modulate.a = 0.0
		tw.tween_property(backdrop, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Sahne geçişlerinde sert ekran kesmesi yerine 0.25s yumuşak kararma/açılma geçişi.
func change_scene_smooth(scene_path: String) -> void:
	if DisplayServer.get_name() == "headless" or reduced_motion:
		get_tree().change_scene_to_file.call_deferred(scene_path)
		return
	if _transitioning:
		return
	_transitioning = true
	if _transition_layer == null or not is_instance_valid(_transition_layer):
		_transition_layer = CanvasLayer.new()
		_transition_layer.layer = 120
		_transition_rect = ColorRect.new()
		_transition_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_transition_rect.modulate.a = 0.0
		_transition_layer.add_child(_transition_rect)
		add_child(_transition_layer)
	_transition_rect.color = get_color("bg_deep")
	_transition_rect.visible = true
	var tw := create_tween()
	tw.tween_property(_transition_rect, "modulate:a", 1.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		get_tree().change_scene_to_file.call_deferred(scene_path)
	)
	tw.tween_interval(0.03)
	tw.tween_property(_transition_rect, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_transition_rect):
			_transition_rect.visible = false
		_transitioning = false
	)


## Sayı etiketini akıcı biçimde count-up animasyonuyla günceller.
func animate_number(lbl: Label, from_val: int, to_val: int, dur: float = 0.35) -> void:
	if lbl == null or not is_instance_valid(lbl):
		return
	if from_val == to_val or DisplayServer.get_name() == "headless" or reduced_motion or not lbl.is_inside_tree():
		lbl.text = str(to_val)
		return
	var prev_tw: Variant = lbl.get_meta("_num_tw") if lbl.has_meta("_num_tw") else null
	if prev_tw is Tween and (prev_tw as Tween).is_valid():
		(prev_tw as Tween).kill()
	var tw := lbl.create_tween()
	lbl.set_meta("_num_tw", tw)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(lbl):
			lbl.text = str(int(round(v)))
	, float(from_val), float(to_val), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Ödül alındığında hedef altın göstergesine doğru uçan küçük altın ikonları üretir.
func spawn_flying_coins(from_global: Vector2, to_global: Vector2, count: int = 5) -> void:
	if DisplayServer.get_name() == "headless" or reduced_motion:
		return
	var tex: Texture2D = get_icon("coin")
	if tex == null:
		return
	if _fx_ui_layer == null or not is_instance_valid(_fx_ui_layer):
		_fx_ui_layer = CanvasLayer.new()
		_fx_ui_layer.layer = 110
		add_child(_fx_ui_layer)
	var n: int = clampi(count, 2, 7)
	for i in range(n):
		var icon := TextureRect.new()
		icon.texture = tex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(26, 26)
		icon.pivot_offset = Vector2(13, 13)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var jitter := Vector2(randf_range(-28.0, 28.0), randf_range(-20.0, 20.0))
		var p0: Vector2 = from_global - Vector2(13, 13) + jitter
		var p1: Vector2 = to_global - Vector2(13, 13)
		var ctrl: Vector2 = p0.lerp(p1, 0.45) + Vector2(randf_range(-55.0, 55.0), -65.0)
		icon.position = p0
		icon.scale = Vector2(0.4, 0.4)
		_fx_ui_layer.add_child(icon)
		var delay: float = float(i) * 0.045
		var tw := icon.create_tween()
		tw.tween_interval(delay)
		tw.tween_property(icon, "scale", Vector2(1.05, 1.05), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(icon):
				return
			var u: float = 1.0 - t
			icon.position = u * u * p0 + 2.0 * u * t * ctrl + t * t * p1
			icon.scale = Vector2.ONE * lerpf(1.0, 0.72, t)
		, 0.0, 1.0, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_callback(icon.queue_free)
