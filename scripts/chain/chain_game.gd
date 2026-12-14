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
var panel: VBoxContainer
var snd := {}
var font := ThemeDB.fallback_font


func _ready() -> void:
	controls = TouchControls.new()
	controls.dpad = TouchControls.DPad.NONE
	controls.buttons = []
	add_child(controls)
	ui.layer = 5
	add_child(ui)
	snd = {
		"shoot": Audio.tone(320.0, 0.05), "hit": Audio.tone(200.0, 0.04),
		"pop": Audio.tone(660.0, 0.12), "coin": Audio.tone(1320.0, 0.1),
		"power": Audio.tone(990.0, 0.2), "heart": Audio.tone(70.0, 0.15, 0.9),
		"full": Audio.tone(1046.0, 0.3), "die": Audio.tone(140.0, 0.6), "swap": Audio.tone(500.0, 0.03),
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
	curve = ChainLevels.curve_for(level.points)
	path_pts = curve.get_baked_points()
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
	var pop: AudioStreamWAV = snd.pop if lvl == 1 else Audio.tone(660.0 * pow(1.19, lvl - 1), 0.14)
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


func show_select() -> void:
	state = State.SELECT
	model = null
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
	panel = VBoxContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_theme_constant_override("separation", 18)
	ui.add_child(panel)
	for t in [[title, 56], [text, 30]]:
		var l := Label.new()
		l.text = t[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", t[1])
		panel.add_child(l)
	for b: Array in buttons:
		var btn := Button.new()
		btn.name = "Btn%d" % panel.get_child_count()
		btn.text = b[0]
		btn.disabled = b.size() > 2 and b[2]
		btn.custom_minimum_size = Vector2(520, 76)
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 32)
		btn.pressed.connect(func() -> void:
			Audio.play_sfx(Audio.click)
			b[1].call())
		panel.add_child(btn)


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
	var vp := get_viewport_rect().size
	draw_rect(Rect2(-position / scale, vp / scale), Color("#10202a"))
	if model == null:
		return
	_draw_path()
	for c: Dictionary in coins:
		var a := 1.0 if c.life > 3.0 or int(c.life * 6) % 2 == 0 else 0.4
		draw_circle(c.pos, COIN_R, Color(0.95, 0.75, 0.2, a))
		draw_circle(c.pos, COIN_R * 0.6, Color(1.0, 0.9, 0.45, a))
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
		if f.text == "":
			draw_arc(f.pos, R + f.t * 40.0, 0, TAU, 24, Color(f.color, 1.0 - f.t), 4.0)
		else:
			draw_string(font, f.pos + Vector2(-150, -f.t * 50.0), f.text, HORIZONTAL_ALIGNMENT_CENTER, 300, 28, Color(1, 1, 1, 1.0 - f.t))
	_draw_hud()


func _draw_path() -> void:
	draw_polyline(path_pts, Color("#081218"), ChainModel.D + 12.0, true)
	draw_polyline(path_pts, Color("#1b3440"), ChainModel.D + 2.0, true)
	draw_circle(curve.sample_baked(0.0), R + 8.0, Color("#05090c"))
	var end := path_pts[-1]
	var danger := clampf((model.front_dist() / model.length - 0.6) / 0.4, 0.0, 1.0)
	var t := Time.get_ticks_msec() / 1000.0
	draw_circle(end, R + 14.0, Color("#05090c"))
	for i in 3:
		var a := t * 3.0 + i * TAU / 3.0
		draw_arc(end, R + 6.0 - i * 6.0, a, a + 2.2, 12, Color(0.3 + danger * 0.7, 0.5 - danger * 0.3, 0.9 - danger * 0.7), 3.0)


func _draw_ball(p: Vector2, color_idx: int, r: float) -> void:
	var c: Color = PALETTE[color_idx]
	draw_circle(p, r, c.darkened(0.4))
	draw_circle(p, r - 3.0, c)
	draw_circle(p + Vector2(-r * 0.3, -r * 0.35), r * 0.3, Color(1, 1, 1, 0.45))


func _draw_power_icon(p: Vector2, kind: int) -> void:
	var w := Color(1, 1, 1, 0.95)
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
				draw_line(p, p + aim * 6.0, Color(PALETTE[cur_color], 0.8), 3.0)
	draw_circle(c, SHOOTER_R, Color("#3b4a5c"))
	draw_circle(c, SHOOTER_R - 6.0, Color("#56697f"))
	var side := aim.orthogonal() * 20.0
	var tip := c + aim * (SHOOTER_R + 14.0)
	draw_colored_polygon(PackedVector2Array([c + side, tip + side * 0.8, tip - side * 0.8, c - side]), Color("#2b3644"))
	_draw_ball(c + aim * (SHOOTER_R - 4.0), cur_color, R)
	_draw_ball(c - aim * 22.0, next_color, 11.0)


func _draw_hud() -> void:
	var w := Color(1, 1, 1, 0.9)
	draw_string(font, Vector2(90, 38), "%s  •  %d pont" % [level.name, score], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, w)
	for i in mini(lives, 8):
		_draw_ball(Vector2(1240 - i * 30, 28), 3, 11.0)
	var bar := Rect2(480, 22, 320, 14)
	var fill := clampf(float(level_score) / level.target, 0.0, 1.0)
	draw_rect(bar, Color(1, 1, 1, 0.15))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fill, bar.size.y)), Color("#4fd16a") if not model.spawning else Color("#e8c23a"))
	var tags: PackedStringArray = []
	if model.reverse_left > 0.0:
		tags.append("Visszafelé")
	if model.slow_left > 0.0:
		tags.append("Lassítás")
	if aim_left > 0.0:
		tags.append("Célzás")
	if not tags.is_empty():
		draw_string(font, Vector2(90, 72), "  ".join(tags), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.7, 0.9, 1.0))
