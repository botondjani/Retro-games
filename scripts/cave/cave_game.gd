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
var anim_from := Vector2.ZERO  # a játékos rajzolt lépésének kezdete (mezőben, tört is lehet)
var anim_to := Vector2i.ZERO
var anim_t := 1.0
var anim_soft := false  # egyedi (álló helyzetből induló) lépés: lágy indulás és megállás
var idle_t := 0.0  # mióta áll a rajzolt figura
var lean := 0.0  # dőlés a haladás irányába (rajz)
var land_fx := {}
var push_cell := Vector2i(-1, -1)
var push_dir := Vector2.ZERO  # Vector2i -> idő: leérkezett szikla lapulása
var parts := Particles.new()
var walk := 0.0  # járás-animáció fázisa
var last_f := 1.0  # utolsó vízszintes nézési irány
var torches: Array = []  # {pos, light}
var motes: Array = []  # lebegő porszemek (a lámpa fényében látszanak)
var ember_t := 0.0
var msg_t := 0.0

var ui := CanvasLayer.new()
var hud := Label.new()
var msg := Label.new()
var panel: Control
var snd := {}
var dark := CanvasModulate.new()  # barlangi félhomály ...
var lamp := PointLight2D.new()  # ... amit a bányász lámpája világít meg


func _ready() -> void:
	Audio.play_song("cave")
	var bgl := CanvasLayer.new()
	bgl.layer = -1
	var bg := ColorRect.new()
	bg.color = Color("#14100c")
	var rock := ShaderMaterial.new()  # kőfal a pálya körül a sima fekete helyett
	rock.shader = preload("res://shaders/cave_rock.gdshader")
	bg.material = rock
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE  # a szerkesztőben a rácsra koppintás jusson át
	bgl.add_child(bg)
	add_child(bgl)
	world.draw.connect(_draw_world)
	add_child(world)
	dark.color = Color(0.58, 0.54, 0.66)
	dark.visible = false
	add_child(dark)
	lamp.texture = Gfx.glow(Color.WHITE, 128)
	lamp.texture_scale = 5.0
	lamp.energy = 0.9
	lamp.color = Color(1.0, 0.9, 0.7)
	lamp.visible = false
	world.add_child(lamp)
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
		ui.add_child(l)
	hud.position = Vector2(90, 12)
	Style.hud_label(hud)
	hud.add_theme_font_size_override("font_size", 24)
	msg.add_theme_font_override("font", Style.font(800))
	msg.add_theme_color_override("font_color", Style.ACCENT)
	msg.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	msg.add_theme_constant_override("outline_size", 10)
	msg.add_theme_font_size_override("font_size", 38)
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
	parts.list.clear()
	_build_ambience()
	msg.text = ""
	state = State.PLAY
	_update_hud()


func _load_model(rows: Array, meta: Dictionary) -> void:
	_clear_ambience()
	model = CaveModel.new()
	model.load_level(rows, meta)
	anim_from = Vector2(model.player)
	anim_to = model.player
	anim_t = 1.0
	land_fx.clear()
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
	parts.update(delta)
	for k in land_fx.keys():
		land_fx[k] += delta
		if land_fx[k] > 0.4:
			land_fx.erase(k)
	if anim_t < 1.0:
		walk += delta * 14.0
	if model and model.facing.x != 0:
		last_f = float(model.facing.x)
	for tq: Dictionary in torches:
		tq.light.energy = 0.75 + sin(Time.get_ticks_msec() / 90.0 + tq.pos.x) * 0.08 + randf() * 0.05
	ember_t -= delta
	if ember_t <= 0.0 and model and state == State.PLAY:
		ember_t = 0.12
		for y in model.h:  # parázs az égő tüzekből
			for x in model.w:
				var c := Vector2i(x, y)
				if model.terrain_at(c) == "f" and model.fire_active(c) and randf() < 0.5:
					parts.burst((Vector2(c) + Vector2(0.5, 0.6)) * T, 1, Color("#ffb040"), 40.0, 0.8, 3.0, -160.0, Particles.Kind.DOT, -PI / 2, 1.2)
	msg_t -= delta
	if msg_t <= 0.0:
		msg.text = ""
	var lit := model != null and state != State.EDIT and state != State.SELECT
	dark.visible = lit
	lamp.visible = lit
	for tq: Dictionary in torches:
		tq.light.visible = lit
	if lit:
		lamp.position = player_pos()
		lamp.energy = 0.9 + sin(Time.get_ticks_msec() / 130.0) * 0.03
	hud.visible = hud.text != ""
	world.queue_redraw()


