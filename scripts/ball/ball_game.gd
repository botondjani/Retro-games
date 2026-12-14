extends Node2D
## Labdás platformer: a pályát szöveges rácsból építi fel (BallLevels), a labdát a BallPlayer mozgatja.

const T := BallLevels.TILE
const SOLID := "#/\\C"
const SPRING_V := 1050.0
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
var parts := Particles.new()
var decor: Array = []  # {pos, kind, seed} – fű, virág, kő, bokor a felszínen
var springs := {}  # Vector2i -> idő az utolsó rugózás óta (összenyomódás animációhoz)
var flag_t := 9.0  # az ellenőrzőpont zászlajának felhúzása
var was_water := false
var look_x := 0.0
var cam_y := 0.0  # a kamera függőleges célja: ugráskor nem mozdul, csak ha a labda kilép egy sávból
var bubble_t := 0.0

var ui := CanvasLayer.new()
var hud := Label.new()
var panel: Control
var snd := {}
var sky := Backdrop.new(preload("res://shaders/sky.gdshader"), 0.5, false)  # mozgó ég fél felbontásban


func _ready() -> void:
	Audio.play_song("ball")
	var back := CanvasLayer.new()
	back.layer = -1
	back.add_child(sky)
	add_child(back)
	controls = TouchControls.new()
	controls.dpad = TouchControls.DPad.HORIZONTAL
	controls.buttons = ["action_a"]
	add_child(controls)
	ui.layer = 5
	add_child(ui)
	hud.position = Vector2(90, 12)
	Style.hud_label(hud)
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
	parts.list.clear()
	springs.clear()
	flag_t = 9.0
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
	player.landed.connect(_on_landed)
	world.add_child(player)
	_build_decor()
	water = Node2D.new()
	water.draw.connect(_draw_water)
	world.add_child(water)
	camera = Camera2D.new()
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(w * T)
	camera.limit_bottom = int(h * T)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	camera.zoom = Vector2(1.2, 1.2)
	world.add_child(camera)
	look_x = 0.0
	cam_y = start.y
	camera.position = start
	camera.make_current()
	camera.reset_smoothing()
	player.reset_physics_interpolation()
	camera.reset_physics_interpolation()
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
	parts.update(delta)
	flag_t += delta
	for c in springs:
		springs[c] += delta
	for e: Dictionary in enemies:
		if not e.alive and e.get("squish", 0.0) > 0.0:
			e.squish -= delta
			if e.squish <= 0.0:
				parts.burst(e.pos, 10, Color("#9b4fd0"), 260.0, 0.5, 7.0, 900.0, Particles.Kind.CHIP)
	if player and player.in_water and state == State.PLAY:
		bubble_t -= delta
		if bubble_t <= 0.0:
			bubble_t = 0.25
			parts.burst(player.position + Vector2(randf_range(-8, 8), -player.radius()), 1, Color(1, 1, 1, 0.7), 40.0, 1.0, 4.0, -260.0, Particles.Kind.DOT, -PI * 0.5, 0.5)
	if entities:
		entities.queue_redraw()
	if camera:
		sky.mat.set_shader_parameter("cam", camera.get_screen_center_position())


func step(delta: float, dir: float, jump: bool) -> void:
	level_time += delta
	var c := cell_of(player.position)
	player.in_water = cell(c.x, c.y) == "W"
	player.at_surface = player.in_water and cell(c.x, c.y - 1) != "W"
	var was_floor := player.is_on_floor()
	player.step(delta, dir, jump)
	if jump and was_floor and not player.is_on_floor():
		Audio.play_sfx(snd.jump)
		parts.burst(player.position + Vector2(0, player.radius()), 5, Color(1, 1, 1, 0.7), 90.0, 0.35, 5.0, 0.0, Particles.Kind.DOT, PI * 0.5, PI)
	if player.in_water != was_water:
		was_water = player.in_water
		if absf(player.velocity.y) > 80.0:  # csobbanás
			var sp := Vector2(player.position.x, floorf(player.position.y / T + (0.5 if player.in_water else 0.0)) * T)
			parts.burst(sp, 12, Color(0.75, 0.9, 1.0, 0.9), 380.0, 0.6, 5.0, 1300.0, Particles.Kind.DOT, -PI * 0.5, 1.4)
			parts.ring(sp, Color(1, 1, 1, 0.6), 40.0, 0.4)
	for i in player.get_slide_collision_count():
		var body := player.get_slide_collision(i).get_collider() as Node
		if body and body.has_meta("cell") and player.form == BallPlayer.Form.HEAVY:
			_break_crate(body)
	_check_cells()
	if state == State.PLAY:
		_update_enemies(delta)
	if state == State.PLAY and player.position.y > h * T + 100.0:
		die()
	# kamera: előrenéz a haladás irányába, hogy több látsszon abból, ami jön
	look_x = move_toward(look_x, clampf(player.velocity.x * 0.35, -110.0, 110.0), 260.0 * delta)
	# függőlegesen csak földön (vagy vízben) igazodik; ugrás közben áll, amíg a labda egy sávon belül marad
	if player.is_on_floor() or player.in_water:
		cam_y = player.position.y
	else:
		cam_y = clampf(cam_y, player.position.y - 70.0, player.position.y + 150.0)
	camera.position = Vector2(player.position.x + look_x, cam_y - 20.0)
	_update_hud()


