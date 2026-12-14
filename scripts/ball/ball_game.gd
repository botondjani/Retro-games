extends Node2D
## Labdás platformer: a pályát szöveges rácsból építi fel (BallLevels), a labdát a BallPlayer mozgatja.

const T := BallLevels.TILE
const SOLID := "#/\\C"
const SPRING_V := 1150.0
const STOMP_V := 520.0
const ENEMY_R := 15.0
const ENEMY_SPEED := 70.0

enum State { SELECT, PLAY, DEAD, WON, OVER }

var state := State.SELECT
var level_idx := 0
var rows: Array[String] = []
var w := 0
var h := 0
var world: Node2D
var tiles: Node2D
var entities: Node2D
var water: Node2D
var player: BallPlayer
var camera: Camera2D
var controls: TouchControls
var crates := {}  # Vector2i -> StaticBody2D
var collected := {}  # Vector2i -> true
var enemies: Array = []  # {pos, dir, alive}
var eggs_total := 0
var checkpoint := Vector2.ZERO
var checkpoint_cell := Vector2i(-1, -1)
var checkpoint_form := BallPlayer.Form.NORMAL
var lives := 3
var dead_timer := 0.0
var level_time := 0.0
var fx: Array = []  # {pos, color, t}

var ui := CanvasLayer.new()
var hud := Label.new()
var panel: Control
var snd := {}
var font := ThemeDB.fallback_font


func _ready() -> void:
	Audio.play_song("ball")
	var sky := CanvasLayer.new()
	sky.layer = -1
	var bg := ColorRect.new()
	bg.color = Color("#9fd3ea")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.add_child(bg)
	add_child(sky)
	controls = TouchControls.new()
	controls.dpad = TouchControls.DPad.HORIZONTAL
	controls.buttons = ["action_a"]
	add_child(controls)
	ui.layer = 5
	add_child(ui)
	hud.position = Vector2(90, 18)
	hud.add_theme_font_size_override("font_size", 28)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 6)
	ui.add_child(hud)
	snd = {
		"jump": Synth.sfx("square", 300.0, 600.0, 0.1, 0.18), "egg": Synth.jingle(["A5", "E6"], 0.05, "pulse", 0.2),
		"form": Synth.sfx("tri", 200.0, 900.0, 0.25), "spring": Synth.sfx("square", 200.0, 1000.0, 0.18, 0.18),
		"crate": Synth.sfx("noise", 0.0, 0.0, 0.15, 0.35), "stomp": Synth.sfx("square", 400.0, 100.0, 0.1, 0.22),
		"check": Synth.jingle(["C5", "G5", "C6"], 0.07), "die": Synth.sfx("saw", 500.0, 50.0, 0.6, 0.3),
		"win": Synth.jingle(["C5", "E5", "G5", "C6", "G5", "C6"], 0.09),
	}
	show_select()


# ---------------------------------------------------------------- rács


func cell(x: int, y: int) -> String:
	if x < 0 or x >= w or y < 0 or y >= h:
		return "#" if y >= h or x < 0 or x >= w else "."
	return rows[y][x]


func solid(x: int, y: int) -> bool:
	return SOLID.contains(cell(x, y))


func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / T), floori(p.y / T))


func _set_cell(c: Vector2i, ch: String) -> void:
	var r := rows[c.y]
	rows[c.y] = r.substr(0, c.x) + ch + r.substr(c.x + 1)


static func count_eggs(idx: int) -> int:
	var n := 0
	for r: String in BallLevels.MAPS[BallLevels.META[idx].key]:
		n += r.count("E")
	return n


# ---------------------------------------------------------------- pálya felépítése


