class_name Style
## Közös kinézet: Baloo 2 betűtípus, színek, és a teljes alkalmazásra érvényes Theme (gombok, panelek).

const BG := Color("#120f2e")
const CARD := Color("#211c4d")
const ACCENT := Color("#ffcf3f")
const PINK := Color("#ff4f9a")
const TEXT := Color("#fff8ec")
const MUTED := Color("#a9a3d6")
const BUTTON := Color("#4a3fb0")

static var _fonts := {}
static var _theme: Theme


## A betűtípus adott vastagsággal (400–800).
static func font(weight := 600) -> Font:
	if not _fonts.has(weight):
		var fv := FontVariation.new()
		fv.base_font = load("res://assets/fonts/Baloo2.ttf")
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[weight] = fv
	return _fonts[weight]


## Lekerekített doboz: alsó "élszegéllyel" (3D hatás) és árnyékkal.
static func box(color: Color, radius := 18, edge := 6, shadow := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.border_width_bottom = edge
	sb.border_color = color.darkened(0.45)
	sb.shadow_size = shadow
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_offset = Vector2(0, shadow * 0.4)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8 + edge
	sb.anti_aliasing = true
	return sb


static func button_styles(b: Control, color: Color) -> void:
	b.add_theme_stylebox_override("normal", box(color))
	b.add_theme_stylebox_override("hover", box(color.lightened(0.12)))
	var pressed := box(color.darkened(0.1), 18, 2)
	pressed.content_margin_top = 12  # lenyomva lejjebb ül a felirat
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	var dis := box(Color(color.darkened(0.55), 0.8), 18, 3)
	b.add_theme_stylebox_override("disabled", dis)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## Játékbeli HUD-felirat: félig áttetsző "pirula" háttér, vastag betű, kontúr.
static func hud_label(l: Label) -> void:
	var sb := box(Color(CARD, 0.82), 22, 4)
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	l.add_theme_stylebox_override("normal", sb)
	l.add_theme_font_override("font", font(700))
	l.add_theme_font_size_override("font_size", 28)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 6)


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font(600)
	t.default_font_size = 30
	var probe := Button.new()  # a gombstílusokat egy ideiglenes gombon állítjuk össze
	button_styles(probe, BUTTON)
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(s, "Button", probe.get_theme_stylebox(s))
	probe.free()
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.6))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.75))
	var panel := box(Color(CARD, 0.97), 32, 0, 30)
	panel.border_width_bottom = 0
	panel.set_border_width_all(3)
	panel.border_color = Color("#5b4fd6")
	panel.set_content_margin_all(36)
	t.set_stylebox("panel", "PanelContainer", panel)
	_theme = t
	return t
