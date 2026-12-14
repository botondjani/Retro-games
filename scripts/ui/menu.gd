extends Control
## Főmenü: játékkártyák és hangbeállítások. A felület kódból épül.

const VERSION := "v0.5.0"


func _ready() -> void:
	Audio.play_song("menu")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#141826")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_theme_constant_override("separation", 36)
	add_child(root)

	var title := Label.new()
	title.text = "Retro Games"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	root.add_child(title)

	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 28)
	root.add_child(cards)
	for g: Dictionary in Games.LIST:
		cards.add_child(_card(g))

	var settings := HBoxContainer.new()
	settings.alignment = BoxContainer.ALIGNMENT_CENTER
	settings.add_theme_constant_override("separation", 40)
	root.add_child(settings)
	settings.add_child(_toggle("Hangeffektek", Audio.sfx_on, Audio.set_sfx))
	settings.add_child(_toggle("Zene", Audio.music_on, Audio.set_music))

	var ver := Label.new()
	ver.text = VERSION
	ver.modulate = Color(1, 1, 1, 0.4)
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.position -= Vector2(110, 44)
	add_child(ver)


func _card(g: Dictionary) -> Button:
	var b := Button.new()
	b.name = "Game_" + g.id
	b.text = "%s\n\n%s" % [g.title, g.subtitle]
	b.custom_minimum_size = Vector2(330, 250)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 34)
	for state: String in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = g.color.darkened(0.25 if state == "pressed" else 0.0)
		sb.set_corner_radius_all(28)
		b.add_theme_stylebox_override(state, sb)
	b.pressed.connect(func() -> void:
		Audio.play_sfx(Audio.click)
		Router.open_game(g.id))
	return b


func _toggle(text: String, value: bool, setter: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = value
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_size_override("font_size", 30)
	c.toggled.connect(func(on: bool) -> void:
		setter.call(on)
		Audio.play_sfx(Audio.click))
	return c