func start_level(idx: int) -> void:
	_clear_panel()
	if world:
		remove_child(world)  # azonnal: a régi pálya már ne rajzoljon
		world.queue_free()
	level_idx = idx
	rows.assign(BallLevels.MAPS[BallLevels.META[idx].key])
	h = rows.size()
	w = rows[0].length()
	crates.clear()
	collected.clear()
	enemies.clear()
	fx.clear()
	eggs_total = count_eggs(idx)
	lives = 3
	level_time = 0.0

	world = Node2D.new()
	add_child(world)
	move_child(world, 0)
	tiles = Node2D.new()
	tiles.draw.connect(_draw_tiles)
	world.add_child(tiles)
	entities = Node2D.new()
	entities.draw.connect(_draw_entities)
	world.add_child(entities)

	var ground := StaticBody2D.new()
	world.add_child(ground)
	var start := Vector2.ZERO
	for y in h:
		var x := 0
		while x < w:
			var ch := rows[y][x]
			if ch == "#":
				var x0 := x
				while x < w and rows[y][x] == "#":
					x += 1
				_add_rect(ground, Rect2(x0 * T, y * T, (x - x0) * T, T))
				continue
			var tl := Vector2(x * T, y * T)
			match ch:
				"/":
					_add_poly(ground, [tl + Vector2(0, T), tl + Vector2(T, T), tl + Vector2(T, 0)])
				"\\":
					_add_poly(ground, [tl, tl + Vector2(0, T), tl + Vector2(T, T)])
				"C":
					var body := StaticBody2D.new()
					body.set_meta("cell", Vector2i(x, y))
					_add_rect(body, Rect2(tl, Vector2(T, T)))
					world.add_child(body)
					crates[Vector2i(x, y)] = body
				"S":
					start = tl + Vector2(T * 0.5, T - BallPlayer.STATS[BallPlayer.Form.NORMAL].r)
				"e":
					enemies.append({"pos": tl + Vector2(T * 0.5, T - ENEMY_R), "dir": -1.0, "alive": true})
			x += 1

	_add_rect(ground, Rect2(-T, -4 * T, T, (h + 4) * T))  # láthatatlan falak a pálya két szélén
	_add_rect(ground, Rect2(w * T, -4 * T, T, (h + 4) * T))
	player = BallPlayer.new()
	player.position = start
	world.add_child(player)
	water = Node2D.new()
	water.draw.connect(_draw_water)
	world.add_child(water)
	camera = Camera2D.new()
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(w * T)
	camera.limit_bottom = int(h * T)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	world.add_child(camera)
	camera.position = start
	camera.make_current()
	checkpoint = start
	checkpoint_cell = Vector2i(-1, -1)
	checkpoint_form = BallPlayer.Form.NORMAL
	state = State.PLAY
	_update_hud()


func _add_rect(body: StaticBody2D, r: Rect2) -> void:
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = r.size
	cs.shape = shape
	cs.position = r.get_center()
	body.add_child(cs)


func _add_poly(body: StaticBody2D, pts: Array) -> void:
	var cs := CollisionShape2D.new()
	var shape := ConvexPolygonShape2D.new()
	shape.points = PackedVector2Array(pts)
	cs.shape = shape
	body.add_child(cs)


# ---------------------------------------------------------------- játékmenet


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		dead_timer -= delta
		if dead_timer <= 0.0:
			_respawn()
	elif state == State.PLAY:
		step(delta, Input.get_axis("move_left", "move_right"), Input.is_action_just_pressed("action_a"))


func _process(delta: float) -> void:
	for f in fx:
		f.t += delta
	fx = fx.filter(func(f: Dictionary) -> bool: return f.t < 0.6)
	if entities:
		entities.queue_redraw()


func step(delta: float, dir: float, jump: bool) -> void:
	level_time += delta
	var c := cell_of(player.position)
	player.in_water = cell(c.x, c.y) == "W"
	player.at_surface = player.in_water and cell(c.x, c.y - 1) != "W"
	var was_floor := player.is_on_floor()
	player.step(delta, dir, jump)
	if jump and was_floor and not player.is_on_floor():
		Audio.play_sfx(snd.jump)
	for i in player.get_slide_collision_count():
		var body := player.get_slide_collision(i).get_collider() as Node
		if body and body.has_meta("cell") and player.form == BallPlayer.Form.HEAVY:
			_break_crate(body)
	_check_cells()
	if state == State.PLAY:
		_update_enemies(delta)
	if state == State.PLAY and player.position.y > h * T + 100.0:
		die()
	camera.position = player.position
	_update_hud()


