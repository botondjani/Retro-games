extends Node2D
## Kincsbarlang: rácsos puzzle-kaland. A logika a CaveModel-ben, itt csak rajzolás, bevitel, HUD és menük.

const T := 48.0

enum State { SELECT, PLAY, DONE, EDIT }

var state := State.SELECT
var level_idx := 0
var level_name := ""
var custom := false  # a szerkesztőből indított saját pálya
var editor := CaveEditor.new()
var model: CaveModel
var world := Node2D.new()
var camera := Camera2D.new()
var controls: TouchControls
var anim_from := Vector2i.ZERO  # a játékos rajzolt lépésének kezdete
var anim_to := Vector2i.ZERO
var anim_t := 1.0
var fx: Array = []  # {pos, color, t}
var msg_t := 0.0

var ui := CanvasLayer.new()
var hud := Label.new()
var msg := Label.new()
var panel: Control
var snd := {}


func _ready() -> void:
	Audio.play_song("cave")
	var bgl := CanvasLayer.new()
	bgl.layer = -1
	var bg := ColorRect.new()
	bg.color = Color("#14100c")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE  # a szerkesztőben a rácsra koppintás jusson át
	bgl.add_child(bg)
	add_child(bgl)
	world.draw.connect(_draw_world)
	add_child(world)
	add_child(camera)
	controls = TouchControls.new()
	controls.dpad = TouchControls.DPad.FOUR_WAY
	controls.buttons = ["action_a", "action_b"]
	add_child(controls)
	ui.layer = 5
	add_child(ui)
	editor.visible = false
	editor.changed.connect(_preview)
	editor.play_requested.connect(play_custom)
	editor.closed.connect(show_slots)
	add_child(editor)
	for l: Label in [hud, msg]:
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 6)
		ui.add_child(l)
	hud.position = Vector2(90, 18)
	hud.add_theme_font_size_override("font_size", 26)
	msg.add_theme_font_size_override("font_size", 34)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	msg.position.y = 64
	snd = {
		"dig": Synth.sfx("noise", 0.0, 0.0, 0.05, 0.12), "push": Synth.sfx("square", 90.0, 70.0, 0.08, 0.18),
		"land": Synth.sfx("sine", 120.0, 40.0, 0.12, 0.6), "gem": Synth.jingle(["B5", "E6"], 0.05, "pulse", 0.2),
		"red": Synth.jingle(["E6", "G#6", "B6", "E7"], 0.05, "pulse", 0.2), "item": Synth.jingle(["C5", "G5"], 0.07),
		"door": Synth.sfx("square", 200.0, 400.0, 0.2, 0.18), "hurt": Synth.sfx("square", 300.0, 120.0, 0.15, 0.22),
		"die": Synth.sfx("saw", 400.0, 50.0, 0.6, 0.3), "kill": Synth.sfx("square", 500.0, 100.0, 0.15, 0.22),
		"break": Synth.sfx("noise", 0.0, 0.0, 0.2, 0.3), "swing": Synth.sfx("tri", 800.0, 300.0, 0.06, 0.25),
		"deny": Synth.sfx("square", 150.0, 140.0, 0.12, 0.18), "check": Synth.jingle(["C5", "G5", "C6"], 0.07),
		"win": Synth.jingle(["D5", "F5", "A5", "D6"], 0.1),
	}
	show_select()


# ---------------------------------------------------------------- pályák és menük


static func count_red(i: int) -> int:
	var L: Dictionary = CaveLevels.LEVELS[i]
	var n: int = L.chests.count("r")
	for row: String in L.map:
		n += row.count("r")
	return n


func start_level(i: int) -> void:
	level_idx = i
	custom = false
	var L: Dictionary = CaveLevels.LEVELS[i]
	_start(L.map, L, L.name)


func play_custom() -> void:
	custom = true
	_start(editor.rows, {"required": editor.required}, "Saját pálya %d" % (editor.slot + 1))


func _start(rows: Array, meta: Dictionary, title: String) -> void:
	_clear_panel()
	_set_editing(false)
	level_name = title
	_load_model(rows, meta)
	model.event.connect(_on_event)
	fx.clear()
	msg.text = ""
	state = State.PLAY
	_update_hud()


