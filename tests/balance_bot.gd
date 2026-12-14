extends SceneTree
## Automata játékos a golyólövő pályáinak hangolásához: CD=0.6 LVLS=0,1,2 godot --headless --path . -s res://tests/balance_bot.gd
func _initialize():
	create_timer(500.0).timeout.connect(quit)
	_r.call_deferred()

func pick(g) -> Vector2:
	var m = g.model
	var best := -1
	var best_score := -1
	for i in m.balls.size():
		var b = m.balls[i]
		if b.dist < 0 or b.dist > m.length or b.color != g.cur_color:
			continue
		var sc := 1
		if i > 0 and m.balls[i-1].color == b.color and m.touching(i): sc += 2
		if i < m.balls.size()-1 and m.balls[i+1].color == b.color and m.touching(i+1): sc += 2
		sc = sc * 1000 + int(b.dist)  # előrébb lévőt előnyben
		if sc > best_score:
			best_score = sc; best = i
	if best < 0:
		return Vector2.INF
	return g.curve.sample_baked(m.balls[best].dist)

func _r():
	root.get_node("Router").open_game("chain")
	for i in 5:
		await process_frame
	var g = current_scene
	for lvl in Array(OS.get_environment("LVLS").split(",")).map(func(x): return int(x)):
		for run in 1:
			g.start_level(lvl)
			g.model.rng.seed = run * 13 + lvl
			var t := 0.0
			var cooldown := 0.0
			var maxf_ := 0.0
			while t < 420.0 and g.state == g.State.PLAY:
				g._process(1.0 / 60.0)
				t += 1.0 / 60.0
				if g.model: maxf_ = maxf(maxf_, g.model.front_dist() / g.model.length)
				cooldown -= 1.0 / 60.0
				if cooldown <= 0.0 and g.model.front_dist() > 0:
					var p := pick(g)
					if p == Vector2.INF:
						g.swap()
					else:
						g.fire(p)
					cooldown = float(OS.get_environment("CD"))  # emberi tempó
			while g.state == g.State.DYING:
				g._process(1.0 / 60.0)
			printerr("pálya %d futás %d: %s  idő=%ds  pont=%d  életek=%d  legközelebb a véghez=%d%%" % [lvl + 1, run, ["SELECT","PLAY","DYING","WON","OVER"][g.state], int(t), g.score, g.lives, int(maxf_ * 100)])
	quit()