func _break_crate(body: Node) -> void:
	var c: Vector2i = body.get_meta("cell")
	if not crates.has(c):
		return
	crates.erase(c)
	body.get_parent().remove_child(body)  # azonnal tűnjön el az ütközők közül
	body.queue_free()
	_set_cell(c, ".")
	fx.append({"pos": Vector2(c) * T + Vector2(T, T) * 0.5, "color": Color("#a0703c"), "t": 0.0})
	Audio.play_sfx(snd.crate)
	tiles.queue_redraw()


func _circle_hits(r: Rect2) -> bool:
	var p := player.position
	var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
	return p.distance_to(q) < player.radius()


func _check_cells() -> void:
	var r := player.radius()
	var a := cell_of(player.position - Vector2(r, r))
	var b := cell_of(player.position + Vector2(r, r))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var c := Vector2i(x, y)
			var tl := Vector2(x * T, y * T)
			match cell(x, y):
				"E":
					if not collected.has(c) and player.position.distance_to(tl + Vector2(T, T) * 0.5) < r + 12.0:
						collected[c] = true
						Audio.play_sfx(snd.egg)
						fx.append({"pos": tl + Vector2(T, T) * 0.5, "color": Color.WHITE, "t": 0.0})
				"N", "L", "H":
					var f: BallPlayer.Form = {"N": BallPlayer.Form.NORMAL, "L": BallPlayer.Form.LIGHT, "H": BallPlayer.Form.HEAVY}[cell(x, y)]
					if player.form != f and _circle_hits(Rect2(tl + Vector2(8, 8), Vector2(T - 16, T - 16))):
						player.set_form(f)
						Audio.play_sfx(snd.form)
						fx.append({"pos": player.position, "color": Color("#ffe066"), "t": 0.0})
				"K":
					if c != checkpoint_cell and _circle_hits(Rect2(tl, Vector2(T, T))):
						checkpoint_cell = c
						checkpoint = tl + Vector2(T * 0.5, T * 0.5)
						checkpoint_form = player.form
						Audio.play_sfx(snd.check)
				"^":
					if _circle_hits(Rect2(tl + Vector2(5, T * 0.45), Vector2(T - 10, T * 0.55))):
						die()
						return
				"J":
					if player.velocity.y >= -10.0 and _circle_hits(Rect2(tl + Vector2(2, T * 0.6), Vector2(T - 4, T * 0.4))):
						player.bounce(SPRING_V)
						Audio.play_sfx(snd.spring)
				"X":
					if _circle_hits(Rect2(tl + Vector2(8, -T), Vector2(T - 16, 2 * T))):  # 2 csempe magas kapu
						_win()
						return


func _update_enemies(delta: float) -> void:
	for e: Dictionary in enemies:
		if not e.alive:
			continue
		var nx: float = e.pos.x + e.dir * ENEMY_SPEED * delta
		var ahead := floori((nx + e.dir * ENEMY_R) / T)
		var row := floori(e.pos.y / T)
		if solid(ahead, row) or not solid(ahead, row + 1):
			e.dir = -e.dir
		else:
			e.pos.x = nx
		if player.position.distance_to(e.pos) < player.radius() + ENEMY_R - 2.0:
			if player.velocity.y > 50.0 and player.position.y < e.pos.y - 6.0 or player.form == BallPlayer.Form.HEAVY:
				e.alive = false
				fx.append({"pos": e.pos, "color": Color("#8e44ad"), "t": 0.0})
				Audio.play_sfx(snd.stomp)
				if player.form != BallPlayer.Form.HEAVY or player.velocity.y > 50.0:
					player.bounce(STOMP_V)
			else:
				die()
				return


func die() -> void:
	if state != State.PLAY:
		return
	lives -= 1
	state = State.DEAD
	dead_timer = 1.0
	player.visible = false
	fx.append({"pos": player.position, "color": Color("#2fb8a8"), "t": 0.0})
	Audio.play_sfx(snd.die)
	_update_hud()