func _break_crate(body: Node) -> void:
	var c: Vector2i = body.get_meta("cell")
	if not crates.has(c):
		return
	crates.erase(c)
	body.get_parent().remove_child(body)  # azonnal tűnjön el az ütközők közül
	body.queue_free()
	_set_cell(c, ".")
	var mid := Vector2(c) * T + Vector2(T, T) * 0.5
	parts.burst(mid, 12, Color("#b9803f"), 420.0, 0.8, 11.0, 1400.0, Particles.Kind.CHIP, -PI * 0.5, PI * 1.2)
	parts.burst(mid, 6, Color(0.85, 0.75, 0.6, 0.6), 120.0, 0.6, 12.0)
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
						var ep := tl + Vector2(T, T) * 0.5
						parts.burst(ep, 8, Color("#fff3a0"), 260.0, 0.5, 5.0, 0.0, Particles.Kind.SPARK)
						parts.text(ep + Vector2(0, -10), "+1", Style.ACCENT, 28.0)
				"N", "L", "H":
					var f: BallPlayer.Form = {"N": BallPlayer.Form.NORMAL, "L": BallPlayer.Form.LIGHT, "H": BallPlayer.Form.HEAVY}[cell(x, y)]
					if player.form != f and _circle_hits(Rect2(tl + Vector2(8, 8), Vector2(T - 16, T - 16))):
						player.set_form(f)
						Audio.play_sfx(snd.form)
						parts.ring(player.position, Color("#ffe066"), 70.0, 0.45)
						parts.burst(player.position, 12, Color("#fff6b0"), 300.0, 0.6, 6.0, 0.0, Particles.Kind.SPARK)
				"K":
					if c != checkpoint_cell and _circle_hits(Rect2(tl, Vector2(T, T))):
						checkpoint_cell = c
						checkpoint = tl + Vector2(T * 0.5, T * 0.5)
						checkpoint_form = player.form
						Audio.play_sfx(snd.check)
						flag_t = 0.0
						parts.burst(tl + Vector2(T * 0.5, 4), 10, Color("#7dff9a"), 220.0, 0.6, 5.0, 300.0, Particles.Kind.SPARK)
				"^":
					if _circle_hits(Rect2(tl + Vector2(5, T * 0.45), Vector2(T - 10, T * 0.55))):
						die()
						return
				"J":
					if player.velocity.y >= -10.0 and _circle_hits(Rect2(tl + Vector2(2, T * 0.6), Vector2(T - 4, T * 0.4))):
						player.bounce(SPRING_V)
						Audio.play_sfx(snd.spring)
						springs[c] = 0.0
				"X":
					if _circle_hits(Rect2(tl + Vector2(8, -T), Vector2(T - 16, 2 * T))):  # 2 csempe magas kapu
						_win()
						return


func _update_enemies(delta: float) -> void:
	for e: Dictionary in enemies:
		if not e.alive:
			continue
		e["prev"] = e.pos  # rajzoláskor a két fizikai lépés között simítunk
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
				e["squish"] = 0.45  # rajz: kilapul, majd szétpukkan
				parts.ring(e.pos, Color(1, 1, 1, 0.8), 45.0, 0.3)
				parts.burst(e.pos, 8, Color("#ffd23f"), 250.0, 0.5, 5.0, 0.0, Particles.Kind.SPARK)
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
	var pc: Color = {BallPlayer.Form.NORMAL: Color("#e8352c"), BallPlayer.Form.LIGHT: Color("#f4d35e"), BallPlayer.Form.HEAVY: Color("#7d8597")}[player.form]
	parts.burst(player.position, 16, pc, 480.0, 0.9, 9.0, 1300.0, Particles.Kind.CHIP)
	parts.ring(player.position, Color(1, 1, 1, 0.8), 80.0, 0.4)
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
	look_x = 0.0
	cam_y = checkpoint.y
	player.reset_physics_interpolation()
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


