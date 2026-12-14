extends Node2D
## Golyólövő: a ChainModel köré épülő jelenet (rajzolás, lövés, érmék, pontozás, pályaválasztó).
## Saját kinézet: középen forgó torony, a pálya végén örvény.

const BASE := Vector2(1280, 720)
const PALETTE := [Color("#e5483d"), Color("#f0c232"), Color("#3fae55"), Color("#3a8ee8"), Color("#a45ce0"), Color("#eeeeee")]
const R := ChainModel.D * 0.5
const SHOT_SPEED := 1300.0
const SHOOTER_R := 58.0
const COIN_R := 22.0
const LIFE_EVERY := 50000

enum State { SELECT, PLAY, DYING, WON, OVER }

var state := State.SELECT
var levels := ChainLevels.all()
var level_idx := 0
var level: Dictionary
var model: ChainModel
var curve: Curve2D
var path_pts: PackedVector2Array
var controls: TouchControls

var aim := Vector2.UP
var cur_color := 0
var next_color := 0
var shots: Array = []  # {pos, vel, color, gap}
var coins: Array = []  # {pos, life}
var fx: Array = []  # {pos, color, t, text}
var score := 0
var level_score := 0
var lives := 3
var next_life_at := LIFE_EVERY
var chain_count := 0
var aim_left := 0.0
var reload := 0.0
var level_time := 0.0
var coin_timer := 0.0
var power_timer := 0.0
var heart_timer := 0.0
var pressing := false
var press_on_shooter := false
var _shot_exploded := false

var ui := CanvasLayer.new()
var panel: Control
var snd := {}
var bg := ColorRect.new()
const TINTS := [Color("#a88a5c"), Color("#7f9a86"), Color("#9a7a8c"), Color("#7d8fa8"), Color("#a07a5a"), Color("#8c8aa0")]


func _ready() -> void:
	Audio.play_song("chain")
	controls = TouchControls.new()
	controls.dpad = TouchControls.DPad.NONE
	controls.buttons = []
	add_child(controls)
	ui.layer = 5
	add_child(ui)
	var back := CanvasLayer.new()  # kőpadló háttér a játéktér mögött
	back.layer = -1
	add_child(back)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.material = ShaderMaterial.new()
	bg.material.shader = load("res://shaders/stone_floor.gdshader")
	bg.resized.connect(func() -> void: bg.material.set_shader_parameter("size", bg.size))
	back.add_child(bg)
	snd = {
		"shoot": Synth.sfx("square", 520.0, 260.0, 0.07, 0.2), "hit": Synth.sfx("noise", 0.0, 0.0, 0.04, 0.2),
		"pop": Synth.sfx("square", 600.0, 1200.0, 0.12, 0.2), "coin": Synth.jingle(["E6", "B6"], 0.06, "square", 0.18),
		"power": Synth.sfx("tri", 300.0, 1200.0, 0.3), "heart": Synth.sfx("sine", 90.0, 50.0, 0.15, 0.8),
		"full": Synth.jingle(["C5", "E5", "G5", "C6"], 0.08), "die": Synth.sfx("saw", 400.0, 60.0, 0.8, 0.3),
		"swap": Synth.sfx("tri", 700.0, 900.0, 0.04, 0.3),
	}
	get_viewport().size_changed.connect(_layout)
	_layout()
	show_select()


func _layout() -> void:
	var vp := get_viewport_rect().size
	var s := minf(vp.x / BASE.x, vp.y / BASE.y)
	scale = Vector2(s, s)
	position = (vp - BASE * s) * 0.5


# ---------------------------------------------------------------- pályák