func step(delta: float, held: Vector2i, hammer: bool, back: bool) -> void:
	if back:
		model.return_to_checkpoint()
	model.update(delta, held, hammer)
	if model.player != anim_to:
		var jump := (model.player - anim_to).length_squared() > 1  # újraéledés: nincs csúszás
		# folyamatos járásnál a következő lépés onnan indul, ahol a rajz éppen tart: nincs megállás
		var chained := anim_t < 1.0 or idle_t < 0.05
		anim_from = Vector2(model.player) if jump else _cell_f()
		anim_soft = not chained
		anim_to = model.player
		anim_t = 1.0 if jump else 0.0
	# a lépések között a modell kb. MOVE_TIME + 1 képkocka telik el; a rajz ezt tölti ki
	var dur := CaveModel.MOVE_TIME + 1.0 / 60.0
	if anim_t < 1.0:
		anim_t = minf(1.0, anim_t + delta / dur)
		idle_t = 0.0
	else:
		idle_t += delta
	lean = move_toward(lean, (float(anim_to.x) - anim_from.x) * 0.14 if anim_t < 1.0 else 0.0, delta * 1.5)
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
			parts.burst(p, 8, Color("#4fa13f"), 180.0, 0.6, 9.0, 300.0, Particles.Kind.CHIP)
		"push":
			Audio.play_sfx(snd.push)
			push_cell = c  # a tolt kő a bányásszal együtt csúszik (nem a pálya ütemére ugrik)
			push_dir = Vector2(model.facing)
		"land":
			Audio.play_sfx(snd.land)
			land_fx[c] = 0.0
			parts.burst(p + Vector2(0, T * 0.4), 6, Color(0.8, 0.72, 0.6, 0.7), 90.0, 0.5, 7.0, -40.0, Particles.Kind.DOT, -PI / 2, PI)
		"get_v":
			Audio.play_sfx(snd.gem)
			parts.burst(p, 10, Color("#d9a6ff"), 240.0, 0.5, 6.0, 0.0, Particles.Kind.SPARK)
			parts.text(p + Vector2(0, -14), "+1", Color("#e0b8ff"), 26.0)
		"get_r":
			Audio.play_sfx(snd.red)
			parts.burst(p, 16, Color("#ff9aa5"), 300.0, 0.7, 7.0, 0.0, Particles.Kind.SPARK)
			parts.ring(p, Color("#ff5a6a"), 70.0, 0.45)
			_say("Piros gyémánt!")
		"get_g", "get_i", "get_h", "get_+", "chest":
			Audio.play_sfx(snd.item)
			parts.burst(p, 8, Color("#fff0a0"), 200.0, 0.5, 5.0, 0.0, Particles.Kind.SPARK)
			if kind == "get_+":
				_say("Extra élet!")
		"get_H":
			Audio.play_sfx(snd.item)
			_say("Kalapács! Az A gombbal ütsz")
		"door":
			Audio.play_sfx(snd.door)
			parts.burst(p, 8, Color("#e0c070"), 200.0, 0.6, 8.0, 500.0, Particles.Kind.CHIP)
		"locked":
			Audio.play_sfx(snd.deny)
			_say("Ehhez kulcs kell")
		"need":
			Audio.play_sfx(snd.deny)
			_say("Még %d lila gyémánt kell" % (model.required - model.purple))
		"checkpoint":
			Audio.play_sfx(snd.check)
			_say("Ellenőrzőpont")
			parts.burst(p, 10, Color("#7dff9a"), 200.0, 0.6, 5.0, 0.0, Particles.Kind.SPARK)
		"gate":
			Audio.play_sfx(snd.door)
		"swing":
			Audio.play_sfx(snd.swing)
			parts.burst(p, 4, Color(1, 1, 0.8, 0.8), 160.0, 0.25, 4.0, 0.0, Particles.Kind.SPARK)
		"kill", "break":
			Audio.play_sfx(snd[kind])
			var chip := Color("#6b7080") if kind == "break" else Color("#6fd44a")
			parts.burst(p, 12, chip, 320.0, 0.7, 9.0, 700.0, Particles.Kind.CHIP)
			parts.burst(p, 5, Color(0.85, 0.8, 0.7, 0.6), 100.0, 0.6, 12.0)
		"hurt":
			Audio.play_sfx(snd.hurt)
			parts.ring(p, Color("#ff4040"), 40.0, 0.3)
		"die_crush", "die_hurt", "return":
			Audio.play_sfx(snd.die)
			parts.burst(p, 14, Color("#ff8a2a"), 300.0, 0.7, 6.0, 0.0, Particles.Kind.SPARK)
			parts.burst(p, 8, Color(0.8, 0.8, 0.8, 0.6), 120.0, 0.7, 12.0)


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


