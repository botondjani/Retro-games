extends SceneTree
## Fej nélküli tesztek: godot --headless --fixed-fps 60 --path . -s res://tests/run_tests.gd
## (--fixed-fps: a move_and_slide fizikai képkockán kívül a képkockaidőt használja, így az fix 1/60 mp)

var failures := 0
var sections_done := 0  # a félbeszakadt (szkripthibás) szakaszok is hibának számítsanak


func check(cond: bool, msg: String) -> void:
	print(("  OK   " if cond else "  FAIL ") + msg)
	if not cond:
		failures += 1


func frames(n := 3) -> void:
	for i in n:
		await process_frame


func touch(pos: Vector2, pressed: bool, index := 0) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = root.get_final_transform() * pos  # nézetablak -> ablak koordináta
	ev.pressed = pressed
	root.push_input(ev)


func chain(colors: Array, speed := 0.0) -> ChainModel:
	var m := ChainModel.new()
	m.spawning = false
	m.speed = speed
	m.length = 2000.0
	for i in colors.size():
		m.balls.append(m.new_ball(colors[i], 100.0 + i * ChainModel.D))
	return m


func test_chain_model() -> void:
	print("Golyólánc logika")
	var levels: Array = []
	var m := chain([0, 1, 1, 2])
	m.exploded.connect(func(r: Array, l: int) -> void: levels.append([r.size(), l]))
	m.insert(1, false, 1)
	check(m.last_insert_exploded and m.balls.size() == 2 and levels == [[3, 1]], "3 egyforma -> robban")
	check(m.segments().size() == 2, "rés maradt a láncban")
	for i in 60:
		m.update(1.0 / 60.0)
	check(m.balls[1].dist == 100.0 + 4 * ChainModel.D, "eltérő színű résszélek: az elülső rész áll")

	m = chain([0, 1, 2])
	m.insert(1, true, 3)
	check(not m.last_insert_exploded and m.balls.size() == 4, "nem egyező beillesztés: nincs robbanás")
	check(m.balls[2].color == 3 and m.balls[3].dist == 100.0 + 3 * ChainModel.D, "a beillesztés előre tolja a lánc elejét")

	levels.clear()
	m = chain([0, 0, 1, 1, 0])
	m.exploded.connect(func(r: Array, l: int) -> void: levels.append([r.size(), l]))
	m.insert(3, true, 1)
	for i in 120:
		m.update(1.0 / 60.0)
	check(levels == [[3, 1], [3, 2]], "egyező résszélek: visszagurul és kombót robbant")
	check(m.balls.is_empty(), "a kombó után üres a lánc")

	m = chain([0, 1, 1, 2], 50.0)
	m.balls[1].power = ChainModel.Power.REVERSE
	var d0 := m.balls[0].dist
	m.insert(1, false, 1)
	m.update(0.5)
	check(m.reverse_left > 0.0 and m.balls[0].dist < d0, "visszafelé erősítő: a lánc hátrál")

	m = chain([0, 1, 1, 2, 3, 3, 0, 2])
	m.balls[1].power = ChainModel.Power.BOMB
	m.insert(1, false, 1)
	check(m.balls.size() == 4 and m.balls[0].color == 3, "bomba: a két szomszéd is eltűnik (%d maradt)" % m.balls.size())

	var ended := [false]
	m = chain([0], 100.0)
	m.balls[0].dist = m.length - 1.0
	m.reached_end.connect(func() -> void: ended[0] = true)
	m.update(0.1)
	check(ended[0], "a lánc eleje elérte a véget")

	m = ChainModel.new()
	m.colors = 4
	m.length = 3000.0
	m.speed = 40.0
	m.rush_until = 500.0
	for i in 120:
		m.update(1.0 / 60.0)
	var contiguous := m.segments().size() == 1
	var max_run := 0
	var run := 0
	for i in m.balls.size():
		run = run + 1 if i > 0 and m.balls[i].color == m.balls[i - 1].color else 1
		max_run = maxi(max_run, run)
	check(m.front_dist() >= 400.0 and contiguous, "beguruláskor gyorsan és egyben jön a lánc")
	check(max_run <= 2, "a láncban nincs 3 egyforma egymás után")
	sections_done += 1


const BT := 40.0


func ball_steps(g, n: int, dir := 0.0, jump := false) -> void:
	for i in n:
		if g.state == g.State.DEAD:
			g._physics_process(1.0 / 60.0)
		elif g.state == g.State.PLAY:
			g.step(1.0 / 60.0, dir, jump and i == 0)