func _load_model(rows: Array, meta: Dictionary) -> void:
	model = CaveModel.new()
	model.load_level(rows, meta)
	anim_from = model.player
	anim_to = model.player
	anim_t = 1.0
	_update_camera(true)


func _exit_tree() -> void:
	if state == State.EDIT:
		editor.save()  # pl. Android vissza gombbal kilépve se vesszen el


func _set_editing(on: bool) -> void:
	editor.visible = on
	controls.visible = not on


# ---------------------------------------------------------------- pályaszerkesztő


func show_slots() -> void:
	_clear_panel()
	_set_editing(false)
	state = State.SELECT
	model = null
	hud.text = ""
	world.queue_redraw()
	var buttons := []
	for i in 3:
		buttons.append(["%d. saját pálya   (%s)" % [i + 1, "mentve" if CaveEditor.has_slot(i) else "üres"], open_editor.bind(i)])
	buttons.append(["Vissza", show_select])
	panel = GamePanel.make(ui, "Pályaszerkesztő", "Saját pálya 16×10-es rácson; a Próba gombbal kipróbálható", buttons)


func open_editor(i: int) -> void:
	_clear_panel()
	state = State.EDIT
	_set_editing(true)
	msg.text = ""
	editor.open(i)


func _preview() -> void:
	_load_model(editor.rows, {"required": editor.required})
	hud.text = "Saját pálya %d – szerkesztés" % (editor.slot + 1)


func _unhandled_input(event: InputEvent) -> void:
	if state != State.EDIT:
		return
	var down: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var drag: bool = event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT
	if down or drag:
		var local: Vector2 = world.make_input_local(event).position
		editor.paint(Vector2i((local / T).floor()))


func on_back() -> bool:
	return GamePanel.handle_back(ui, state == State.PLAY, show_select)


func show_select() -> void:
	_clear_panel()
	_set_editing(false)
	state = State.SELECT
	model = null
	hud.text = ""
	msg.text = ""
	world.queue_redraw()
	var unlocked := int(Save.get_value("cave", "unlocked", 1))
	var buttons := []
	for i in CaveLevels.LEVELS.size():
		var best := int(Save.get_value("cave", "best_%d" % i, -1))
		var info := "piros: %d/%d" % [best, count_red(i)] if best >= 0 else "még nincs teljesítve"
		var label := "%d. %s   (%s)" % [i + 1, CaveLevels.LEVELS[i].name, info]
		buttons.append([label if i < unlocked else "%d. zárva" % (i + 1), start_level.bind(i), i >= unlocked])
	buttons.append(["Pályaszerkesztő", show_slots])
	panel = GamePanel.make(ui, "Kincsbarlang", "Válassz pályát", buttons)


func _win() -> void:
	state = State.DONE
	Audio.play_sfx(snd.win)
	if custom:
		panel = GamePanel.make(ui, "Kijutottál!", "Lila: %d   •   Piros: %d" % [model.purple, model.red], [
			["Vissza a szerkesztőbe", open_editor.bind(editor.slot)], ["Újra", play_custom]])
		return
	var key := "best_%d" % level_idx
	if model.red > int(Save.get_value("cave", key, -1)):
		Save.set_value("cave", key, model.red)
	if level_idx + 2 > int(Save.get_value("cave", "unlocked", 1)):
		Save.set_value("cave", "unlocked", mini(level_idx + 2, CaveLevels.LEVELS.size()))
	var buttons := []
	if level_idx + 1 < CaveLevels.LEVELS.size():
		buttons.append(["Következő pálya", start_level.bind(level_idx + 1)])
	buttons.append(["Pályaválasztó", show_select])
	panel = GamePanel.make(ui, "Kijutottál!", "Lila: %d   •   Piros: %d / %d" % [model.purple, model.red, count_red(level_idx)], buttons)


func _game_over() -> void:
	state = State.DONE
	if custom:
		panel = GamePanel.make(ui, "Vége a játéknak", "Elfogytak az életek.", [
			["Vissza a szerkesztőbe", open_editor.bind(editor.slot)], ["Újra", play_custom]])
		return
	panel = GamePanel.make(ui, "Vége a játéknak", "Elfogytak az életek.", [
		["Újra", start_level.bind(level_idx)], ["Pályaválasztó", show_select]])