func _cell_f() -> Vector2:
	var k := anim_t
	if anim_soft:
		k = lerpf(k, smoothstep(0.0, 1.0, k), 0.6)  # álló helyzetből: lágyabb indulás/megállás
	return anim_from.lerp(Vector2(anim_to), k)


func player_pos() -> Vector2:
	return (_cell_f() + Vector2(0.5, 0.5)) * T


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
	# képkockaszámtól független, exponenciális követés
	camera.position = target if snap else camera.position.lerp(target, 1.0 - exp(-10.0 * get_process_delta_time()))


# ---------------------------------------------------------------- rajzolás


## Tárgy rajzolt helye (cellában, tört): esés közben a pálya ütemében, toláskor a bányásszal együtt csúszik.
func _obj_cell(i: int, frac: float) -> Vector2:
	var m := model
	var c := Vector2(i % m.w, i / m.w)
	if Vector2i(c) == push_cell and push_cell == anim_to + Vector2i(push_dir) and anim_t < 1.0 and not m.falling.has(i):
		return _cell_f() + push_dir
	if m.obj_from.has(i):
		return Vector2(m.obj_from[i]).lerp(c, clampf(frac, 0.0, 1.0))
	return c


func _draw_world() -> void:
	if model == null:
		return
	var m := model
	for k in 3:  # puha árnyék a pálya körül: a háttér kőfalba "süllyesztve" látszik
		var g := 6.0 + k * 7.0
		world.draw_rect(Rect2(-g, -g, m.w * T + g * 2.0, m.h * T + g * 2.0), Color(0, 0, 0, 0.22))
	for y in m.h:
		for x in m.w:
			_draw_terrain(Vector2i(x, y))
	for tq: Dictionary in torches:
		_draw_torch(tq.pos)
	var frac := m.tick_acc / CaveModel.TICK
	for i in m.objects.size():
		var o: String = m.objects[i]
		if o == "":
			continue
		_draw_object(o, (_obj_cell(i, frac) + Vector2(0.5, 0.5)) * T)
	for e: Dictionary in m.enemies:
		if e.alive:
			# egész lépésidőn át csúszik (lassuló), nem ugrik-áll
			var x := clampf(e.timer / CaveModel.ENEMY_TIME[e.kind] * 1.25, 0.0, 1.0)
			var k := 1.0 - (1.0 - x) * (1.0 - x)
			_draw_enemy(e, (Vector2(e.from).lerp(Vector2(e.cell), k) + Vector2(0.5, 0.5)) * T)
	if m.state == "play" and (m.invuln <= 0.0 or fmod(m.invuln, 0.2) < 0.12):
		_draw_player(player_pos())
	var tm := Time.get_ticks_msec() / 1000.0
	for mo: Vector2 in motes:  # porszemek lassú lebegése
		var mp := mo + Vector2(sin(tm * 0.4 + mo.y) * 14.0, fmod(tm * 6.0 + mo.x, 40.0) - 20.0)
		world.draw_circle(mp, 1.6, Color(1, 0.95, 0.8, 0.35))
	parts.draw(world)


func _clear_ambience() -> void:
	for tq: Dictionary in torches:
		tq.light.queue_free()
	torches.clear()
	motes.clear()


## Fáklyák a falakon (legfeljebb 4, fénnyel) és lebegő porszemek. Determinisztikus elhelyezés.
func _build_ambience() -> void:
	_clear_ambience()
	var m := model
	for y in range(1, m.h - 1):
		for x in range(1, m.w - 1):
			var c := Vector2i(x, y)
			if torches.size() >= 4 or m.terrain_at(c) != "#" or _is_wall(m.terrain_at(c + Vector2i.DOWN)):
				continue
			if (x * 7 + y * 13) % 9 != 0:
				continue
			var far := true
			for tq: Dictionary in torches:
				far = far and tq.pos.distance_to(Vector2(c) * T) > T * 5.0
			if not far:
				continue
			var pos := Vector2(c) * T + Vector2(T * 0.5, T * 0.55)
			var l := PointLight2D.new()
			l.texture = lamp.texture
			l.texture_scale = 2.6
			l.color = Color(1.0, 0.6, 0.25)
			l.position = pos
			world.add_child(l)
			torches.append({"pos": pos, "light": l})
	var rng := RandomNumberGenerator.new()
	rng.seed = m.w * 31 + m.h
	for i in 40:
		motes.append(Vector2(rng.randf_range(0, m.w * T), rng.randf_range(0, m.h * T)))


func _is_wall(t: String) -> bool:
	return t == "#" or t == "%"