func find_cell(g, ch: String) -> Vector2i:
	for y in g.h:
		var x: int = g.rows[y].find(ch)
		if x >= 0:
			return Vector2i(x, y)
	return Vector2i(-1, -1)


## Az oszlopban lefelé nincs se talaj, se víz a pálya aljáig.
func _pit(g, x: int, y: int) -> bool:
	for yy in range(y + 1, g.h):
		if g.solid(x, yy) or g.cell(x, yy) == "W":
			return false
	return true


## Egyszerű bot: jobbra gurul, és ugrik fal, gödör, tüske vagy ellenség előtt.
func ball_bot(g) -> Array:
	var p: Vector2 = g.player.position
	var r: float = g.player.radius()
	var c := Vector2i(floori(p.x / BT), floori(p.y / BT))
	var front := (c.x + 1) * BT - (p.x + r)
	var jump := false
	if g.solid(c.x + 1, c.y) and front < 16.0:
		jump = true
	# feneketlen gödör előtt ugrik (lépcsőn, lejtőn, falról lefelé csak legurul)
	if g.player.is_on_floor() and _pit(g, c.x + 1, c.y) and front < 12.0:
		jump = true
	for k in [1, 2]:
		if g.cell(c.x + k, c.y) == "^" and (c.x + k) * BT - (p.x + r) < 16.0:  # az utolsó pillanatban
			jump = true
	for e: Dictionary in g.enemies:
		if e.alive and e.pos.x > p.x and e.pos.x - p.x < 120.0 and absf(e.pos.y - p.y) < 30.0:
			jump = true
	if g.player.in_water:
		jump = true
	return [1.0, jump]


func test_ball_game(router: Node, save: Node) -> void:
	print("Labda kaland")
	router.open_game("ball")
	await frames()
	var g = current_scene
	check(g.panel != null and g.panel.find_children("Btn*", "Button", true, false).size() == 6, "pályaválasztó: 6 pálya")
	check(g.count_eggs(0) == 12 and g.count_eggs(1) == 9 and g.count_eggs(2) == 7, "tojások száma a pályákon")
	g.start_level(0)
	await frames()
	ball_steps(g, 60)
	check(g.player.is_on_floor(), "a labda leér a talajra és megáll")
	var y0: float = g.player.position.y
	var top := y0
	g.step(1.0 / 60.0, 0.0, true)
	for i in 60:
		g.step(1.0 / 60.0, 0.0, false)
		top = minf(top, g.player.position.y)
	var jh := y0 - top
	check(jh > 115.0 and jh < 140.0, "normál ugrásmagasság ~3,2 csempe (%.0f px)" % jh)
	ball_steps(g, 60, 1.0)
	check(absf(g.player.velocity.x - 255.0) < 1.0, "gurulás végsebességre gyorsul")

	print("  formák és víz (2. pálya)")
	g.start_level(1)
	await frames()
	var lc := find_cell(g, "L")
	g.player.position = Vector2(lc) * BT + Vector2(20, 22)
	ball_steps(g, 2)
	check(g.player.form == BallPlayer.Form.LIGHT, "átváltó: könnyű forma")
	var light_jump: float = BallPlayer.STATS[BallPlayer.Form.LIGHT].jump ** 2 / (2.0 * BallPlayer.STATS[BallPlayer.Form.LIGHT].grav)
	check(light_jump > 4.5 * BT, "a könnyű forma magasabbra ugrik (%.0f px)" % light_jump)
	g.player.position = Vector2(20 * BT + 20, 16 * BT + 20)
	g.player.velocity = Vector2.ZERO
	ball_steps(g, 120)
	check(g.player.position.y < 15 * BT + 20, "könnyű forma: felúszik a víz tetejére (y=%.0f)" % g.player.position.y)
	g.player.set_form(BallPlayer.Form.HEAVY)
	ball_steps(g, 120)
	check(g.player.position.y > 16 * BT, "nehéz forma: lesüllyed a tó aljára (y=%.0f)" % g.player.position.y)
	g.player.set_form(BallPlayer.Form.NORMAL)
	g.player.position = Vector2(70 * BT, 14 * BT + 20)
	g.player.velocity = Vector2.ZERO
	ball_steps(g, 90, 1.0)
	check(g.crates.has(Vector2i(72, 14)), "normál forma nem töri a ládát")
	g.player.set_form(BallPlayer.Form.HEAVY)
	ball_steps(g, 90, 1.0)
	check(not g.crates.has(Vector2i(72, 14)) and g.player.position.x > 73 * BT, "nehéz forma áttöri a ládát")

	print("  veszélyek (1. pálya)")
	g.start_level(0)
	await frames()
	var kc := find_cell(g, "K")
	g.player.position = Vector2(kc) * BT + Vector2(20, 22)
	ball_steps(g, 2)
	check(g.checkpoint_cell == kc, "ellenőrzőpont aktiválva")
	var sc := find_cell(g, "^")
	g.player.position = Vector2(sc) * BT + Vector2(20, 22)
	ball_steps(g, 2)
	check(g.state == g.State.DEAD and g.lives == 2, "tüske: élet elveszett")
	ball_steps(g, 70)
	check(g.state == g.State.PLAY and g.player.position.distance_to(g.checkpoint) < 30.0, "újraéledés az ellenőrzőponton")
	var e: Dictionary = g.enemies[0]
	g.player.position = e.pos + Vector2(0, -40)
	g.player.velocity = Vector2(0, 300)
	ball_steps(g, 6)
	check(not e.alive and g.state == g.State.PLAY, "ellenség eltaposva felülről")
	var xc := find_cell(g, "X")
	g.player.position = Vector2(xc) * BT + Vector2(20, 22)
	ball_steps(g, 2)
	check(g.state == g.State.WON and int(save.get_value("ball", "unlocked", 1)) >= 2, "kijárat: pálya teljesítve, következő feloldva")

	print("  végigjátszhatóság (bot)")
	for lvl in BallLevels.META.size():
		g.start_level(lvl)
		await frames()
		var t := 0
		while t < 60 * 150 and g.state != g.State.WON and g.state != g.State.OVER:
			if g.state == g.State.DEAD:
				g._physics_process(1.0 / 60.0)
			else:
				var inp := ball_bot(g)
				g.step(1.0 / 60.0, inp[0], inp[1])
			t += 1
		check(g.state == g.State.WON, "%d. pálya végigjátszható (%d mp, %d élet, %d/%d tojás, x=%d)" % [lvl + 1, t / 60, g.lives, g.collected.size(), g.eggs_total, int(g.player.position.x / BT)])
	router.back_to_menu()
	await frames()
	sections_done += 1