## Rövid állapotleírás az összeomlás-naplóhoz (Router).
func diag() -> String:
	if player == null or state == State.SELECT:
		return "pályaválasztó"
	return "%d. pálya · x=%d y=%d · forma %d · állapot %d · részecske %d" % [level_idx + 1, int(player.position.x / T), int(player.position.y / T), player.form, state, parts.list.size()]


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


func _on_landed(speed: float) -> void:
	var foot := player.position + Vector2(0, player.radius() - 2.0)
	var n := clampi(int(speed / 150.0), 2, 8)
	parts.burst(foot, n, Color(0.95, 0.9, 0.8, 0.75), 60.0 + speed * 0.08, 0.45, 6.0, -30.0, Particles.Kind.DOT, -PI * 0.5, PI * 1.1)


## Felszíni díszek: csak üres, sima talajcsempék tetejére, cellánként determinisztikusan.
func _build_decor() -> void:
	decor.clear()
	for y in range(1, h):
		for x in w:
			if rows[y][x] != "#" or rows[y - 1][x] != ".":
				continue
			var hs := (x * 73856093 ^ y * 19349663) & 0xffff
			var roll := hs % 100
			var kind := ""
			if roll < 34:
				kind = "tuft"
			elif roll < 48:
				kind = "flower"
			elif roll < 55:
				kind = "rock"
			elif roll < 61:
				kind = "bush"
			elif roll < 64:
				kind = "shroom"
			if kind != "":
				decor.append({"pos": Vector2(x * T + 6 + (hs >> 7) % 28, y * T), "kind": kind, "seed": hs})


func _update_hud() -> void:
	hud.text = "%s     Tojás: %d/%d     Élet: %d" % [BallLevels.META[level_idx].name, collected.size(), eggs_total, maxi(lives, 0)]


# ---------------------------------------------------------------- rajzolás


func _draw_tiles() -> void:
	var dirt := Gfx.tile(Color("#7a5232"), int(T), 0.22, 11, 0.0, 0.09)
	var stone := Gfx.tile(Color("#8a8f99"), int(T), 0.25, 5, 0.1, 0.12)
	var wood := Gfx.tile(Color("#b9803f"), int(T), 0.15, 3, 0.25, 0.05)
	var grass := Color("#5fc84a")
	var grass_hi := Color("#9be86a")
	var deep := Color(0, 0, 0, 0.22)
	for y in h:
		for x in w:
			var tl := Vector2(x * T, y * T)
			var top_open := not solid(x, y - 1) and cell(x, y - 1) != "W"
			match rows[y][x]:
				"#":
					# a felszín közeli rész föld, a mélyebb rétegek kő
					var depth := 0
					while depth < 3 and solid(x, y - depth - 1):
						depth += 1
					tiles.draw_texture_rect(dirt if depth < 2 else stone, Rect2(tl, Vector2(T, T)), false)
					if not solid(x - 1, y):
						tiles.draw_rect(Rect2(tl, Vector2(5, T)), deep)
					if not solid(x + 1, y):
						tiles.draw_rect(Rect2(tl + Vector2(T - 5, 0), Vector2(5, T)), deep)
					if top_open:
						tiles.draw_rect(Rect2(tl + Vector2(0, 10), Vector2(T, 6)), Color(0, 0, 0, 0.18))
						tiles.draw_rect(Rect2(tl + Vector2(0, -2), Vector2(T, 13)), grass)
						for k in 4:  # fűcsomók a perem alatt
							tiles.draw_circle(tl + Vector2(5 + k * 10, 11), 5.0, grass)
						tiles.draw_rect(Rect2(tl + Vector2(0, -2), Vector2(T, 4)), grass_hi)
				"/", "\\":
					var up := rows[y][x] == "/"
					var poly := PackedVector2Array([tl + Vector2(0, T), tl + Vector2(T, T), tl + Vector2(T, 0)] if up else [tl, tl + Vector2(0, T), tl + Vector2(T, T)])
					var uvs := PackedVector2Array()
					for p in poly:
						uvs.append((p - tl) / T)
					tiles.draw_colored_polygon(poly, Color.WHITE, uvs, dirt)
					var a := tl + (Vector2(0, T) if up else Vector2.ZERO)
					var b := tl + (Vector2(T, 0) if up else Vector2(T, T))
					tiles.draw_line(a + Vector2(0, 4), b + Vector2(0, 4), grass, 12.0, true)
					tiles.draw_line(a, b, grass_hi, 4.0, true)
				"C":
					tiles.draw_texture_rect(wood, Rect2(tl + Vector2(1, 1), Vector2(T - 2, T - 2)), false)
					var dark := Color("#5a3516")
					tiles.draw_rect(Rect2(tl + Vector2(1, 1), Vector2(T - 2, T - 2)), dark, false, 3.0)
					tiles.draw_line(tl + Vector2(6, 6), tl + Vector2(T - 6, T - 6), dark, 4.0, true)
					tiles.draw_line(tl + Vector2(T - 6, 6), tl + Vector2(6, T - 6), dark, 4.0, true)
					for c in [Vector2(5, 5), Vector2(T - 5, 5), Vector2(5, T - 5), Vector2(T - 5, T - 5)]:
						tiles.draw_circle(tl + c, 2.0, Color("#e0c08a"))
				"^":
					for i in 3:
						var bx := tl.x + 3 + i * 11.5
						var base_y := tl.y + T
						var tip := Vector2(bx + 5.75, tl.y + T * 0.4)
						tiles.draw_colored_polygon(PackedVector2Array([Vector2(bx, base_y), tip, Vector2(bx + 5.75, base_y)]), Color("#e9eef5"))
						tiles.draw_colored_polygon(PackedVector2Array([Vector2(bx + 5.75, base_y), tip, Vector2(bx + 11.5, base_y)]), Color("#8d96a6"))


