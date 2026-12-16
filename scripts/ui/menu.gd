extends Control
## Főmenü: szintwave háttér, illusztrált játékkártyák és hangbeállítások. A felület kódból épül.

const VERSION := "v0.10.3"

var _bg: ColorRect


func _ready() -> void:
	Audio.play_song("menu")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg = ColorRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/synthwave.gdshader")
	_bg.material = mat
	add_child(_bg)
	_bg.resized.connect(func() -> void: mat.set_shader_parameter("size", _bg.size))

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_theme_constant_override("separation", 26)
	add_child(root)

	var title := Label.new()
	title.text = "RETRO GAMES"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", Style.font(800))
	title.add_theme_font_size_override("font_size", 96)
	title.add_theme_color_override("font_color", Style.ACCENT)
	title.add_theme_color_override("font_outline_color", Color("#3a0f4f"))
	title.add_theme_constant_override("outline_size", 22)
	title.add_theme_color_override("font_shadow_color", Color(1, 0.3, 0.6, 0.55))
	title.add_theme_constant_override("shadow_offset_y", 8)
	title.add_theme_constant_override("shadow_offset_x", 0)
	root.add_child(title)

	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 30)
	root.add_child(cards)
	for i in Games.LIST.size():
		var c := _card(Games.LIST[i])
		cards.add_child(c)
		c.modulate.a = 0.0
		create_tween().tween_property(c, "modulate:a", 1.0, 0.35).set_delay(0.08 * i)

	var settings := HBoxContainer.new()
	settings.alignment = BoxContainer.ALIGNMENT_CENTER
	settings.add_theme_constant_override("separation", 24)
	root.add_child(settings)
	settings.add_child(_toggle("Hangeffektek", Audio.sfx_on, Audio.set_sfx))
	settings.add_child(_toggle("Zene", Audio.music_on, Audio.set_music))

	var ver := Label.new()
	ver.text = VERSION
	ver.add_theme_color_override("font_color", Color(Style.MUTED, 0.6))
	ver.add_theme_font_size_override("font_size", 22)
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.position -= Vector2(100, 40)
	add_child(ver)
	if Router.crash_report != "" and DisplayServer.get_name() != "headless":
		var rep := Router.crash_report
		Router.crash_report = ""
		var holder := []  # a gomb a később létrejövő panelt zárja be
		holder.append(GamePanel.make(self, "Hibajelentés", "Legutóbb a játék leállt. Küldj erről képernyőképet!\n\n" + rep,
			[["Rendben", func() -> void: holder[0].queue_free()]]))
		var labels: Array = holder[0].find_children("*", "Label", true, false)  # [cím, szöveg]: a jelentés kisebb betűvel, hogy kiférjen
		labels[1].add_theme_font_size_override("font_size", 18)


func _card(g: Dictionary) -> Button:
	var b := Button.new()
	b.name = "Game_" + g.id
	b.custom_minimum_size = Vector2(340, 330)
	b.focus_mode = Control.FOCUS_NONE
	var col: Color = g.color
	for st: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := Style.box(Color("#1d1846", 0.92), 30, 8 if st.ends_with("pressed") == false else 3, 24)
		sb.border_color = col.darkened(0.3)
		sb.border_width_left = 3
		sb.border_width_right = 3
		sb.border_width_top = 3
		b.add_theme_stylebox_override(st, sb)
	var art := CardArt.new()
	art.id = g.id
	art.title = g.title
	art.subtitle = g.subtitle
	art.color = col
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(art)
	# A kép a lekerekített keretbe vágva: a maszk rajza adja a vágóformát.
	var mask := Mask.new()
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.position = Vector2(16, 16)
	mask.size = Vector2(b.custom_minimum_size.x - 32, 200)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(mask)
	var scene := CardScene.new()
	scene.id = g.id
	scene.color = col
	scene.size = mask.size
	scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.add_child(scene)
	var border := Border.new()
	border.color = col
	border.position = mask.position
	border.size = mask.size
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(border)
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	b.button_down.connect(func() -> void: create_tween().tween_property(b, "scale", Vector2(0.95, 0.95), 0.08))
	b.button_up.connect(func() -> void: create_tween().tween_property(b, "scale", Vector2.ONE, 0.12))
	b.pressed.connect(func() -> void:
		Audio.play_sfx(Audio.click)
		Router.open_game(g.id))
	return b