func _clear_panel() -> void:
	if panel:
		panel.queue_free()
		panel = null


# ---------------------------------------------------------------- játékmenet


func _process(delta: float) -> void:
	if state == State.PLAY:
		var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		var held := Vector2i.ZERO
		if v.length() > 0.3:
			held = Vector2i(signi(roundi(v.x)), 0) if absf(v.x) >= absf(v.y) else Vector2i(0, signi(roundi(v.y)))
		step(delta, held, Input.is_action_just_pressed("action_a"), Input.is_action_just_pressed("action_b"))
	for f in fx:
		f.t += delta
	fx = fx.filter(func(f: Dictionary) -> bool: return f.t < 0.5)
	msg_t -= delta
	if msg_t <= 0.0:
		msg.text = ""
	world.queue_redraw()


func step(delta: float, held: Vector2i, hammer: bool, back: bool) -> void:
	if back:
		model.return_to_checkpoint()
	model.update(delta, held, hammer)
	if model.player != anim_to:
		var jump := (model.player - anim_to).length_squared() > 1  # újraéledés: nincs csúszás
		anim_from = model.player if jump else anim_to
		anim_to = model.player
		anim_t = 0.0
	anim_t = minf(1.0, anim_t + delta / CaveModel.MOVE_TIME)
	_update_camera(false)
	_update_hud()
	if model.state == "won":
		_win()
	elif model.state == "over":
		_game_over()


func _on_event(kind: String, c: Vector2i) -> void:
	var p := (Vector2(c) + Vector2(0.5, 0.5)) * T
	match kind:
		"dig":
			Audio.play_sfx(snd.dig)
		"push":
			Audio.play_sfx(snd.push)
		"land":
			Audio.play_sfx(snd.land)
		"get_v":
			Audio.play_sfx(snd.gem)
			fx.append({"pos": p, "color": Color("#b45cff"), "t": 0.0})
		"get_r":
			Audio.play_sfx(snd.red)
			fx.append({"pos": p, "color": Color("#ff3b4a"), "t": 0.0})
			_say("Piros gyémánt!")
		"get_g", "get_i", "get_h", "get_+", "chest":
			Audio.play_sfx(snd.item)
			if kind == "get_+":
				_say("Extra élet!")
		"get_H":
			Audio.play_sfx(snd.item)
			_say("Kalapács! Az A gombbal ütsz")
		"door":
			Audio.play_sfx(snd.door)
		"locked":
			Audio.play_sfx(snd.deny)
			_say("Ehhez kulcs kell")
		"need":
			Audio.play_sfx(snd.deny)
			_say("Még %d lila gyémánt kell" % (model.required - model.purple))
		"checkpoint":
			Audio.play_sfx(snd.check)
			_say("Ellenőrzőpont")
		"gate":
			Audio.play_sfx(snd.door)
		"swing":
			Audio.play_sfx(snd.swing)
		"kill", "break":
			Audio.play_sfx(snd[kind])
			fx.append({"pos": p, "color": Color("#e0d0b0"), "t": 0.0})
		"hurt":
			Audio.play_sfx(snd.hurt)
		"die_crush", "die_hurt", "return":
			Audio.play_sfx(snd.die)
			fx.append({"pos": p, "color": Color("#ff8a2a"), "t": 0.0})


func _say(text: String) -> void:
	msg.text = text
	msg_t = 2.0


func _update_hud() -> void:
	var extra := ""
	if model.keys.G > 0:
		extra += "   Arany kulcs: %d" % model.keys.G
	if model.keys.I > 0:
		extra += "   Ezüst kulcs: %d" % model.keys.I
	if model.has_hammer:
		extra += "   Kalapács"
	hud.text = "%s    Lila: %d/%d    Piros: %d    Erő: %d/%d    Élet: %d%s" % [
		level_name, model.purple, model.required, model.red,
		maxi(model.hp, 0), CaveModel.MAX_HP, maxi(model.lives, 0), extra]


func player_pos() -> Vector2:
	return (Vector2(anim_from).lerp(Vector2(anim_to), anim_t) + Vector2(0.5, 0.5)) * T


