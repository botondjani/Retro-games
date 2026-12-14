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

	print("Golyólövő: nincs D-pad")
	router.open_game("chain")
	await frames()
	check(current_scene.controls.pads.size() == 2, "csak A + B")
	router.back_to_menu()
	await frames()

	print("\n%s (%d hiba)" % ["SIKERES" if failures == 0 else "SIKERTELEN", failures])
	quit(1 if failures else 0)