func start_level(idx: int, keep_score := false) -> void:
	level_idx = idx
	level = levels[idx]
	bg.material.set_shader_parameter("tint", TINTS[idx % TINTS.size()])
	curve = ChainLevels.curve_for(level.points)
	path_pts = curve.get_baked_points()
	_build_groove()
	model = ChainModel.new()
	model.length = curve.get_baked_length()
	model.colors = level.colors
	model.speed = level.speed
	model.rush_until = model.length * level.rush
	model.exploded.connect(_on_exploded)
	model.power_triggered.connect(_on_power)
	model.reached_end.connect(_on_reached_end)
	if not keep_score:
		score = 0
		lives = 3
		next_life_at = LIFE_EVERY
	level_score = 0
	chain_count = 0
	aim_left = 0.0
	level_time = 0.0
	coin_timer = 12.0
	power_timer = 6.0
	shots.clear()
	coins.clear()
	fx.clear()
	cur_color = model.rng.randi() % level.colors
	next_color = model.rng.randi() % level.colors
	state = State.PLAY
	_clear_panel()


func _process(delta: float) -> void:
	for f in fx:
		f.t += delta
	fx = fx.filter(func(f: Dictionary) -> bool: return f.t < 1.0)
	if state == State.PLAY or state == State.DYING:
		_step(delta)
	queue_redraw()


func _step(delta: float) -> void:
	model.update(delta)
	if state == State.DYING:
		if model.balls.is_empty():
			_after_death()
		return

	level_time += delta
	reload = maxf(0.0, reload - delta)
	aim_left = maxf(0.0, aim_left - delta)
	_fix_shot_colors()
	_update_shots(delta)
	_update_coins(delta)

	power_timer -= delta
	if power_timer <= 0.0:
		power_timer = model.rng.randf_range(7.0, 12.0)
		model.assign_random_power()

	var f := model.front_dist() / model.length
	if f > 0.7:
		heart_timer -= delta
		if heart_timer <= 0.0:
			heart_timer = lerpf(0.9, 0.25, clampf((f - 0.7) / 0.3, 0.0, 1.0))
			Audio.play_sfx(snd.heart)

	if not model.spawning and model.balls.is_empty():
		_win()


func _fix_shot_colors() -> void:
	var cs := model.present_colors()
	if cs.is_empty():
		return
	if not cs.has(cur_color):
		cur_color = model.random_shot_color()
	if not cs.has(next_color):
		next_color = model.random_shot_color()


# ---------------------------------------------------------------- lövés


func fire(target: Vector2) -> void:
	if state != State.PLAY or reload > 0.0:
		return
	var dir: Vector2 = (target - level.shooter).normalized()
	if dir == Vector2.ZERO:
		return
	aim = dir
	var spd := SHOT_SPEED * (1.6 if aim_left > 0.0 else 1.0)
	shots.append({"pos": level.shooter + dir * SHOOTER_R, "vel": dir * spd, "color": cur_color, "gap": false})
	cur_color = next_color
	next_color = model.random_shot_color()
	reload = 0.12 if aim_left > 0.0 else 0.2
	Audio.play_sfx(snd.shoot)


func swap() -> void:
	if state != State.PLAY:
		return
	var t := cur_color
	cur_color = next_color
	next_color = t
	Audio.play_sfx(snd.swap)


func _update_shots(delta: float) -> void:
	const SUB := 4
	for s: Dictionary in shots.duplicate():
		var done := false
		for k in SUB:
			s.pos += s.vel * delta / SUB
			_check_coin_hit(s.pos)
			if not s.gap and _in_gap(s.pos):
				s.gap = true
			var hit := _ball_at(s.pos)
			if hit >= 0:
				_land(s, hit)
				done = true
				break
		if not done and not Rect2(Vector2(-400, -200), BASE + Vector2(800, 400)).has_point(s.pos):
			done = true
			chain_count = 0
		if done:
			shots.erase(s)


func _ball_at(p: Vector2) -> int:
	for i in model.balls.size():
		var b: ChainModel.Ball = model.balls[i]
		if b.dist < 0.0 or b.dist > model.length:
			continue
		if curve.sample_baked(b.dist).distance_to(p) < ChainModel.D * 0.92:
			return i
	return -1