func cave(rows: Array, meta := {}) -> CaveModel:
	var m := CaveModel.new()
	m.load_level(rows, meta)
	return m


func cave_wait(m: CaveModel, sec: float) -> void:
	for i in int(sec / 0.05):
		m.update(0.05, Vector2i.ZERO)


## Lépéssor lejátszása (U/D/L/R lépés, A kalapács, W várakozás), lépésenként 0,2 mp idővel.
func cave_play(m: CaveModel, moves: String) -> void:
	var dirs := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}
	for ch in moves:
		if dirs.has(ch):
			m.try_move(dirs[ch])
		elif ch == "A":
			m.use_hammer()
		cave_wait(m, 0.2)
		if m.state != "play":
			return


func test_cave_model() -> void:
	print("Kincsbarlang modell")
	var R := Vector2i.RIGHT
	var m := cave(["#####", "#.O.#", "#...#", "#P..#", "#####"])
	cave_wait(m, 0.5)
	check(m.object_at(Vector2i(2, 3)) == "O", "a kő leesik a talajig")
	m = cave(["######", "#.O.P#", "#.O.##", "######"])
	cave_wait(m, 0.5)
	check(m.object_at(Vector2i(1, 2)) == "O", "a kő legurul a másik kőről")
	m = cave(["#####", "#.O.#", "#.:.#", "#P..#", "#####"])
	cave_wait(m, 0.5)
	check(m.object_at(Vector2i(2, 1)) == "O", "a levél megtartja a követ")
	m = cave(["#####", "#.O.#", "#...#", "#.P.#", "#####"])
	cave_wait(m, 0.5)
	check(m.state == "dead" and m.lives == 2, "a zuhanó kő agyonnyom")
	m = cave(["#####", "#.O.#", "#.P.#", "#####"])
	cave_wait(m, 0.5)
	check(m.state == "play", "a nyugvó követ rövid ideig tartja a fej")
	cave_wait(m, 0.7)
	check(m.state == "dead", "túl sokáig tartva összenyom")
	m = cave(["######", "#PO..#", "######"])
	check(m.try_move(R) and m.object_at(Vector2i(3, 1)) == "O" and m.player == Vector2i(2, 1), "kő eltolása")
	m = cave(["#####", "#PO##", "#####"])
	check(not m.try_move(R) and m.player == Vector2i(1, 1), "fal előtti kő nem tolható")
	m = cave(["#####", "#P:.#", "#####"])
	m.try_move(R)
	check(m.terrain_at(Vector2i(2, 1)) == ".", "levél átásása")
	m = cave(["######", "#PgG.#", "######"])
	m.try_move(R)
	check(m.keys.G == 1, "kulcs felvéve")
	check(m.try_move(R) and m.terrain_at(Vector2i(3, 1)) == "." and m.keys.G == 0, "ajtó kinyitva a kulccsal")
	m = cave(["#####", "#PI.#", "#####"])
	check(not m.try_move(R), "kulcs nélkül zárva")
	m = cave(["#####", "#Pc.#", "#####"], {"chests": ["r"]})
	m.try_move(R)
	check(m.player == Vector2i(1, 1) and m.object_at(Vector2i(2, 1)) == "r", "láda kinyitva, tartalma előkerül")
	m.move_cd = 0.0
	m.try_move(R)
	check(m.red == 1, "piros gyémánt felvéve")
	m = cave(["#####", "#PvX#", "#####"], {"required": 2})
	m.try_move(R)
	check(not m.try_move(R) and m.state == "play", "kevés gyémánttal zárva a kijárat")
	m.required = 1
	check(m.try_move(R) and m.state == "won", "elég gyémánttal kijutás")
	m = cave(["#######", "#P_=..#", "#######"])
	m.try_move(R)
	m.update(0.01, Vector2i.ZERO)
	check(m.gates_open, "nyomólap nyitja a rácsot")
	check(m.try_move(R), "át lehet menni a nyitott rácson")
	m.update(0.01, Vector2i.ZERO)
	check(m.gates_open, "a rácson állva nem csukódik rá")
	m.try_move(R)
	m.update(0.01, Vector2i.ZERO)
	check(not m.gates_open, "lap elengedve a rács bezárul")
	m = cave(["######", "#PH%.#", "######"])
	m.try_move(R)
	m.use_hammer()
	check(m.has_hammer and m.terrain_at(Vector2i(3, 1)) == ".", "kalapács töri a repedt falat")
	m = cave(["#######", "#PHS..#", "#######"])
	m.try_move(R)
	m.use_hammer()
	check(m.enemies[0].alive == false, "kalapács legyőzi a kígyót")
	m = cave(["########", "#P..S..#", "########"])
	cave_wait(m, 2.0)
	check(m.hp < CaveModel.MAX_HP, "a kígyó megsebez")
	m = cave(["#####", "#Pf.#", "#####"])
	m.try_move(R)
	m.update(0.01, Vector2i.ZERO)
	check(m.hp == CaveModel.MAX_HP - 1, "az égő tűzcsapda sebez")
	m = cave(["#####", "#P^.#", "#####"])
	m.try_move(R)
	check(m.hp == CaveModel.MAX_HP - 1, "a tüske sebez")
	m = cave(["######", "#P@v.#", "######"])
	m.try_move(R)
	m.move_cd = 0.0
	m.try_move(R)
	check(m.purple == 1, "gyémánt felvéve az ellenőrzőpont után")
	m.return_to_checkpoint()
	check(m.lives == 2 and m.player == Vector2i(2, 1) and m.purple == 0 and m.object_at(Vector2i(3, 1)) == "v",
		"visszatérés az ellenőrzőponthoz: állapot visszaáll, egy élet elfogy")
	for i in CaveLevels.LEVELS.size():
		var L: Dictionary = CaveLevels.LEVELS[i]
		m = cave(L.map, L)
		cave_play(m, L.solution)
		check(m.state == "won" and m.purple >= m.required, "%d. pálya megoldása végigjátszható" % (i + 1))
	sections_done += 1


