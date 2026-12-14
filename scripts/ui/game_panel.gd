class_name GamePanel
## Félig átlátszó háttér előtt középre igazított cím + szöveg + gombok
## (pályaválasztó, győzelem, vége). buttons: [[felirat, Callable, (letiltva: bool)], ...]


static func make(parent: Node, title: String, text: String, buttons: Array) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.5)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var compact := buttons.size() > 6  # sok gomb: kisebbek, hogy kiférjenek
	box.add_theme_constant_override("separation", 10 if compact else 18)
	root.add_child(box)
	for t in [[title, 56], [text, 30]]:
		var l := Label.new()
		l.text = t[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", t[1])
		box.add_child(l)
	for i in buttons.size():
		var b: Array = buttons[i]
		var btn := Button.new()
		btn.name = "Btn%d" % i
		btn.text = b[0]
		btn.disabled = b.size() > 2 and b[2]
		btn.custom_minimum_size = Vector2(520, 62 if compact else 76)
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 28 if compact else 32)
		var cb: Callable = b[1]
		btn.pressed.connect(func() -> void:
			Audio.play_sfx(Audio.click)
			cb.call())
		box.add_child(btn)
	return root