func _respawn() -> void:
	if lives <= 0:
		state = State.OVER
		panel = GamePanel.make(ui, "Vége a játéknak", "Elfogytak az életek.", [
			["Újra", start_level.bind(level_idx)], ["Pályaválasztó", show_select]])
		return
	player.position = checkpoint
	player.velocity = Vector2.ZERO
	player.set_form(checkpoint_form)
	player.visible = true
	camera.position = checkpoint
	state = State.PLAY


func _win() -> void:
	state = State.WON
	Audio.play_sfx(snd.win)
	var key := "eggs_%d" % level_idx
	if collected.size() > int(Save.get_value("ball", key, 0)):
		Save.set_value("ball", key, collected.size())
	if level_idx + 2 > int(Save.get_value("ball", "unlocked", 1)):
		Save.set_value("ball", "unlocked", mini(level_idx + 2, BallLevels.META.size()))
	var buttons := []
	if level_idx + 1 < BallLevels.META.size():
		buttons.append(["Következő pálya", start_level.bind(level_idx + 1)])
	buttons.append(["Pályaválasztó", show_select])
	panel = GamePanel.make(ui, "Pálya teljesítve!", "Tojás: %d / %d   •   Idő: %d mp" % [collected.size(), eggs_total, int(level_time)], buttons)


func on_back() -> bool:
	return GamePanel.handle_back(ui, state == State.PLAY or state == State.DEAD, show_select)


func show_select() -> void:
	_clear_panel()
	state = State.SELECT
	hud.text = ""
	var unlocked := int(Save.get_value("ball", "unlocked", 1))
	var buttons := []
	for i in BallLevels.META.size():
		var best := int(Save.get_value("ball", "eggs_%d" % i, 0))
		var label := "%d. %s   (tojás: %d/%d)" % [i + 1, BallLevels.META[i].name, best, count_eggs(i)]
		buttons.append([label if i < unlocked else "%d. zárva" % (i + 1), start_level.bind(i), i >= unlocked])
	panel = GamePanel.make(ui, "Labda kaland", "Válassz pályát", buttons)


func _clear_panel() -> void:
	if panel:
		panel.queue_free()
		panel = null


func _update_hud() -> void:
	hud.text = "%s     Tojás: %d/%d     Élet: %d" % [BallLevels.META[level_idx].name, collected.size(), eggs_total, maxi(lives, 0)]


# ---------------------------------------------------------------- rajzolás


func _draw_tiles() -> void:
	var dirt := Color("#7a5532")
	var dirt2 := Color("#6b4a2b")
	var grass := Color("#58b947")
	for y in h:
		for x in w:
			var tl := Vector2(x * T, y * T)
			match rows[y][x]:
				"#":
					tiles.draw_rect(Rect2(tl, Vector2(T, T)), dirt if (x + y) % 2 == 0 else dirt2)
					if not solid(x, y - 1) and cell(x, y - 1) != "W":
						tiles.draw_rect(Rect2(tl, Vector2(T, 10)), grass)
				"/":
					tiles.draw_colored_polygon(PackedVector2Array([tl + Vector2(0, T), tl + Vector2(T, T), tl + Vector2(T, 0)]), dirt)
					tiles.draw_line(tl + Vector2(0, T), tl + Vector2(T, 0), grass, 10.0)
				"\\":
					tiles.draw_colored_polygon(PackedVector2Array([tl, tl + Vector2(0, T), tl + Vector2(T, T)]), dirt)
					tiles.draw_line(tl, tl + Vector2(T, T), grass, 10.0)
				"C":
					tiles.draw_rect(Rect2(tl + Vector2(2, 2), Vector2(T - 4, T - 4)), Color("#b07a40"))
					tiles.draw_rect(Rect2(tl + Vector2(2, 2), Vector2(T - 4, T - 4)), Color("#6e4520"), false, 3.0)
					tiles.draw_line(tl + Vector2(6, 6), tl + Vector2(T - 6, T - 6), Color("#6e4520"), 3.0)
					tiles.draw_line(tl + Vector2(T - 6, 6), tl + Vector2(6, T - 6), Color("#6e4520"), 3.0)
				"^":
					for i in 3:
						var bx := tl.x + 4 + i * 11
						tiles.draw_colored_polygon(PackedVector2Array([Vector2(bx, tl.y + T), Vector2(bx + 11, tl.y + T), Vector2(bx + 5.5, tl.y + T * 0.45)]), Color("#c7cdd6"))
				"J":
					tiles.draw_rect(Rect2(tl + Vector2(4, T - 6), Vector2(T - 8, 6)), Color("#555"))
					tiles.draw_polyline(PackedVector2Array([tl + Vector2(10, T - 6), tl + Vector2(30, T - 11), tl + Vector2(10, T - 16), tl + Vector2(30, T - 21)]), Color("#999"), 3.0)
					tiles.draw_rect(Rect2(tl + Vector2(4, T - 26), Vector2(T - 8, 6)), Color("#e04f3f"))