func _land(s: Dictionary, hit: int) -> void:
	var b: ChainModel.Ball = model.balls[hit]
	var bp := curve.sample_baked(b.dist)
	var tangent := (curve.sample_baked(b.dist + 2.0) - curve.sample_baked(b.dist - 2.0)).normalized()
	var in_front: bool = (s.pos - bp).dot(tangent) > 0.0
	_shot_exploded = false
	var nb := model.insert(hit, in_front, s.color)
	nb.from_pos = s.pos
	nb.from_t = 0.0
	if model.last_insert_exploded:
		chain_count += 1
		if chain_count >= 3:
			_add_points(chain_count * 20, s.pos, "Sorozat x%d" % chain_count)
		if s.gap:
			_add_points(200, s.pos + Vector2(0, -30), "Résen át!")
	else:
		chain_count = 0
		Audio.play_sfx(snd.hit)


## Halad-e a lövedék két láncszakasz közötti üres pályarészen át.
func _in_gap(p: Vector2) -> bool:
	var segs := model.segments()
	if segs.size() < 2:
		return false
	for i in range(0, path_pts.size(), 3):
		if path_pts[i].distance_squared_to(p) > R * R:
			continue
		var d := i * curve.bake_interval
		for k in range(1, segs.size()):
			var a: float = model.balls[segs[k][0] - 1].dist
			var b: float = model.balls[segs[k][0]].dist
			if d > a + R and d < b - R:
				return true
	return false


# ---------------------------------------------------------------- érmék, pontok, erősítők


func _update_coins(delta: float) -> void:
	for c in coins:
		c.life -= delta
	coins = coins.filter(func(c: Dictionary) -> bool: return c.life > 0.0)
	coin_timer -= delta
	if coin_timer <= 0.0:
		coin_timer = model.rng.randf_range(14.0, 20.0)
		for attempt in 20:
			var p := Vector2(model.rng.randf_range(120, 1160), model.rng.randf_range(110, 620))
			if p.distance_to(level.shooter) > 160.0:
				coins.append({"pos": p, "life": 10.0})
				break


func _check_coin_hit(p: Vector2) -> void:
	for c: Dictionary in coins.duplicate():
		if c.pos.distance_to(p) < COIN_R + R:
			coins.erase(c)
			Audio.play_sfx(snd.coin)
			_add_points(300, c.pos, "+300")


func _on_exploded(removed: Array, lvl: int) -> void:
	var center := Vector2.ZERO
	for b: ChainModel.Ball in removed:
		var p := curve.sample_baked(clampf(b.dist, 0.0, model.length))
		center += p
		fx.append({"pos": p, "color": PALETTE[b.color], "t": 0.0, "text": ""})
	center /= removed.size()
	var pts := removed.size() * 10 + (lvl - 1) * 100
	_add_points(pts, center, ("Kombó x%d  +%d" % [lvl, pts]) if lvl > 1 else "+%d" % pts)
	var pop: AudioStreamWAV = snd.pop if lvl == 1 else Synth.sfx("square", 600.0 * pow(1.12, lvl - 1), 1200.0 * pow(1.12, lvl - 1), 0.12, 0.2)
	Audio.play_sfx(pop)


func _on_power(kind: int, _b: ChainModel.Ball) -> void:
	if kind == ChainModel.Power.AIM:
		aim_left = 15.0
	Audio.play_sfx(snd.power)


func _add_points(pts: int, at: Vector2, text: String) -> void:
	score += pts
	level_score += pts
	if text != "":
		fx.append({"pos": at, "color": Color.WHITE, "t": 0.0, "text": text})
	if model.spawning and level_score >= level.target:
		model.spawning = false
		Audio.play_sfx(snd.full)
	if score >= next_life_at:
		lives += 1
		next_life_at += LIFE_EVERY


# ---------------------------------------------------------------- állapotok


func _on_reached_end() -> void:
	state = State.DYING
	model.dying = true
	shots.clear()
	Audio.play_sfx(snd.die)


func _after_death() -> void:
	lives -= 1
	if lives <= 0:
		state = State.OVER
		_save_best()
		_show_panel("Vége a játéknak", "Pontszám: %d" % score, [
			["Újra", start_level.bind(level_idx)], ["Pályaválasztó", show_select]])
	else:
		score -= level_score
		start_level(level_idx, true)