func _wall_tex(c: Vector2i) -> Texture2D:
	return Gfx.tile(Color("#5b5f6e"), int(T), 0.28, 1 + (c.x * 7 + c.y * 13) % 3, 0.22, 0.1)


func _draw_terrain(c: Vector2i) -> void:
	var m := model
	var t := m.terrain_at(c)
	var tl := Vector2(c) * T
	var mid := tl + Vector2(T, T) * 0.5
	var r := Rect2(tl, Vector2(T, T))
	if t != "#" and t != "%":
		world.draw_texture_rect(Gfx.tile(Color("#3a2c22"), int(T), 0.25, 21, 0.0, 0.07), r, false)
		var above := m.terrain_at(c + Vector2i.UP)
		var hs := hash(c + Vector2i(17, 3)) % 97
		if above == "#" or above == "%":  # a fal vet árnyékot a padlóra, néha cseppkő lóg róla
			world.draw_rect(Rect2(tl, Vector2(T, 10)), Color(0, 0, 0, 0.35))
			world.draw_rect(Rect2(tl, Vector2(T, 5)), Color(0, 0, 0, 0.25))
			if hs % 3 == 0:
				var sx := tl.x + 8 + hs % 26
				world.draw_colored_polygon(PackedVector2Array([Vector2(sx, tl.y), Vector2(sx + 5, tl.y + 9 + hs % 7), Vector2(sx + 10, tl.y)]), Color("#4a4e5a"))
				world.draw_colored_polygon(PackedVector2Array([Vector2(sx + 12, tl.y), Vector2(sx + 15, tl.y + 6), Vector2(sx + 18, tl.y)]), Color("#4a4e5a"))
		elif t == "." and hs % 11 == 0:  # apró kavicsok a padlón
			world.draw_circle(tl + Vector2(10 + hs % 25, 30 + hs % 12), 2.5, Color("#5a4838"))
			world.draw_circle(tl + Vector2(16 + hs % 20, 36), 1.8, Color("#5a4838"))
	match t:
		"#", "%":
			world.draw_texture_rect(_wall_tex(c), r, false)
			var below := m.terrain_at(c + Vector2i.DOWN)
			if below != "#" and below != "%":
				world.draw_rect(Rect2(tl + Vector2(0, T - 6), Vector2(T, 6)), Color(0, 0, 0, 0.35))
				var hc := hash(c) % 100
				if t == "#" and hc < 9:  # ritkán kristálycsoport a fal tövében
					var cc: Color = [Color("#6fe3ff"), Color("#c38bff"), Color("#7dffb0")][hc % 3]
					var bx := tl.x + 10 + hc % 20
					for k in 3:
						var tip := Vector2(bx + k * 7 - 4 + (k - 1) * 3, tl.y + T - 14 - (8.0 if k == 1 else 0.0))
						world.draw_colored_polygon(PackedVector2Array([Vector2(bx + k * 7 - 7, tl.y + T - 4), tip, Vector2(bx + k * 7, tl.y + T - 4)]), cc.darkened(0.15 * k))
						world.draw_line(Vector2(bx + k * 7 - 5, tl.y + T - 6), tip, Color(1, 1, 1, 0.5), 1.0)
			if t == "%":
				var crack := Color("#121317")
				world.draw_polyline([tl + Vector2(10, 6), tl + Vector2(22, 20), tl + Vector2(16, 30), tl + Vector2(30, 42)], crack, 3.0, true)
				world.draw_polyline([tl + Vector2(22, 20), tl + Vector2(38, 16)], crack, 3.0, true)
				world.draw_polyline([tl + Vector2(11, 8), tl + Vector2(23, 22)], Color(1, 1, 1, 0.15), 1.0, true)
		":":
			world.draw_rect(r, Color("#1f4a1c"))
			for k in 9:  # 3x3 rácsban, kissé elszórva
				var h := (c.x * 31 + c.y * 17 + k * 7) % 11
				var lp := tl + Vector2(2 + (k % 3) * 14 + h % 5, 6 + (k / 3) * 14 + (h * 3) % 5)
				var col := Color("#3f8f32").lightened(h * 0.03)
				world.draw_colored_polygon(PackedVector2Array([lp, lp + Vector2(10, -5), lp + Vector2(15, 5), lp + Vector2(3, 9)]), col)
				world.draw_line(lp + Vector2(2, 2), lp + Vector2(12, 1), col.lightened(0.3), 1.5)
		"G", "I":
			var col := Color("#d9a520") if t == "G" else Color("#b8c2cc")
			world.draw_style_box(Style.box(col, 6, 5), Rect2(tl + Vector2(4, 2), Vector2(T - 8, T - 4)))
			world.draw_rect(Rect2(tl + Vector2(9, 8), Vector2(T - 18, 3)), col.lightened(0.35))
			world.draw_circle(mid + Vector2(0, -4), 5.5, Color("#1b1b1b"))
			world.draw_rect(Rect2(mid + Vector2(-2, -2), Vector2(4, 12)), Color("#1b1b1b"))
		"=":
			var gc := Color("#9aa1ad", 0.25 if m.gates_open else 1.0)
			for k in 4:
				var bx := tl.x + 7 + k * 11
				world.draw_line(Vector2(bx, tl.y), Vector2(bx, tl.y + T), gc.darkened(0.3), 5.0)
				world.draw_line(Vector2(bx - 1, tl.y), Vector2(bx - 1, tl.y + T), gc.lightened(0.2), 1.5)
			world.draw_rect(Rect2(tl + Vector2(0, 8), Vector2(T, 5)), gc.darkened(0.2))
		"_":
			var pressed := m.object_at(c) == "O" or m.player == c
			var hh := 6.0 if pressed else 12.0
			world.draw_style_box(Style.box(Color("#c9a04a"), 4, 0 if pressed else 4), Rect2(tl + Vector2(5, T - hh - 2), Vector2(T - 10, hh)))
		"@":
			var on := m.checkpoint_cell == c
			world.draw_line(tl + Vector2(14, T - 4), tl + Vector2(14, 6), Color("#c9a77a"), 4.0)
			var fpts := PackedVector2Array()
			for k in 5:
				fpts.append(tl + Vector2(16 + k * 6, 6 + sin(m.time * 6.0 - k) * 1.5 * k / 4.0))
			for k in range(4, -1, -1):
				fpts.append(tl + Vector2(16 + k * 6, 20 + sin(m.time * 6.0 - k) * 1.5 * k / 4.0))
			world.draw_colored_polygon(fpts, Color("#3fd17a") if on else Color("#8d8d96"))
		"^":
			for k in 3:
				var bx := tl.x + 4 + k * 14
				var tip := Vector2(bx + 7, tl.y + T - 24)
				world.draw_colored_polygon(PackedVector2Array([Vector2(bx, tl.y + T), tip, Vector2(bx + 7, tl.y + T)]), Color("#e6eaf0"))
				world.draw_colored_polygon(PackedVector2Array([Vector2(bx + 7, tl.y + T), tip, Vector2(bx + 14, tl.y + T)]), Color("#8d96a6"))
		"f":
			world.draw_style_box(Style.box(Color("#5a3a2a"), 3, 3), Rect2(tl + Vector2(4, T - 9), Vector2(T - 8, 9)))
			if m.fire_active(c):
				var flick := sin(m.time * 30.0 + c.x) * 3.0
				Gfx.draw_glow(world, mid, T * 0.9, Color(1, 0.5, 0.1, 0.55))
				world.draw_colored_polygon(PackedVector2Array([tl + Vector2(5, T - 8), mid + Vector2(flick, -T * 0.48), tl + Vector2(T - 5, T - 8)]), Color("#ff5a1a"))
				world.draw_colored_polygon(PackedVector2Array([tl + Vector2(11, T - 8), mid + Vector2(-flick, -T * 0.25), tl + Vector2(T - 11, T - 8)]), Color("#ffa52a"))
				world.draw_colored_polygon(PackedVector2Array([tl + Vector2(17, T - 8), mid + Vector2(flick * 0.5, -T * 0.02), tl + Vector2(T - 17, T - 8)]), Color("#fff0a0"))
			else:
				world.draw_circle(mid + Vector2(0, T * 0.3), 3.0, Color("#ff7a1a", 0.7))
		"X":
			var open := m.purple >= m.required
			if open:
				Gfx.draw_glow(world, mid, T * 1.3, Color(1, 0.8, 0.3, 0.45 + 0.15 * sin(m.time * 4.0)))
			world.draw_rect(Rect2(tl + Vector2(6, 12), Vector2(T - 12, T - 12)), Color("#0b0806"))
			world.draw_circle(mid + Vector2(0, 4), T * 0.36, Color("#0b0806"))
			world.draw_arc(mid + Vector2(0, 4), T * 0.42, PI, TAU, 20, Color("#ffd23a") if open else Color("#7d6a48"), 6.0, true)
			world.draw_rect(Rect2(tl + Vector2(3, 4 + T * 0.5), Vector2(6, T * 0.5 - 4)), Color("#ffd23a") if open else Color("#7d6a48"))
			world.draw_rect(Rect2(tl + Vector2(T - 9, 4 + T * 0.5), Vector2(6, T * 0.5 - 4)), Color("#ffd23a") if open else Color("#7d6a48"))
			if open:
				world.draw_rect(Rect2(tl + Vector2(10, 16), Vector2(T - 20, T - 16)), Color("#ffd23a", 0.25 + 0.15 * sin(m.time * 5.0)))


