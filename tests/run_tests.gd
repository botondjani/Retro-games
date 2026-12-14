extends SceneTree
## Fej nélküli tesztek: godot --headless --path . -s res://tests/run_tests.gd

var failures := 0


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
	for g: Dictionary in Games.LIST:
		check(current_scene.find_child("Game_" + g.id, true, false) != null, "kártya: " + g.title)

	print("Jelenetváltás és vissza")
	var btn: Button = current_scene.find_child("Game_cave", true, false)
	btn.pressed.emit()
	await frames()
	check(current_scene.scene_file_path == "res://scenes/controls_test.tscn", "játék megnyílt")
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
	check(int(save.get_value("cave", "test_presses", 0)) >= 1, "A lenyomás elmentve")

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
	check(game.panel != null and game.panel.get_child_count() == 5, "pályaválasztó: cím, szöveg, 3 pálya")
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
	router.back_to_menu()
	await frames()

	print("\n%s (%d hiba)" % ["SIKERES" if failures == 0 else "SIKERTELEN", failures])
	quit(1 if failures else 0)