func _win() -> void:
	state = State.WON
	var bonus := 0
	if level_time < level.ace:
		bonus = int((level.ace - level_time) * 10.0)
		score += bonus
	_save_best()
	var unlocked := int(Save.get_value("chain", "unlocked", 1))
	if level_idx + 2 > unlocked:
		Save.set_value("chain", "unlocked", mini(level_idx + 2, levels.size()))
	var buttons := []
	if level_idx + 1 < levels.size():
		buttons.append(["Következő pálya", start_level.bind(level_idx + 1, true)])
	buttons.append(["Pályaválasztó", show_select])
	_show_panel("Pálya teljesítve!", "Idő: %d mp%s\nPontszám: %d" % [
		int(level_time), ("  (gyors bónusz +%d)" % bonus) if bonus > 0 else "", score], buttons)


func _save_best() -> void:
	var key := "best_%d" % level_idx
	if score > int(Save.get_value("chain", key, 0)):
		Save.set_value("chain", key, score)


func on_back() -> bool:
	return GamePanel.handle_back(ui, state == State.PLAY or state == State.DYING, show_select)


func show_select() -> void:
	state = State.SELECT
	model = null
	_clear_groove()
	var unlocked := int(Save.get_value("chain", "unlocked", 1))
	var buttons := []
	for i in levels.size():
		var best := int(Save.get_value("chain", "best_%d" % i, 0))
		var label := "%d. %s   (legjobb: %d)" % [i + 1, levels[i].name, best]
		buttons.append([label if i < unlocked else "%d. zárva" % (i + 1), start_level.bind(i), i >= unlocked])
	_show_panel("Golyólánc", "Válassz pályát", buttons)


func _clear_panel() -> void:
	if panel:
		panel.queue_free()
		panel = null


func _show_panel(title: String, text: String, buttons: Array) -> void:
	_clear_panel()
	panel = GamePanel.make(ui, title, text, buttons)


# ---------------------------------------------------------------- bemenet


func _unhandled_input(event: InputEvent) -> void:
	if state != State.PLAY:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var p := to_local(event.position)
		if event.pressed:
			pressing = true
			press_on_shooter = p.distance_to(level.shooter) < SHOOTER_R
			if not press_on_shooter:
				aim = (p - level.shooter).normalized()
		elif pressing:
			pressing = false
			if press_on_shooter and p.distance_to(level.shooter) < SHOOTER_R:
				swap()
			elif not press_on_shooter:
				fire(p)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		swap()
	elif event is InputEventMouseMotion and pressing and not press_on_shooter:
		aim = (to_local(event.position) - level.shooter).normalized()


# ---------------------------------------------------------------- rajzolás


func _draw() -> void:
	if model == null:
		return
	_draw_path()
	var t := Time.get_ticks_msec() / 1000.0
	for c: Dictionary in coins:
		if c.life < 3.0 and int(c.life * 6) % 2 == 1:
			continue
		Gfx.draw_glow(self, c.pos, COIN_R * 2.2, Color(1, 0.85, 0.3, 0.5))
		draw_set_transform(c.pos, 0, Vector2(maxf(0.15, absf(cos(t * 3.0))), 1.0))  # forgó érme
		Gfx.draw_sphere(self, Vector2.ZERO, COIN_R, Color("#f2b632"))
		draw_set_transform(Vector2.ZERO)
	for b: ChainModel.Ball in model.balls:
		if b.shown_dist < 0.0:
			continue
		var p := curve.sample_baked(minf(b.shown_dist, model.length))
		if b.from_t < 1.0:
			p = b.from_pos.lerp(p, ease(b.from_t, 0.5))
		_draw_ball(p, b.color, R)
		if b.power != ChainModel.Power.NONE and (b.power_left > 4.0 or int(b.power_left * 5) % 2 == 0):
			_draw_power_icon(p, b.power)
	for s: Dictionary in shots:
		_draw_ball(s.pos, s.color, R)
	_draw_shooter()
	for f: Dictionary in fx:
		var a: float = 1.0 - f.t
		if f.text == "":
			Gfx.draw_glow(self, f.pos, R * (1.5 + f.t * 2.0), Color(f.color, a * 0.8))
			for k in 6:  # szétrepülő szilánkok
				var d: Vector2 = Vector2.from_angle(k * TAU / 6.0 + f.pos.x) * (10.0 + f.t * 70.0)
				draw_circle(f.pos + d, 5.0 * a, Color(f.color.lightened(0.3), a))
		else:
			Gfx.text(self, f.pos + Vector2(-200, -f.t * 60.0), f.text, 34, Color(Style.ACCENT, a), HORIZONTAL_ALIGNMENT_CENTER, 400)
	_draw_hud()