func _draw_water() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for y in h:
		for x in w:
			if rows[y][x] != "W":
				continue
			var tl := Vector2(x * T, y * T)
			if cell(x, y - 1) == "W":
				water.draw_rect(Rect2(tl, Vector2(T, T)), Color(0.12, 0.42, 0.8, 0.55))
				continue
			# felszín: hullámzó felső él, világos csík
			var pts := PackedVector2Array()
			var crest := PackedVector2Array()
			for k in 5:
				var px := tl.x + k * T / 4.0
				var py := tl.y + 4.0 + sin(t * 3.0 + px * 0.08) * 3.0
				crest.append(Vector2(px, py))
			pts.append_array(crest)
			pts.append(tl + Vector2(T, T))
			pts.append(tl + Vector2(0, T))
			water.draw_colored_polygon(pts, Color(0.2, 0.55, 0.92, 0.5))
			water.draw_polyline(crest, Color(1, 1, 1, 0.75), 3.0, true)


func _draw_entities() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# csak a látható sáv (+ ráhagyás) díszeit és tárgyait rajzoljuk
	var view := get_viewport_rect().size / camera.zoom
	var cx := camera.get_screen_center_position().x
	var x0 := maxi(0, int((cx - view.x * 0.5) / T) - 2)
	var x1 := mini(w, int((cx + view.x * 0.5) / T) + 3)
	for d: Dictionary in decor:
		if d.pos.x >= x0 * T and d.pos.x < x1 * T:
			_draw_decor(d, t)
	var form_cols := {"N": Color("#e8352c"), "L": Color("#f4d35e"), "H": Color("#7d8597")}
	for y in h:
		for x in range(x0, x1):
			var ch := rows[y][x]
			if not "ENLHKXJ".contains(ch):
				continue
			var c := Vector2(x * T + T * 0.5, y * T + T * 0.5)
			match ch:
				"E":
					if collected.has(Vector2i(x, y)):
						continue
					var p := c + Vector2(0, sin(t * 3.0 + x) * 3.0)
					Gfx.draw_glow(entities, p, 24.0 + sin(t * 4.0 + x) * 3.0, Color(1, 0.95, 0.6, 0.5))
					entities.draw_set_transform(p, sin(t * 2.0 + x * 1.3) * 0.18, Vector2(0.8, 1.0))
					Gfx.draw_sphere(entities, Vector2.ZERO, 13.0, Color("#fff3da"), 0.8)
					entities.draw_circle(Vector2(-4, -3), 2.5, Color("#e9b44c"))
					entities.draw_circle(Vector2(4, 4), 2.0, Color("#e9b44c"))
					entities.draw_circle(Vector2(3, -7), 1.6, Color("#e9b44c"))
					entities.draw_set_transform(Vector2.ZERO)
					var sp := 0.5 + 0.5 * sin(t * 3.0 + x * 2.0)
					Gfx.draw_sparkle(entities, p + Vector2(8, -10), 3.0 * sp * sp)
				"N", "L", "H":
					var col: Color = form_cols[ch]
					entities.draw_style_box(Style.box(Color("#4a4f5e"), 6, 4), Rect2(c + Vector2(-20, 10), Vector2(40, 12)))
					var bob := sin(t * 4.0) * 3.0
					var oc := c + Vector2(0, -6 + bob)
					Gfx.draw_glow(entities, oc, 34.0, Color(col, 0.7))
					for i in 3:  # körülötte keringő fénypontok
						var a := t * 2.5 + i * TAU / 3.0
						entities.draw_circle(oc + Vector2(cos(a) * 20.0, sin(a) * 7.0), 2.5, Color(col.lightened(0.5), 0.9))
					Gfx.draw_sphere(entities, oc, 11.0, col)
				"K":
					var on := checkpoint_cell == Vector2i(x, y)
					var flag := Color("#3ddc6b") if on else Color("#b8bcc6")
					var lift := 1.0 if not on else ease(clampf(flag_t / 0.5, 0.0, 1.0), 0.4)
					var top := c + Vector2(-9, 20 - 40.0 * (lift if on else 1.0))
					entities.draw_line(c + Vector2(-9, 20), c + Vector2(-9, -22), Color("#eceff4"), 4.0)
					Gfx.draw_sphere(entities, c + Vector2(-9, -23), 4.0, Style.ACCENT)
					var fpts := PackedVector2Array()
					for k in 6:  # lobogó zászló
						fpts.append(top + Vector2(2 + k * 5, 2 + sin(t * 6.0 - k * 0.8) * 2.0 * k / 5.0))
					for k in range(5, -1, -1):
						fpts.append(top + Vector2(2 + k * 5, 16 + sin(t * 6.0 - k * 0.8) * 2.0 * k / 5.0))
					entities.draw_colored_polygon(fpts, flag)
				"X":
					var pc := c + Vector2(0, -T * 0.5)
					Gfx.draw_glow(entities, pc, 64.0 + sin(t * 3.0) * 6.0, Color(0.55, 0.4, 1.0, 0.7))
					entities.draw_circle(pc, 25.0, Color("#2a1660"))
					for i in 3:
						var a := t * 2.0 + i * TAU / 3.0
						entities.draw_arc(pc, 26.0 - i * 6.0, a, a + 2.4, 16, Color("#a98bff").lightened(i * 0.15), 5.0, true)
					for k in 10:  # befelé örvénylő szikrák
						var ph := fmod(t * 0.8 + k * 0.1, 1.0)
						var a := k * 2.4 + ph * 5.0
						entities.draw_circle(pc + Vector2.from_angle(a) * (44.0 * (1.0 - ph)), 2.5 * (1.0 - ph) + 0.5, Color(0.85, 0.8, 1.0, ph))
				"J":
					var tl := Vector2(x * T, y * T)
					var since: float = springs.get(Vector2i(x, y), 9.0)
					var comp := exp(-since * 6.0) * sin(since * 30.0) * 8.0  # rugózó összenyomódás
					var top_y := tl.y + T - 30.0 + comp
					entities.draw_style_box(Style.box(Color("#3d4250"), 3, 2), Rect2(tl + Vector2(4, T - 7), Vector2(T - 8, 7)))
					var coil := PackedVector2Array()
					for k in 5:
						coil.append(Vector2(tl.x + (10.0 if k % 2 == 0 else 30.0), lerpf(tl.y + T - 7, top_y + 9, k / 4.0)))
					entities.draw_polyline(coil, Color("#c9ced8"), 4.0, true)
					entities.draw_style_box(Style.box(Color("#ff5a4f"), 4, 3), Rect2(Vector2(tl.x + 3, top_y), Vector2(T - 6, 9)))
	for e: Dictionary in enemies:
		var sq: float = e.get("squish", 0.0)
		if not e.alive and sq <= 0.0:
			continue
		if not e.alive:  # kilapult, földön
			entities.draw_set_transform(e.pos + Vector2(0, ENEMY_R * 0.6), 0.0, Vector2(1.4, 0.35))
			Gfx.draw_sphere(entities, Vector2.ZERO, ENEMY_R, Color("#9b4fd0"))
			entities.draw_line(Vector2(-8, -4), Vector2(-2, 2), Color.BLACK, 3.0)
			entities.draw_line(Vector2(-8, 2), Vector2(-2, -4), Color.BLACK, 3.0)
			entities.draw_line(Vector2(2, -4), Vector2(8, 2), Color.BLACK, 3.0)
			entities.draw_line(Vector2(2, 2), Vector2(8, -4), Color.BLACK, 3.0)
			entities.draw_set_transform(Vector2.ZERO)
			continue
		var ipos: Vector2 = e.get("prev", e.pos).lerp(e.pos, Engine.get_physics_interpolation_fraction())
		var ep: Vector2 = ipos + Vector2(0, -absf(sin(t * 9.0 + e.pos.x * 0.05)) * 3.0)  # kis ugrálás járás közben
		var spin: float = e.pos.x / ENEMY_R  # gurul: a tüskék forognak
		for i in 8:
			var a := i * TAU / 8.0 + spin
			entities.draw_colored_polygon(PackedVector2Array([ep + Vector2.from_angle(a - 0.28) * ENEMY_R, ep + Vector2.from_angle(a) * (ENEMY_R + 8), ep + Vector2.from_angle(a + 0.28) * ENEMY_R]), Color("#4a1f66"))
		Gfx.draw_sphere(entities, ep, ENEMY_R, Color("#9b4fd0"))
		var blink := fmod(t + e.pos.y * 0.37, 3.3) < 0.12
		for side in [-1.0, 1.0]:
			var eye: Vector2 = ep + Vector2(e.dir * 5 + side * 4.5, -3)
			if blink:
				entities.draw_line(eye + Vector2(-3.5, 0), eye + Vector2(3.5, 0), Color("#1a0a24"), 2.0)
			else:
				entities.draw_circle(eye, 4.0, Color.WHITE)
				entities.draw_circle(eye + Vector2(e.dir * 1.5, 0.5), 2.0, Color("#1a0a24"))
			# mérges szemöldök
			entities.draw_line(eye + Vector2(-4, -6 - side * e.dir * 1.5), eye + Vector2(4, -6 + side * e.dir * 1.5), Color("#2a0f3a"), 2.5)
	parts.draw(entities)
	if water:
		water.queue_redraw()