func _draw_object(o: String, p: Vector2) -> void:
	match o:
		"O":
			world.draw_circle(p + Vector2(2, 5), T * 0.44, Color(0, 0, 0, 0.3))
			var lt: float = land_fx.get(Vector2i((p / T).floor()), 9.0)
			var sq := exp(-lt * 9.0) * cos(lt * 28.0) * 0.18  # leérkezéskor lapul, visszarugózik
			world.draw_set_transform(p + Vector2(0, T * 0.45 * sq), 0.0, Vector2(1.0 + sq, 1.0 - sq))
			Gfx.draw_sphere(world, Vector2.ZERO, T * 0.45, Color("#9a9286"), 0.35)
			world.draw_set_transform(Vector2.ZERO)
			var rot := Transform2D(p.x / (T * 0.45), p)  # gurulás: a minta a vízszintes helyzettel forog
			world.draw_polyline(rot * PackedVector2Array([Vector2(4, -14), Vector2(8, -4), Vector2(2, 4)]), Color(0, 0, 0, 0.3), 2.0, true)
			world.draw_circle(rot * Vector2(-8, 6), 3.0, Color(0, 0, 0, 0.18))
			world.draw_circle(rot * Vector2(-3, -9), 2.0, Color(0, 0, 0, 0.18))
		"v", "r":
			var col := Color("#a64dff") if o == "v" else Color("#ff2d40")
			var t := model.time + p.x * 0.01
			Gfx.draw_glow(world, p, T * 0.55, Color(col, 0.45))
			Gfx.draw_gem(world, p + Vector2(0, sin(t * 2.5) * 1.5), T * 0.36, col)
			var sp := 0.5 + 0.5 * sin(t * 4.0)
			Gfx.draw_sparkle(world, p + Vector2(8, -9), 4.0 * sp * sp)
		"c":
			world.draw_style_box(Style.box(Color("#8a5a2b"), 4, 4), Rect2(p - Vector2(19, 10), Vector2(38, 26)))
			world.draw_style_box(Style.box(Color("#b07840"), 8, 0), Rect2(p - Vector2(19, 18), Vector2(38, 12)))
			for bx in [-12.0, 9.0]:
				world.draw_rect(Rect2(p + Vector2(bx, -18), Vector2(4, 34)), Color("#e8c24a"))
			world.draw_style_box(Style.box(Color("#ffd84a"), 2, 2), Rect2(p - Vector2(4, 8), Vector2(8, 10)))
		"g", "i":
			var kc := Color("#f2c230") if o == "g" else Color("#d6dee6")
			world.draw_arc(p + Vector2(-8, 0), 7.0, 0.0, TAU, 16, kc.darkened(0.3), 6.0, true)
			world.draw_arc(p + Vector2(-8, 0), 7.0, 0.0, TAU, 16, kc, 3.5, true)
			world.draw_line(p + Vector2(-1, 0), p + Vector2(16, 0), kc, 4.5)
			world.draw_line(p + Vector2(10, 0), p + Vector2(10, 7), kc, 3.5)
			world.draw_line(p + Vector2(15, 0), p + Vector2(15, 6), kc, 3.5)
			world.draw_line(p + Vector2(-1, -1.5), p + Vector2(15, -1.5), kc.lightened(0.5), 1.0)
		"H":
			world.draw_line(p + Vector2(-10, 14), p + Vector2(8, -8), Color("#8b6a45"), 6.0)
			world.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -18), p + Vector2(16, -2), p + Vector2(10, 4), p + Vector2(-6, -12)]), Color("#aab3bd"))
			world.draw_line(p + Vector2(0, -18), p + Vector2(16, -2), Color.WHITE, 2.0)
		"h":
			Gfx.draw_sphere(world, p + Vector2(0, 5), 11.0, Color("#e2384d"))
			world.draw_style_box(Style.box(Color("#cfd6dc"), 2, 2), Rect2(p + Vector2(-4, -14), Vector2(8, 10)))
		"+":
			Gfx.draw_glow(world, p, 26.0, Color(1, 0.4, 0.5, 0.5))
			var hc := Color("#ff4f6e")
			world.draw_circle(p + Vector2(-6, -3), 8.0, hc)
			world.draw_circle(p + Vector2(6, -3), 8.0, hc)
			world.draw_colored_polygon(PackedVector2Array([p + Vector2(-13.5, 0), p + Vector2(13.5, 0), p + Vector2(0, 15)]), hc)
			world.draw_circle(p + Vector2(-8, -5), 3.0, Color(1, 1, 1, 0.6))