## A vájat Line2D-kből (kerek illesztés) egy CanvasGroup-ban: a csoport egyben áttetsző,
## így az egymást fedő szakaszok nem sötétednek be. A golyók alá rajzolódik.
func _clear_groove() -> void:
	for n in get_children():
		if n is CanvasGroup:
			n.queue_free()


func _build_groove() -> void:
	_clear_groove()
	var g := CanvasGroup.new()
	g.show_behind_parent = true
	g.self_modulate = Color(1, 1, 1, 0.6)
	add_child(g)
	for spec: Array in [[Color(0, 0, 0), 12.0, 3.0], [Color(0.24, 0.16, 0.1), 6.0, 0.0], [Color(0.08, 0.05, 0.03), -8.0, 0.0]]:
		var l := Line2D.new()
		l.points = path_pts
		l.position = Vector2(0, spec[2])
		l.width = ChainModel.D + spec[1]
		l.default_color = spec[0]
		l.joint_mode = Line2D.LINE_JOINT_ROUND
		l.begin_cap_mode = Line2D.LINE_CAP_ROUND
		l.end_cap_mode = Line2D.LINE_CAP_ROUND
		l.antialiased = true
		g.add_child(l)


func _draw_path() -> void:
	var start := curve.sample_baked(0.0)
	draw_circle(start, R + 10.0, Color(0.05, 0.03, 0.02, 0.9))
	var end := path_pts[-1]
	var danger := clampf((model.front_dist() / model.length - 0.6) / 0.4, 0.0, 1.0)
	var t := Time.get_ticks_msec() / 1000.0
	var hot := Color(0.95, 0.75, 0.25).lerp(Color(1, 0.2, 0.15), danger)
	Gfx.draw_glow(self, end, R * 3.0 + danger * 20.0 * (1.0 + sin(t * 8.0)), Color(hot, 0.55 + danger * 0.3))
	draw_circle(end, R + 14.0, Color(0.04, 0.02, 0.02))
	draw_arc(end, R + 14.0, 0, TAU, 32, hot, 4.0, true)
	for i in 3:
		var a := t * 3.0 + i * TAU / 3.0
		draw_arc(end, R + 6.0 - i * 6.0, a, a + 2.2, 12, Color(hot, 0.9), 3.0, true)


func _draw_ball(p: Vector2, color_idx: int, r: float) -> void:
	draw_circle(p + Vector2(2, 4), r, Color(0, 0, 0, 0.3))
	Gfx.draw_sphere(self, p, r, PALETTE[color_idx])


func _draw_power_icon(p: Vector2, kind: int) -> void:
	var w := Color(1, 1, 1, 0.95)
	draw_circle(p, 12.0, Color(0, 0, 0, 0.35))
	match kind:
		ChainModel.Power.REVERSE:
			draw_arc(p, 8.0, 0.3, PI + 0.3, 10, w, 3.0)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-13, 0), p + Vector2(-3, 0), p + Vector2(-8, 7)]), w)
		ChainModel.Power.SLOW:
			draw_rect(Rect2(p + Vector2(-7, -8), Vector2(5, 16)), w)
			draw_rect(Rect2(p + Vector2(2, -8), Vector2(5, 16)), w)
		ChainModel.Power.AIM:
			draw_arc(p, 9.0, 0, TAU, 16, w, 2.5)
			draw_line(p + Vector2(-13, 0), p + Vector2(13, 0), w, 2.0)
			draw_line(p + Vector2(0, -13), p + Vector2(0, 13), w, 2.0)
		ChainModel.Power.BOMB:
			draw_circle(p, 9.0, Color(0.1, 0.1, 0.1, 0.95))
			draw_line(p + Vector2(5, -6), p + Vector2(10, -12), Color(1, 0.6, 0.1), 3.0)