## A pályát a D-pad és a gombok közti szabad sávba igazítja (szükség esetén kicsinyít),
## ha így sem fér el, követi a játékost a pálya széléig.
func _update_camera(snap: bool) -> void:
	var vp := get_viewport_rect().size
	var r := TouchControls.RADIUS
	var left: float = controls.pads.move_right.position.x + r + 8.0
	var right: float = controls.pads.action_b.position.x - r - 8.0
	if state == State.EDIT:
		var fx_: Vector2 = editor.free_x(vp.x)
		left = fx_.x
		right = fx_.y
	var free := Rect2(left, 60.0, right - left, vp.y - 68.0)
	var size := Vector2(model.w, model.h) * T
	var z := clampf(minf(free.size.x / size.x, free.size.y / size.y), 0.75, 1.0)
	camera.zoom = Vector2(z, z)
	var target := player_pos()
	for a in 2:
		var half := free.size[a] / (2.0 * z)
		target[a] = size[a] * 0.5 if size[a] <= 2.0 * half else clampf(target[a], half, size[a] - half)
	target += (vp * 0.5 - free.get_center()) / z
	camera.position = target if snap else camera.position.lerp(target, 0.2)


# ---------------------------------------------------------------- rajzolás


func _draw_world() -> void:
	if model == null:
		return
	var m := model
	world.draw_rect(Rect2(Vector2.ZERO, Vector2(m.w, m.h) * T), Color("#2a1f17"))
	for y in m.h:
		for x in m.w:
			_draw_terrain(Vector2i(x, y))
	var frac := m.tick_acc / CaveModel.TICK
	for i in m.objects.size():
		var o: String = m.objects[i]
		if o == "":
			continue
		var c := Vector2(i % m.w, i / m.w)
		if m.obj_from.has(i):
			c = Vector2(m.obj_from[i]).lerp(c, clampf(frac, 0.0, 1.0))
		_draw_object(o, (c + Vector2(0.5, 0.5)) * T)
	for e: Dictionary in m.enemies:
		if e.alive:
			var k := clampf(e.timer / CaveModel.ENEMY_TIME[e.kind] * 2.0, 0.0, 1.0)
			_draw_enemy(e, (Vector2(e.from).lerp(Vector2(e.cell), k) + Vector2(0.5, 0.5)) * T)
	if m.state == "play" and (m.invuln <= 0.0 or fmod(m.invuln, 0.2) < 0.12):
		_draw_player(player_pos())
	for f in fx:
		var a: float = 1.0 - f.t / 0.5
		world.draw_arc(f.pos, 8.0 + f.t * 70.0, 0.0, TAU, 20, Color(f.color, a), 4.0)


