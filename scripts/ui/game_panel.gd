class_name GamePanel
## Félig átlátszó háttér előtt középre igazított cím + szöveg + gombok
## (pályaválasztó, győzelem, vége). buttons: [[felirat, Callable, (letiltva: bool)], ...]


## Szünetmenü: megállítja a játékot (a panel maga tovább fut).
static func pause(parent: Node, to_select: Callable) -> void:
	var tree := parent.get_tree()
	if tree.paused:
		return
	tree.paused = true
	var close := func() -> void:
		tree.paused = false
		parent.get_node("Pause").queue_free()
	var p := make(parent, "Szünet", "", [
		["Folytatás", close],
		["Pályaválasztó", func() -> void:
			close.call()
			to_select.call()],
		["Főmenü", Router.back_to_menu],
	])
	p.name = "Pause"
	p.process_mode = Node.PROCESS_MODE_ALWAYS


## Vissza gomb játék közben: szünet be/ki. false, ha nem játék közben volt (ekkor a Router a menübe visz).
static func handle_back(parent: Node, playing: bool, to_select: Callable) -> bool:
	if parent.has_node("Pause"):
		parent.get_node("Pause").find_child("Btn0", true, false).pressed.emit()  # Folytatás
		return true
	if not playing:
		return false
	pause(parent, to_select)
	return true


static func make(parent: Node, title: String, text: String, buttons: Array) -> Control:
	var compact := buttons.size() > 6  # sok gomb: kisebbek, hogy kiférjenek
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.1, 0.6)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var card := PanelContainer.new()
	if compact:
		var sb: StyleBoxFlat = card.get_theme_stylebox("panel").duplicate()
		sb.set_content_margin_all(20)
		card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8 if compact else 14)
	card.add_child(box)
	var head := Label.new()
	head.text = title
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_override("font", Style.font(800))
	head.add_theme_font_size_override("font_size", 48 if compact else 60)
	head.add_theme_color_override("font_color", Style.ACCENT)
	head.add_theme_constant_override("outline_size", 10)
	box.add_child(head)
	if text != "":
		var l := Label.new()
		l.text = text
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 26)
		l.add_theme_color_override("font_color", Style.MUTED)
		box.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	box.add_child(gap)
	for i in buttons.size():
		var b: Array = buttons[i]
		var btn := Button.new()
		btn.name = "Btn%d" % i
		btn.text = b[0]
		btn.disabled = b.size() > 2 and b[2]
		btn.custom_minimum_size = Vector2(560, 58 if compact else 72)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 26 if compact else 30)
		if i == 0 and not btn.disabled:
			Style.button_styles(btn, Style.PINK.darkened(0.1))  # az első (fő) gomb kiemelve
		var cb: Callable = b[1]
		btn.pressed.connect(func() -> void:
			Audio.play_sfx(Audio.click)
			cb.call())
		btn.button_down.connect(_press.bind(btn, 0.95))
		btn.button_up.connect(_press.bind(btn, 1.0))
		box.add_child(btn)
	# beúszás
	root.modulate.a = 0.0
	card.pivot_offset = card.get_combined_minimum_size() * 0.5
	card.scale = Vector2(0.92, 0.92)
	var tw := root.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "modulate:a", 1.0, 0.18)
	tw.tween_property(card, "scale", Vector2.ONE, 0.28)
	if title.ends_with("!"):  # győzelem: konfetti
		confetti(root)
	return root


## Gomb lenyomás: rugós összehúzódás.
static func _press(btn: Button, to: float) -> void:
	btn.pivot_offset = btn.size * 0.5
	btn.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT) \
		.tween_property(btn, "scale", Vector2(to, to), 0.12)


## Lehulló, forgó-billegő konfettidarabok a panel fölött (~3.5 mp, utána eltűnik).
static func confetti(root: Control) -> void:
	const DUR := 3.5
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	var cols := [Style.ACCENT, Style.PINK, Color("#4fd8ff"), Color("#7cf27c"), Color("#b07cff")]
	var bits := []  # [x, y0, sebesség, fázis, pörgés, szín, méret]
	for i in 90:
		bits.append([randf(), randf_range(-0.7, -0.05), randf_range(0.3, 0.55), randf() * TAU,
			randf_range(3.0, 8.0), cols[i % cols.size()], randf_range(10.0, 18.0)])
	var t := [0.0]
	c.draw.connect(func() -> void:
		var sz := c.size
		var a := clampf((DUR - t[0]) / 0.8, 0.0, 1.0)
		for b: Array in bits:
			var p := Vector2(b[0] * sz.x + sin(t[0] * 2.2 + b[3]) * 26.0, (b[1] + b[2] * t[0]) * sz.y)
			var s: float = b[6]
			c.draw_set_transform(p, b[3] + t[0] * b[4], Vector2(1.0, absf(cos(t[0] * b[4] * 0.6 + b[3])) + 0.15))
			var col: Color = b[5]
			col.a = a
			c.draw_rect(Rect2(-s * 0.5, -s * 0.25, s, s * 0.5), col)
		c.draw_set_transform(Vector2.ZERO))
	var tw := c.create_tween()
	tw.tween_method(func(v: float) -> void:
		t[0] = v
		c.queue_redraw(), 0.0, DUR, DUR)
	tw.tween_callback(c.queue_free)