func _draw_shooter() -> void:
	var c: Vector2 = level.shooter
	if aim_left > 0.0 and state == State.PLAY:
		var p := c + aim * SHOOTER_R
		for i in 120:
			p += aim * 10.0
			if _ball_at(p) >= 0 or not Rect2(Vector2.ZERO, BASE).has_point(p):
				break
			if i % 2 == 0:
				draw_circle(p, 3.0, Color(PALETTE[cur_color], 0.85))
	var t := Time.get_ticks_msec() / 1000.0
	draw_circle(c + Vector2(4, 8), SHOOTER_R + 6.0, Color(0, 0, 0, 0.35))
	Gfx.draw_sphere(self, c, SHOOTER_R + 4.0, Color("#3a7d6a"), 0.5)
	for i in 8:  # forgó rúnapontok
		var a := t * 0.6 + i * TAU / 8.0
		draw_circle(c + Vector2.from_angle(a) * (SHOOTER_R - 8.0), 4.0, Color(Style.ACCENT, 0.8))
	var side := aim.orthogonal() * 22.0
	var tip := c + aim * (SHOOTER_R + 18.0)
	draw_colored_polygon(PackedVector2Array([c + side, tip + side * 0.75, tip - side * 0.75, c - side]), Color("#1f4a3e"))
	draw_colored_polygon(PackedVector2Array([c + side * 0.4, tip + side * 0.4, tip + side * 0.75, c + side]), Color("#2e6a59"))
	Gfx.draw_glow(self, c + aim * (SHOOTER_R - 4.0), R * 2.2, Color(PALETTE[cur_color], 0.5))
	_draw_ball(c + aim * (SHOOTER_R - 4.0), cur_color, R)
	Gfx.draw_sphere(self, c - aim * 24.0, 12.0, PALETTE[next_color])


func _draw_hud() -> void:
	var bar_bg := Style.box(Color(Style.CARD, 0.85), 22, 4)
	draw_style_box(bar_bg, Rect2(88, 10, 1180, 56))
	Gfx.text(self, Vector2(110, 49), level.name, 30, Style.ACCENT, HORIZONTAL_ALIGNMENT_LEFT)
	Gfx.text(self, Vector2(300, 49), "%d" % score, 30, Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	for i in mini(lives, 8):
		Gfx.draw_sphere(self, Vector2(1240 - i * 30, 37), 11.0, PALETTE[3])
	var bar := Rect2(480, 28, 380, 18)
	var fill := clampf(float(level_score) / level.target, 0.0, 1.0)
	var track := StyleBoxFlat.new()
	track.set_corner_radius_all(9)
	track.bg_color = Color(0, 0, 0, 0.4)
	draw_style_box(track, bar)
	if fill > 0.02:
		var full := track.duplicate()
		full.bg_color = Color("#4fd16a") if model.spawning else Color("#ffcf3f")
		draw_style_box(full, Rect2(bar.position, Vector2(maxf(18.0, bar.size.x * fill), bar.size.y)))
	var tags: PackedStringArray = []
	if model.reverse_left > 0.0:
		tags.append("Visszafelé")
	if model.slow_left > 0.0:
		tags.append("Lassítás")
	if aim_left > 0.0:
		tags.append("Célzás")
	if not tags.is_empty():
		Gfx.text(self, Vector2(100, 100), "  ".join(tags), 24, Color("#9fe3ff"), HORIZONTAL_ALIGNMENT_LEFT)