func _draw_decor(d: Dictionary, t: float) -> void:
	var p: Vector2 = d.pos
	var sd: int = d.seed
	var sway := sin(t * 2.0 + p.x * 0.05) * 3.0
	match d.kind:
		"tuft":
			for k in 4:
				var bx := p.x - 6 + k * 4
				var hgt := 9.0 + (sd >> k) % 6
				entities.draw_colored_polygon(PackedVector2Array([Vector2(bx - 2, p.y + 2), Vector2(bx + sway * hgt / 12.0 + (k - 1.5) * 2.0, p.y - hgt), Vector2(bx + 2, p.y + 2)]), Color("#4fb83a").lightened(k * 0.06))
		"flower":
			var top := p + Vector2(sway, -16)
			entities.draw_line(p + Vector2(0, 2), top, Color("#3f9c32"), 2.0)
			var pc: Color = [Color("#ff6fa5"), Color("#ffd23f"), Color("#ffffff"), Color("#7fb2ff")][sd % 4]
			for k in 5:
				entities.draw_circle(top + Vector2.from_angle(k * TAU / 5.0 + t * 0.3) * 4.0, 3.2, pc)
			entities.draw_circle(top, 2.5, Color("#ffb020"))
		"rock":
			entities.draw_set_transform(p + Vector2(0, -3), 0.0, Vector2(1.3, 0.8))
			Gfx.draw_sphere(entities, Vector2.ZERO, 7.0, Color("#9aa0aa"), 0.4)
			entities.draw_set_transform(Vector2.ZERO)
		"bush":
			for k in 3:
				Gfx.draw_sphere(entities, p + Vector2(-9 + k * 9, -8 - (4.0 if k == 1 else 0.0)), 9.0, Color("#3fa83a"), 0.3)
			entities.draw_circle(p + Vector2(-3, -12), 2.0, Color("#ff4d5e"))
			entities.draw_circle(p + Vector2(6, -9), 2.0, Color("#ff4d5e"))
		"shroom":
			entities.draw_rect(Rect2(p + Vector2(-2, -9), Vector2(4, 10)), Color("#f2e6cf"))
			entities.draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -8), p + Vector2(0, -16), p + Vector2(8, -8)]), Color("#e8352c"))
			entities.draw_circle(p + Vector2(-2, -11), 1.5, Color.WHITE)
			entities.draw_circle(p + Vector2(3, -10), 1.2, Color.WHITE)