func _draw_torch(p: Vector2) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	world.draw_rect(Rect2(p + Vector2(-6, 2), Vector2(12, 4)), Color("#3a3a40"))
	world.draw_line(p + Vector2(0, 12), p + Vector2(0, -4), Color("#6b4a2b"), 5.0)
	Gfx.draw_glow(world, p + Vector2(0, -10), 30.0, Color(1, 0.6, 0.2, 0.6))
	var fl := sin(t * 17.0 + p.x) * 2.0
	world.draw_colored_polygon(PackedVector2Array([p + Vector2(-6, -4), p + Vector2(fl, -22), p + Vector2(6, -4)]), Color("#ff6a1a"))
	world.draw_colored_polygon(PackedVector2Array([p + Vector2(-3, -4), p + Vector2(-fl * 0.5, -14), p + Vector2(3, -4)]), Color("#ffe080"))


func _draw_enemy(e: Dictionary, p: Vector2) -> void:
	var tm := model.time
	if e.kind == "S":
		var dx: float = e.dir.x if e.dir.x != 0 else 1.0
		# kígyózó test: a farok felől a fej felé, szinuszos hullámmal, csíkos mintával
		for k in range(5, -1, -1):
			var sp := p + Vector2(-dx * (k * 7.0 - 6.0), 10.0 + sin(tm * 9.0 - k * 1.1) * 3.5)
			Gfx.draw_sphere(world, sp, 8.5 - k * 0.9, Color("#5fbf3a") if k % 2 == 0 else Color("#e8c23a"), 0.5)
		var hp := p + Vector2(dx * 10, 3 + sin(tm * 9.0 + 1.1) * 2.0)
		Gfx.draw_sphere(world, hp, 10.0, Color("#6fd44a"), 0.6)
		world.draw_circle(hp + Vector2(dx * 4, -4), 3.2, Color.WHITE)
		world.draw_circle(hp + Vector2(dx * 5, -4), 1.7, Color.BLACK)
		if fmod(tm, 1.2) < 0.35:  # nyelvöltögetés
			var tip := hp + Vector2(dx * 18, 4)
			world.draw_line(hp + Vector2(dx * 8, 4), tip, Color("#ff3355"), 1.8)
			world.draw_line(tip, tip + Vector2(dx * 4, -3), Color("#ff3355"), 1.5)
			world.draw_line(tip, tip + Vector2(dx * 4, 3), Color("#ff3355"), 1.5)
	else:
		var bob := sin(tm * 3.0) * 2.0
		var bp := p + Vector2(0, bob)
		world.draw_line(Vector2(p.x, floorf(p.y / T) * T - T * 2), bp, Color("#d0d0d0", 0.45), 1.0)
		for k in 4:
			var a := 0.5 + k * 0.7
			var wig := sin(tm * 10.0 + k * 1.7) * 0.12
			for sgn in [-1.0, 1.0]:
				var knee: Vector2 = bp + Vector2(sgn * cos(a + wig * sgn), sin(a) * 0.3 - 0.6) * 16.0
				world.draw_polyline(PackedVector2Array([bp, knee, knee + Vector2(sgn * 6, 11 + wig * 10.0)]), Color("#1d1424"), 3.0, true)
		Gfx.draw_sphere(world, bp + Vector2(0, -6), 11.0, Color("#4a3560"), 0.6)  # potroh
		Gfx.draw_sphere(world, bp + Vector2(0, 5), 8.0, Color("#3a2850"), 0.5)  # fej
		world.draw_line(bp + Vector2(-4, -10), bp + Vector2(0, -2), Color("#ff3a5a", 0.6), 2.0)  # mintázat
		world.draw_line(bp + Vector2(4, -10), bp + Vector2(0, -2), Color("#ff3a5a", 0.6), 2.0)
		for ex in [-4.0, -1.5, 1.5, 4.0]:
			world.draw_circle(bp + Vector2(ex, 4 - absf(ex) * 0.3), 1.6, Color("#ff3030"))
		world.draw_line(bp + Vector2(-2, 11), bp + Vector2(-3, 15), Color("#e8e0d0"), 1.5)  # csáprágók
		world.draw_line(bp + Vector2(2, 11), bp + Vector2(3, 15), Color("#e8e0d0"), 1.5)


