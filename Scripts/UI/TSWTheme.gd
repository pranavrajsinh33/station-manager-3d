class_name TSWTheme
extends RefCounted

# Train Sim World–inspired dark obsidian, hairline border & high-contrast signal palette.
const BG_DEEP := Color("0b0e12ee")
const BG_PANEL := Color("0e1217df")
const BG_CARD := Color("131820eb")
const BG_CARD_ALT := Color("18202aeb")
const BG_RECESSED := Color("0a0d11f2")
const BG_MODAL := Color("0a0e13f7")
const BG_WELCOME := Color("070a0eda")

const BORDER := Color("28323e")
const BORDER_BRIGHT := Color("3b495c")
const BORDER_SUBTLE := Color("ffffff16")

const CYAN := Color("00a8e8")
const CYAN_SOFT := Color("2bb7ff")
const AMBER := Color("f5a623")
const GOLD := Color("ffbe2e")
const GREEN := Color("2ee578")
const GREEN_DARK := Color("0a3d24")
const RED := Color("ff453a")
const RED_DARK := Color("421617")
const BLUE_MUTED := Color("1d2e42")

const TEXT := Color("f2f5f8")
const TEXT_MUTED := Color("8d9bab")
const TEXT_DIM := Color("5a6778")
const INK := Color("0a0e13")

# Reserve red and green for signal aspects and operational warnings.
const PRIORITY := [TEXT, Color("ffda59"), Color("ff995c"), Color("dc9aff"), Color("80baff"), Color("64e4db"), Color("b2bac5")]

static var _fonts := {}

static func _load_font(filename: String) -> Font:
	if _fonts.has(filename):
		return _fonts[filename]
	var path := "res://Assets/Fonts/" + filename
	var font: Font = null
	if ResourceLoader.exists(path):
		var res = ResourceLoader.load(path)
		if res is Font:
			font = res
	if font == null and FileAccess.file_exists(path):
		var f := FontFile.new()
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			f.data = bytes
			font = f
	if font == null:
		font = ThemeDB.fallback_font
	_fonts[filename] = font
	return font

static func ui_regular() -> Font:
	return _load_font("ui_regular.ttf")

static func ui_medium() -> Font:
	return _load_font("ui_medium.ttf")

static func ui_bold() -> Font:
	return _load_font("ui_bold.ttf")

static func mono_regular() -> Font:
	return _load_font("mono_regular.ttf")

static func mono_bold() -> Font:
	return _load_font("mono_bold.ttf")

static func box(bg: Color, border: Color = BORDER, radius := 2, border_w := 1,
		left_accent := 0, accent_color: Color = Color.TRANSPARENT, top_accent := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	if left_accent > 0:
		s.border_width_left = left_accent
	if top_accent > 0:
		s.border_width_top = top_accent
	if left_accent > 0 and top_accent == 0 and accent_color.a > 0.0:
		# StyleBoxFlat uses one border_color, so caller sets border=accent_color when needed.
		s.border_color = accent_color
	elif top_accent > 0 and accent_color.a > 0.0:
		s.border_color = accent_color
	s.set_corner_radius_all(radius)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s

static func panel(accent: Color = BORDER_BRIGHT, top_w := 2, pad_h := 10, pad_v := 6) -> StyleBoxFlat:
	var s := box(BG_PANEL, accent, 2, 1, 0, Color.TRANSPARENT, top_w)
	s.border_color = BORDER
	if top_w > 0 and accent != BORDER:
		s.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s

static func chip(bg: Color, border: Color = BORDER, pad_h := 6, pad_v := 2) -> StyleBoxFlat:
	var s := box(bg, border, 2, 1)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s

static func bar_bg() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("1e2631")
	s.set_corner_radius_all(1)
	return s

static func bar_fill(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(1)
	return s

static func apply_font(control: Control, font: Font, size: int = 0) -> void:
	control.add_theme_font_override("font", font)
	if size > 0:
		control.add_theme_font_size_override("font_size", size)