## Kapcsoló "pirula" gomb: BE állásban színes, KI állásban halvány.
func _toggle(text: String, value: bool, setter: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = value
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(300, 64)
	b.add_theme_font_size_override("font_size", 28)
	var paint := func(on: bool) -> void:
		b.text = "%s: %s" % [text, "BE" if on else "KI"]
		Style.button_styles(b, Color("#2fae7a") if on else Color("#3b3570"))
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			(b.get_theme_stylebox(st) as StyleBoxFlat).set_corner_radius_all(32)
		b.add_theme_color_override("font_pressed_color", Style.TEXT)
		b.add_theme_color_override("font_hover_pressed_color", Style.TEXT)
		b.add_theme_color_override("font_color", Style.TEXT if on else Style.MUTED)
	paint.call(value)
	b.toggled.connect(func(on: bool) -> void:
		paint.call(on)
		setter.call(on)
		Audio.play_sfx(Audio.click))
	return b


## A kártya felirata.
class CardArt extends Control:
	var id := ""
	var title := ""
	var subtitle := ""
	var color := Color.WHITE

	func _draw() -> void:
		Gfx.text(self, Vector2(0, 264), title, 40, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		draw_string(Style.font(600), Vector2(0, 300), subtitle, HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Style.MUTED)


class Mask extends Control:
	func _draw() -> void:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(20)
		sb.anti_aliasing = true
		draw_style_box(sb, Rect2(Vector2.ZERO, size))


class Border extends Control:
	var color := Color.WHITE

	func _draw() -> void:
		var edge := StyleBoxFlat.new()
		edge.draw_center = false
		edge.set_corner_radius_all(20)
		edge.set_border_width_all(4)
		edge.border_color = color.lightened(0.15)
		edge.anti_aliasing = true
		draw_style_box(edge, Rect2(Vector2.ZERO, size))


## A kártya animált illusztrációja.
class CardScene extends Control:
	var id := ""
	var color := Color.WHITE
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var art := Rect2(Vector2.ZERO, size)
		draw_rect(art, color.darkened(0.45))
		match id:
			"ball": _ball(art)
			"cave": _cave(art)
			"chain": _chain(art)

	func _ball(r: Rect2) -> void:
		draw_texture_rect(Gfx.vgradient(Color("#4fb3ff"), Color("#bfe9ff")), r, false)
		Gfx.draw_glow(self, r.position + Vector2(r.size.x - 50, 46), 60, Color(1, 0.95, 0.6, 0.8))
		draw_circle(r.position + Vector2(r.size.x - 50, 46), 22, Color("#fff2a8"))
		var ground := r.end.y - 34
		draw_circle(Vector2(r.position.x + 60, ground + 70), 110, Color("#5cbf4a"))
		draw_circle(Vector2(r.end.x - 40, ground + 90), 120, Color("#49a83c"))
		draw_rect(Rect2(r.position.x + 4, ground, r.size.x - 8, 30), Color("#7a4a2b"))
		draw_rect(Rect2(r.position.x + 4, ground, r.size.x - 8, 9), Color("#6fd650"))
		var bounce := absf(sin(t * 3.0))
		var bx := r.position.x + r.size.x * 0.42
		var by := ground - 34 - bounce * 90
		draw_set_transform(Vector2(bx, ground + 2), 0, Vector2(1.0 - bounce * 0.4, 0.3))
		draw_circle(Vector2.ZERO, 30, Color(0, 0, 0, 0.25))
		draw_set_transform(Vector2.ZERO)
		Gfx.draw_sphere(self, Vector2(bx, by), 34, Color("#e8352c"))

	func _cave(r: Rect2) -> void:
		var inner := r
		draw_rect(inner, Color("#1b130d"))
		var tex := Gfx.tile(Color("#5a4632"), 48, 0.35, 7, 0.25)
		for i in 7:
			draw_texture_rect(tex, Rect2(inner.position.x + i * 48, inner.end.y - 48, 48, 48), false)
			if i % 3 != 1:
				draw_texture_rect(tex, Rect2(inner.position.x + i * 48, inner.position.y, 48, 48), false)
		var c := inner.get_center() + Vector2(0, -6 + sin(t * 2.0) * 6)
		Gfx.draw_glow(self, c, 110, Color(0.75, 0.3, 1.0, 0.7))
		Gfx.draw_gem(self, c, 44, Color("#b34dff"))
		Gfx.draw_sphere(self, Vector2(inner.position.x + 56, inner.end.y - 76), 28, Color("#8a8f99"), 0.4)
		var s := 0.5 + 0.5 * sin(t * 5.0)
		Gfx.draw_sparkle(self, c + Vector2(26, -30), 10 * s)

	func _chain(r: Rect2) -> void:
		var inner := r
		draw_texture_rect(Gfx.tile(Color("#c9a36a"), 64, 0.18, 3, 0.0, 0.05), inner, true)
		var cols := [Color("#e8352c"), Color("#3f8cff"), Color("#ffd23f"), Color("#36c46b"), Color("#b34dff")]
		var path := func(u: float) -> Vector2:
			return inner.position + Vector2(u * inner.size.x, inner.size.y * 0.42 + sin(u * 7.0) * 38)
		for k in 60:  # vájat
			draw_circle(path.call(k / 59.0), 21, Color(0.35, 0.22, 0.1, 0.45))
		var off := fmod(t * 0.06, 0.1)
		for i in 10:
			var u := off + i * 0.1 - 0.05
			if u < 0.02 or u > 0.98:
				continue
			Gfx.draw_sphere(self, path.call(u), 18, cols[(i * 3) % 5])
		var sh := inner.position + Vector2(inner.size.x * 0.5, inner.size.y - 30)
		Gfx.draw_sphere(self, sh, 30, Color("#2f9e57"), 0.6)
		Gfx.draw_sphere(self, sh + Vector2(0, -24), 14, Color("#ffd23f"))