## Saját bányász figura: narancs overall, sárga sisak lámpával; jár, pislog, kalapáccsal üt.
func _draw_player(p: Vector2) -> void:
	var f := last_f
	var moving := anim_t < 1.0
	var tm := model.time
	var swing := sin(walk) if moving else 0.0
	var bob := (-absf(sin(walk)) * 3.0) if moving else sin(tm * 2.2) * 0.8  # lépés / légzés
	var hurt := model.invuln > 0.0
	world.draw_set_transform(Vector2.ZERO)
	world.draw_circle(p + Vector2(0, 22), 12.0, Color(0, 0, 0, 0.25))
	# dőlés a haladás irányába és kis "megállási" rugózás, a talppont körül
	var settle := sin(idle_t * 26.0) * exp(-idle_t * 11.0) * 0.07 if idle_t < 0.4 else 0.0
	var feet := p + Vector2(0, 22)
	world.draw_set_transform_matrix(Transform2D(lean, Vector2(1.0 + settle, 1.0 - settle), 0.0, feet) * Transform2D(0.0, -feet))
	var q := p + Vector2(0, bob)
	# lábak (felváltva lépnek)
	world.draw_style_box(Style.box(Color("#3a3a46"), 3, 0), Rect2(q + Vector2(-9 + swing * 3.0 * f, 8 - maxf(0.0, swing) * 3.0), Vector2(7, 14)))
	world.draw_style_box(Style.box(Color("#3a3a46"), 3, 0), Rect2(q + Vector2(2 - swing * 3.0 * f, 8 - maxf(0.0, -swing) * 3.0), Vector2(7, 14)))
	world.draw_rect(Rect2(q + Vector2(-10 + swing * 3.0 * f, 19 - maxf(0.0, swing) * 3.0), Vector2(9, 4)), Color("#5a3a22"))
	world.draw_rect(Rect2(q + Vector2(1 - swing * 3.0 * f, 19 - maxf(0.0, -swing) * 3.0), Vector2(9, 4)), Color("#5a3a22"))
	# test, kezek
	var body := Color("#ff4040") if hurt and fmod(model.invuln, 0.2) < 0.1 else Color("#e8741e")
	world.draw_style_box(Style.box(body, 6, 3), Rect2(q + Vector2(-11, -6), Vector2(22, 18)))
	world.draw_rect(Rect2(q + Vector2(-6, -2), Vector2(12, 7)), body.darkened(0.15))
	world.draw_circle(q + Vector2(-f * 12, 4 - swing * 3.0), 3.5, Color("#f2c49a"))
	var hand := q + Vector2(f * 12, 4 + swing * 3.0)
	# fej, szem (pislog), sisak lámpával
	Gfx.draw_sphere(world, q + Vector2(0, -12), 9.0, Color("#f2c49a"), 0.3)
	if fmod(tm + 0.7, 3.4) < 0.12:
		world.draw_line(q + Vector2(f * 3, -13), q + Vector2(f * 6, -13), Color.BLACK, 1.5)
	else:
		world.draw_circle(q + Vector2(f * 4.5, -13), 1.8, Color.BLACK)
	world.draw_line(q + Vector2(f * 1, -8), q + Vector2(f * 6, -8.5), Color("#a0603a"), 1.5)  # mosoly
	world.draw_colored_polygon(PackedVector2Array([q + Vector2(-11, -14), q + Vector2(-9, -22), q + Vector2(-4, -25), q + Vector2(4, -25), q + Vector2(9, -22), q + Vector2(11, -14)]), Color("#f5d020"))
	world.draw_rect(Rect2(q + Vector2(-12, -15), Vector2(24, 3)), Color("#d4ab10"))
	Gfx.draw_glow(world, q + Vector2(f * 10, -19), 14.0, Color(1, 1, 0.8, 0.8))
	world.draw_circle(q + Vector2(f * 10, -19), 3.5, Color("#fffbe0"))
	if model.has_hammer:
		var dirv := Vector2(model.facing) if model.facing != Vector2i.ZERO else Vector2(f, 0)
		var ang := dirv.angle()
		if model.hammer_cd > 0.0:  # suhintás: ív a nézési irány körül
			var k := 1.0 - model.hammer_cd / 0.3
			ang += lerpf(-1.3, 0.6, ease(k, 0.5))
			world.draw_arc(q, T * 0.55, dirv.angle() - 1.3, ang, 12, Color(1, 1, 1, 0.35 * (1.0 - k)), 6.0, true)
		else:
			ang = -PI / 2 - f * 0.9  # nyugalomban a vállon
		var hp := q + Vector2.from_angle(ang) * T * 0.5
		world.draw_line(hand if model.hammer_cd > 0.0 else q, hp, Color("#8b6a45"), 4.0)
		world.draw_set_transform(hp, ang + PI / 2)
		world.draw_style_box(Style.box(Color("#9aa3ad"), 3, 2), Rect2(-9, -5, 18, 9))
	world.draw_set_transform(Vector2.ZERO)