func test_cave_game(router: Node, save: Node) -> void:
	print("Kincsbarlang jelenet")
	router.open_game("cave")
	await frames()
	var game = current_scene
	check(game.controls.pads.size() == 6, "4 irány + A + B gomb")
	check(game.panel != null and game.panel.find_children("Btn*", "Button", true, false).size() == 7, "pályaválasztó: 6 pálya + szerkesztő")
	game.start_level(0)
	var start: Vector2i = game.model.player
	for i in 20:
		game.step(1.0 / 60.0, Vector2i.DOWN, false, false)
	check(game.model.player == start + Vector2i.DOWN, "lefelé lépés tartott iránnyal")
	check(game.hud.text.contains("Lila: 0/6"), "HUD: " + game.hud.text)
	game.step(1.0 / 60.0, Vector2i.ZERO, false, true)
	check(game.model.lives == 2 and game.model.player == start, "B: vissza az ellenőrzőponthoz egy életért")
	game.start_level(0)
	cave_play(game.model, CaveLevels.LEVELS[0].solution)
	game.step(1.0 / 60.0, Vector2i.ZERO, false, false)
	check(game.state == game.State.DONE and game.panel != null, "pálya teljesítve -> panel")
	check(int(save.get_value("cave", "unlocked", 1)) >= 2, "2. pálya feloldva")
	game.show_select()
	var b2: Button = game.panel.find_child("Btn1", true, false)
	check(b2 != null and not b2.disabled, "2. pálya választható")
	game.start_level(2)
	game.model.lives = 1
	game.model.return_to_checkpoint()
	game.step(1.0 / 60.0, Vector2i.ZERO, false, false)
	check(game.state == game.State.DONE and game.panel != null, "elfogyott élet -> vége panel")

	print("Kincsbarlang pályaszerkesztő")
	game.show_slots()
	game.open_editor(2)
	var ed = game.editor
	check(game.state == game.State.EDIT and ed.visible and not game.controls.visible, "szerkesztő nyitva, D-pad rejtve")
	ed.rows = ed.blank()
	ed.tile = "#"
	check(not ed.paint(Vector2i(0, 3)) and not ed.paint(Vector2i(1, 1)), "keret és Start nem írható felül")
	check(ed.paint(Vector2i(5, 3)) and ed.rows[3][5] == "#", "fal lerakva")
	ed.tile = "P"
	ed.paint(Vector2i(2, 1))
	check(ed.rows[1][2] == "P" and ed.rows[1][1] == "." and "".join(ed.rows).count("P") == 1, "Start áthelyezve (egyetlen)")
	ed.tile = "v"
	ed.paint(Vector2i(3, 1))
	ed.set_required(5)
	check(ed.required == 1, "kell: legfeljebb az összes lila (1)")
	check(game.model.object_at(Vector2i(3, 1)) == "v", "az előnézet követi a szerkesztést")
	ed.find_child("Próba", true, false).pressed.emit()
	check(game.state == game.State.PLAY and game.custom and game.controls.visible, "Próba: játék indul")
	check(save.get_value("cave_custom", "map_2") != null, "a pálya mentve")
	cave_play(game.model, "R" + "R".repeat(11) + "D".repeat(7))
	game.step(1.0 / 60.0, Vector2i.ZERO, false, false)
	check(game.state == game.State.DONE and game.panel.find_child("Btn0", true, false).text == "Vissza a szerkesztőbe", "saját pálya teljesítve")
	game.open_editor(2)
	check(ed.rows[1][3] == "v" and ed.required == 1, "mentett pálya visszatöltve")
	ed.find_child("Kész", true, false).pressed.emit()
	check(game.panel != null and game.panel.find_child("Btn2", true, false).text.contains("mentve"), "mentési hely jelölve")
	router.back_to_menu()
	await frames()
	sections_done += 1

