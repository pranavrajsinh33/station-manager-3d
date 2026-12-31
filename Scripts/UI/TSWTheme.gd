class_name TSWTheme
extends RefCounted

# Industrial steel-blue blueprint & brushed slate railway operations palette.
const BG_DEEP := Color("141c24f2")
const BG_PANEL := Color("1d2731eb")
const BG_CARD := Color("222d39ef")
const BG_CARD_ALT := Color("293746f0")
const BG_RECESSED := Color("151d26f2")
const BG_MODAL := Color("19222cf7")
const BG_WELCOME := Color("121a22e3")

const BORDER := Color("435567")
const BORDER_BRIGHT := Color("62798f")
const BORDER_SUBTLE := Color("a8c4de1f")

const CYAN := Color("669ec4")
const CYAN_SOFT := Color("92c2e0")
const AMBER := Color("daa64e")
const GOLD := Color("e6bc66")
const GREEN := Color("43b072")
const GREEN_DARK := Color("1d4430")
const RED := Color("d1524a")
const RED_DARK := Color("47201e")
const BLUE_MUTED := Color("2a3e52")

const TEXT := Color("e8eef3")
const TEXT_MUTED := Color("9cb0c2")
const TEXT_DIM := Color("677b8f")
const INK := Color("111820")

# Reserve red and green for signal aspects and operational warnings.
const PRIORITY := [TEXT, Color("ecc468"), Color("e89e64"), Color("c89ce6"), Color("7cb6e6"), Color("66d4cb"), Color("a9b7c4")]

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

static func box(bg: Color, border: Color = BORDER, radius := 3, border_w := 1,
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
	var s := box(BG_PANEL, accent, 4, 1, 0, Color.TRANSPARENT, top_w)
	s.border_color = BORDER_BRIGHT
	if top_w > 0 and accent != BORDER and accent != BORDER_BRIGHT:
		s.border_color = Color(accent.r, accent.g, accent.b, 0.78)
	s.shadow_color = Color(0.03, 0.05, 0.08, 0.48)
	s.shadow_size = 5
	s.shadow_offset = Vector2(0, 2)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s

static func chip(bg: Color, border: Color = BORDER, pad_h := 6, pad_v := 2) -> StyleBoxFlat:
	var s := box(bg, border, 3, 1)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s

static func bar_bg() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("161f28")
	s.border_color = Color("394b5c")
	s.set_border_width_all(1)
	s.set_corner_radius_all(2)
	return s

static func bar_fill(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(2)
	return s

static func apply_font(control: Control, font: Font, size: int = 0) -> void:
	control.add_theme_font_override("font", font)
	if size > 0:
		control.add_theme_font_size_override("font_size", size)