func _draw_terrain(c: Vector2i) -> void:
	var m := model
	var t := m.terrain_at(c)
	var tl := Vector2(c) * T
	var mid := tl + Vector2(T, T) * 0.5
	match t:
		"#", "%":
			world.draw_rect(Rect2(tl, Vector2(T, T)), Color("#4b4f5c"))
			var off := 0.0 if c.y % 2 == 0 else T * 0.5
			for row in 2:
				var yy := tl.y + row * T * 0.5
				world.draw_line(Vector2(tl.x, yy), Vector2(tl.x + T, yy), Color("#33363f"), 2.0)
				var bx := tl.x + fmod(off + row * T * 0.5, T)
				world.draw_line(Vector2(bx, yy), Vector2(bx, yy + T * 0.5), Color("#33363f"), 2.0)
			if t == "%":
				world.draw_polyline([tl + Vector2(10, 6), tl + Vector2(22, 20), tl + Vector2(16, 30), tl + Vector2(30, 42)], Color("#16171b"), 3.0)
				world.draw_polyline([tl + Vector2(22, 20), tl + Vector2(38, 16)], Color("#16171b"), 3.0)
		":":
			world.draw_rect(Rect2(tl, Vector2(T, T)), Color("#2f6b2a"))
			for k in 4:
				var lp := tl + Vector2(8 + (k % 2) * 22 + (c.y % 2) * 6, 8 + (k / 2) * 22)
				world.draw_colored_polygon(PackedVector2Array([lp, lp + Vector2(10, -4), lp + Vector2(14, 6), lp + Vector2(2, 8)]), Color("#4fa13f"))
		"G", "I":
			var col := Color("#d9a520") if t == "G" else Color("#b8c2cc")
			world.draw_rect(Rect2(tl + Vector2(4, 2), Vector2(T - 8, T - 2)), col)
			world.draw_rect(Rect2(tl + Vector2(4, 2), Vector2(T - 8, T - 2)), col.darkened(0.4), false, 3.0)
			world.draw_circle(mid + Vector2(0, -4), 5.0, Color("#1b1b1b"))
			world.draw_rect(Rect2(mid + Vector2(-2, -2), Vector2(4, 12)), Color("#1b1b1b"))
		"=":
			var gc := Color("#8a8f99", 0.25 if m.gates_open else 1.0)
			for k in 4:
				var bx := tl.x + 7 + k * 11
				world.draw_line(Vector2(bx, tl.y), Vector2(bx, tl.y + T), gc, 4.0)
			world.draw_line(tl + Vector2(0, 10), tl + Vector2(T, 10), gc, 3.0)
		"_":
			var pressed := m.object_at(c) == "O" or m.player == c
			world.draw_rect(Rect2(tl + Vector2(6, T - (8 if pressed else 13)), Vector2(T - 12, 8 if pressed else 13)), Color("#c9a04a"))
		"@":
			var on := m.checkpoint_cell == c
			world.draw_line(tl + Vector2(14, T - 4), tl + Vector2(14, 6), Color("#8b6a45"), 4.0)
			world.draw_colored_polygon(PackedVector2Array([tl + Vector2(16, 6), tl + Vector2(38, 13), tl + Vector2(16, 20)]),
				Color("#3fd17a") if on else Color("#7d7d7d"))
		"^":
			for k in 3:
				var bx := tl.x + 4 + k * 14
				world.draw_colored_polygon(PackedVector2Array([Vector2(bx, tl.y + T), Vector2(bx + 7, tl.y + T - 22), Vector2(bx + 14, tl.y + T)]), Color("#c8ccd4"))
		"f":
			world.draw_rect(Rect2(tl + Vector2(4, T - 8), Vector2(T - 8, 8)), Color("#5a3a2a"))
			if m.fire_active(c):
				var flick := sin(m.time * 30.0 + c.x) * 3.0
				world.draw_colored_polygon(PackedVector2Array([tl + Vector2(6, T - 8), mid + Vector2(flick, -T * 0.45), tl + Vector2(T - 6, T - 8)]), Color("#ff7a1a"))
				world.draw_colored_polygon(PackedVector2Array([tl + Vector2(14, T - 8), mid + Vector2(-flick, -T * 0.1), tl + Vector2(T - 14, T - 8)]), Color("#ffd23a"))
			else:
				world.draw_circle(mid + Vector2(0, T * 0.3), 3.0, Color("#ff7a1a", 0.6))
		"X":
			var open := m.purple >= m.required
			world.draw_rect(Rect2(tl + Vector2(4, 8), Vector2(T - 8, T - 8)), Color("#0b0806"))
			world.draw_arc(mid + Vector2(0, 4), T * 0.42, PI, TAU, 16, Color("#ffd23a") if open else Color("#6b5a3a"), 5.0)
			if open:
				world.draw_rect(Rect2(tl + Vector2(10, 14), Vector2(T - 20, T - 14)), Color("#ffd23a", 0.25 + 0.15 * sin(m.time * 5.0)))