func _initialize() -> void:
	create_timer(30.0).timeout.connect(func() -> void:
		print("IDŐTÚLLÉPÉS")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await frames()
	var save: Node = root.get_node("Save")
	var router: Node = root.get_node("Router")

	print("Mentés")
	save.set_value("test", "n", 42)
	save.load_data()
	check(int(save.get_value("test", "n")) == 42, "érték visszaolvasva lemezről")
	check(save.get_value("test", "missing", "def") == "def", "alapérték hiányzó kulcsra")

	print("Menü")
	change_scene_to_file("res://scenes/menu.tscn")
	await frames()
	print("Hang és zene")
	check(absf(Synth.freq("A4") - 440.0) < 0.01 and absf(Synth.freq("C#5") - 554.37) < 0.1, "hangjegy-frekvenciák")
	for id: String in Music.SONGS:
		var w := Music.get_song(id)
		check(w.loop_mode == AudioStreamWAV.LOOP_FORWARD and w.data.size() > Synth.RATE * 2 * 8, "zene: %s (ismétlődő, %d mp)" % [id, w.data.size() / 2 / Synth.RATE])
		# A keverő a loop_end mintát is kiolvassa: a puffer végén kell belül lennie (különben Androidon túlolvasás, összeomlás).
		check(w.loop_end < w.data.size() / 2, "zene: %s ismétlési vége a pufferen belül" % id)
	var audio: Node = root.get_node("Audio")
	var t0 := Time.get_ticks_msec()
	while audio._music.stream == null and Time.get_ticks_msec() - t0 < 5000:  # háttérszálon renderel
		await process_frame
	check(audio._song_id == "menu" and audio._music.stream is AudioStreamWAV, "a menüben a menü zenéje szól")
	for g: Dictionary in Games.LIST:
		check(current_scene.find_child("Game_" + g.id, true, false) != null, "kártya: " + g.title)

	print("Jelenetváltás és vissza")
	var btn: Button = current_scene.find_child("Game_cave", true, false)
	btn.pressed.emit()
	await frames()
	check(current_scene.scene_file_path == "res://scenes/cave_game.tscn", "játék megnyílt")
	check(router.current_game == "cave", "aktuális játék: cave")

	print("Érintéses vezérlés (4 irányú D-pad)")
	var tc = current_scene.controls
	check(tc.pads.size() == 6, "6 gomb (4 irány + A + B)")
	var left: Vector2 = tc.pads.move_left.position
	var a_pos: Vector2 = tc.pads.action_a.position
	touch(left, true, 0)
	touch(a_pos, true, 1)
	await frames()
	check(Input.is_action_pressed("move_left"), "bal irány nyomva érintésre")
	check(Input.is_action_pressed("action_a"), "A nyomva egyszerre (többujjas)")
	touch(left, false, 0)
	touch(a_pos, false, 1)
	await frames()
	check(not Input.is_action_pressed("move_left"), "bal irány felengedve")

	print("Vissza gomb")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames()
	check(current_scene.scene_file_path == "res://scenes/menu.tscn", "Android vissza -> menü")
	check(router.current_game == "", "aktuális játék törölve")

	test_chain_model()

	print("Golyólövő jelenet")
	router.open_game("chain")
	await frames()
	var game = current_scene
	check(game.controls.pads.size() == 0, "nincs képernyős gomb (érintéssel céloz)")
	check(game.panel != null and game.panel.find_children("Btn*", "Button", true, false).size() == 6, "pályaválasztó: 6 pálya")
	game.start_level(0)
	for i in 120:
		game._process(1.0 / 60.0)
	check(game.model.balls.size() > 10, "a lánc begurult (%d golyó)" % game.model.balls.size())
	var target: Vector2 = game.curve.sample_baked(game.model.balls[-1].dist)
	game.fire(target)
	for i in 30:
		game._process(1.0 / 60.0)
	check(game.shots.is_empty(), "a lövedék becsapódott")
	game.model.spawning = false
	game.model.balls.clear()
	await frames()
	check(game.state == game.State.WON, "üres lánc -> pálya teljesítve")
	check(int(save.get_value("chain", "unlocked", 1)) >= 2, "2. pálya feloldva")
	game.start_level(1)
	for i in 30:
		game._process(1.0 / 60.0)
	var shift: float = game.model.length - game.model.front_dist()
	for b in game.model.balls:
		b.dist += shift  # az egész lánc előre, rés nélkül
	game._process(1.0 / 60.0)
	check(game.state == game.State.DYING, "a lánc elérte a végét -> vesztés")
	for i in 600:
		game._process(1.0 / 60.0)
		if game.state == game.State.PLAY:
			break
	check(game.lives == 2 and game.state == game.State.PLAY, "egy élet elveszett, a pálya újraindult")
	router.go_back()
	await frames()
	check(paused and game.ui.has_node("Pause"), "vissza gomb játék közben: szünet")
	router.go_back()
	await frames()
	check(not paused and not game.ui.has_node("Pause"), "vissza gomb újra: folytatás")
	router.go_back()
	await frames()
	game.ui.get_node("Pause").find_child("Btn1", true, false).pressed.emit()
	await frames()
	check(not paused and game.state == game.State.SELECT, "szünetből pályaválasztó")
	router.back_to_menu()
	await frames()

	await test_ball_game(router, save)
	test_cave_model()
	await test_cave_game(router, save)
	check(sections_done == 4, "minden tesztszakasz végigfutott (szkripthiba nélkül)")

	print("\n%s (%d hiba)" % ["SIKERES" if failures == 0 else "SIKERTELEN", failures])
	quit(1 if failures else 0)