func _draw_water() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for y in h:
		for x in w:
			if rows[y][x] == "W":
				var tl := Vector2(x * T, y * T)
				water.draw_rect(Rect2(tl, Vector2(T, T)), Color(0.15, 0.45, 0.85, 0.5))
				if cell(x, y - 1) != "W":
					water.draw_line(tl + Vector2(0, 2 + sin(t * 3 + x) * 2), tl + Vector2(T, 2 + sin(t * 3 + x + 1) * 2), Color(1, 1, 1, 0.6), 3.0)


func _draw_entities() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var form_cols := {"N": Color("#2fb8a8"), "L": Color("#f4d35e"), "H": Color("#7d8597")}
	for y in h:
		for x in w:
			var ch := rows[y][x]
			if not "ENLHKX".contains(ch):
				continue
			var c := Vector2(x * T + T * 0.5, y * T + T * 0.5)
			match ch:
				"E":
					if collected.has(Vector2i(x, y)):
						continue
					var p := c + Vector2(0, sin(t * 3.0 + x) * 3.0)
					entities.draw_set_transform(p, 0.0, Vector2(0.8, 1.0))
					entities.draw_circle(Vector2.ZERO, 12.0, Color("#fff7e6"))
					entities.draw_circle(Vector2(-3, -4), 2.5, Color("#e9c46a"))
					entities.draw_circle(Vector2(4, 3), 2.0, Color("#e9c46a"))
					entities.draw_set_transform(Vector2.ZERO)
				"N", "L", "H":
					entities.draw_rect(Rect2(c + Vector2(-18, 12), Vector2(36, 8)), Color("#3d3d4a"))
					entities.draw_arc(c, 15.0 + sin(t * 4.0) * 2.0, 0, TAU, 24, form_cols[ch], 4.0)
					entities.draw_circle(c, 8.0, form_cols[ch])
				"K":
					var on := checkpoint_cell == Vector2i(x, y)
					entities.draw_line(c + Vector2(-8, 20), c + Vector2(-8, -18), Color("#ddd"), 3.0)
					entities.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -18), c + Vector2(14, -11), c + Vector2(-8, -4)]), Color("#4caf50") if on else Color("#9e9e9e"))
				"X":
					for i in 3:
						var a := t * 2.0 + i * TAU / 3.0
						entities.draw_arc(c + Vector2(0, -T * 0.5), 26.0 - i * 6.0, a, a + 2.4, 16, Color("#7b61ff"), 5.0)
	for e: Dictionary in enemies:
		if not e.alive:
			continue
		for i in 6:
			var a := i * TAU / 6.0 + t
			entities.draw_colored_polygon(PackedVector2Array([e.pos + Vector2.from_angle(a - 0.3) * ENEMY_R, e.pos + Vector2.from_angle(a) * (ENEMY_R + 7), e.pos + Vector2.from_angle(a + 0.3) * ENEMY_R]), Color("#5e2b7e"))
		entities.draw_circle(e.pos, ENEMY_R, Color("#8e44ad"))
		entities.draw_circle(e.pos + Vector2(e.dir * 5 - 4, -4), 3.5, Color.WHITE)
		entities.draw_circle(e.pos + Vector2(e.dir * 5 + 4, -4), 3.5, Color.WHITE)
	for f: Dictionary in fx:
		entities.draw_arc(f.pos, 10.0 + f.t * 60.0, 0, TAU, 20, Color(f.color, 1.0 - f.t / 0.6), 4.0)
	if water:
		water.queue_redraw()