func _draw_object(o: String, p: Vector2) -> void:
	match o:
		"O":
			world.draw_circle(p, T * 0.44, Color("#8d8578"))
			world.draw_circle(p + Vector2(-6, -7), T * 0.16, Color("#a69e90"))
			world.draw_arc(p, T * 0.44, 0.0, TAU, 24, Color("#5c564d"), 2.0)
		"v", "r":
			var col := Color("#a64dff") if o == "v" else Color("#ff2d40")
			var s := T * 0.34
			world.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, -s * 0.2), p + Vector2(0, s), p + Vector2(-s, -s * 0.2)]), col)
			world.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s * 0.45, -s * 0.2), p + Vector2(0, s * 0.3), p + Vector2(-s * 0.45, -s * 0.2)]), col.lightened(0.4))
		"c":
			world.draw_rect(Rect2(p - Vector2(18, 12), Vector2(36, 26)), Color("#8a5a2b"))
			world.draw_rect(Rect2(p - Vector2(18, 14), Vector2(36, 8)), Color("#a8713a"))
			world.draw_rect(Rect2(p - Vector2(3, 6), Vector2(6, 8)), Color("#e8c24a"))
		"g", "i":
			var kc := Color("#e8b923") if o == "g" else Color("#d0d8e0")
			world.draw_arc(p + Vector2(-8, 0), 7.0, 0.0, TAU, 14, kc, 4.0)
			world.draw_line(p + Vector2(-1, 0), p + Vector2(16, 0), kc, 4.0)
			world.draw_line(p + Vector2(12, 0), p + Vector2(12, 7), kc, 3.0)
		"H":
			world.draw_line(p + Vector2(-10, 14), p + Vector2(8, -8), Color("#8b6a45"), 5.0)
			world.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -18), p + Vector2(16, -2), p + Vector2(10, 4), p + Vector2(-6, -12)]), Color("#9aa3ad"))
		"h":
			world.draw_circle(p + Vector2(0, 5), 11.0, Color("#e2384d"))
			world.draw_rect(Rect2(p + Vector2(-4, -14), Vector2(8, 10)), Color("#cfd6dc"))
		"+":
			world.draw_circle(p + Vector2(-6, -3), 8.0, Color("#ff5a7a"))
			world.draw_circle(p + Vector2(6, -3), 8.0, Color("#ff5a7a"))
			world.draw_colored_polygon(PackedVector2Array([p + Vector2(-13, 0), p + Vector2(13, 0), p + Vector2(0, 15)]), Color("#ff5a7a"))


func _draw_enemy(e: Dictionary, p: Vector2) -> void:
	if e.kind == "S":
		var dx: float = e.dir.x
		for k in 4:
			var sp := p + Vector2(-dx * (k * 8 - 8), 10 + sin(model.time * 8.0 + k) * 3.0)
			world.draw_circle(sp, 8.0 - k, Color("#5fbf3a"))
		world.draw_circle(p + Vector2(dx * 10, 4), 9.0, Color("#6fd44a"))
		world.draw_circle(p + Vector2(dx * 14, 1), 2.5, Color.BLACK)
	else:
		world.draw_line(Vector2(p.x, floorf(p.y / T) * T - T * 2), p, Color("#d0d0d0", 0.5), 1.0)
		for k in 4:
			var a := 0.5 + k * 0.7
			world.draw_line(p, p + Vector2(cos(a), sin(a) * 0.6) * 20.0, Color("#222"), 3.0)
			world.draw_line(p, p + Vector2(-cos(a), sin(a) * 0.6) * 20.0, Color("#222"), 3.0)
		world.draw_circle(p, 12.0, Color("#3a2a4a"))
		world.draw_circle(p + Vector2(-4, -3), 2.5, Color("#ff3030"))
		world.draw_circle(p + Vector2(4, -3), 2.5, Color("#ff3030"))


## Saját bányász figura: narancs overall, sárga sisak lámpával.
func _draw_player(p: Vector2) -> void:
	var f := float(model.facing.x) if model.facing.x != 0 else 1.0
	world.draw_rect(Rect2(p + Vector2(-9, 8), Vector2(7, 14)), Color("#3a3a46"))
	world.draw_rect(Rect2(p + Vector2(2, 8), Vector2(7, 14)), Color("#3a3a46"))
	world.draw_rect(Rect2(p + Vector2(-11, -6), Vector2(22, 18)), Color("#e8741e"))
	world.draw_circle(p + Vector2(0, -12), 9.0, Color("#f2c49a"))
	world.draw_circle(p + Vector2(f * 4, -13), 1.8, Color.BLACK)
	world.draw_colored_polygon(PackedVector2Array([p + Vector2(-11, -14), p + Vector2(-8, -23), p + Vector2(8, -23), p + Vector2(11, -14)]), Color("#f5d020"))
	world.draw_circle(p + Vector2(f * 9, -18), 3.5, Color("#fff6b0"))
	if model.has_hammer and model.hammer_cd > 0.0:
		var hp := p + Vector2(model.facing) * T * 0.55
		world.draw_line(p, hp, Color("#8b6a45"), 4.0)
		world.draw_circle(hp, 7.0, Color("#9aa3ad"))
