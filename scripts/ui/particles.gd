class_name Particles
extends RefCounted
## Egyszerű, rajzolós részecskerendszer (por, szilánk, csillanás, felirat). A játék hívja
## az update()-et és a draw()-t a saját rajzoló elemén. Saját véletlenforrás: a játéklogikát nem zavarja.

enum Kind { DOT, SPARK, CHIP, TEXT, RING }

var list: Array = []  # {p, v, life, max, col, size, grav, kind, rot, spin, text}
var rng := RandomNumberGenerator.new()


## n darab részecske p-ből, véletlen irányba (dir körül spread szögben), speed körüli sebességgel.
func burst(p: Vector2, n: int, col: Color, speed: float, life := 0.6, size := 5.0, grav := 0.0,
		kind := Kind.DOT, dir := 0.0, spread := TAU) -> void:
	for i in n:
		var a := dir + rng.randf_range(-spread * 0.5, spread * 0.5)
		var l := life * rng.randf_range(0.7, 1.2)
		list.append({"p": p, "v": Vector2.from_angle(a) * speed * rng.randf_range(0.4, 1.1), "life": l, "max": l,
			"col": col, "size": size * rng.randf_range(0.6, 1.2), "grav": grav, "kind": kind,
			"rot": rng.randf() * TAU, "spin": rng.randf_range(-8.0, 8.0), "text": ""})


## Felúszó, kifakuló felirat (pont, "+1").
func text(p: Vector2, s: String, col: Color, size := 30.0) -> void:
	list.append({"p": p, "v": Vector2(0, -60), "life": 0.9, "max": 0.9, "col": col, "size": size, "grav": 0.0,
		"kind": Kind.TEXT, "rot": 0.0, "spin": 0.0, "text": s})


## Táguló, halványuló gyűrű (lökéshullám).
func ring(p: Vector2, col: Color, radius := 60.0, life := 0.4) -> void:
	list.append({"p": p, "v": Vector2.ZERO, "life": life, "max": life, "col": col, "size": radius, "grav": 0.0,
		"kind": Kind.RING, "rot": 0.0, "spin": 0.0, "text": ""})


func update(dt: float) -> void:
	for q: Dictionary in list:
		q.life -= dt
		q.v.y += q.grav * dt
		q.v *= 1.0 - minf(1.0, 1.5 * dt)  # légellenállás
		q.p += q.v * dt
		q.rot += q.spin * dt
	list = list.filter(func(q: Dictionary) -> bool: return q.life > 0.0)


func draw(ci: CanvasItem) -> void:
	for q: Dictionary in list:
		var k: float = q.life / q.max  # 1 -> 0
		var col := Color(q.col, q.col.a * minf(1.0, k * 2.0))
		match q.kind:
			Kind.DOT:
				ci.draw_circle(q.p, q.size * (0.4 + 0.6 * k), col)
			Kind.SPARK:
				Gfx.draw_sparkle(ci, q.p, q.size * k, col)
			Kind.CHIP:
				var s: float = q.size
				ci.draw_set_transform(q.p, q.rot)
				ci.draw_rect(Rect2(-s * 0.5, -s * 0.35, s, s * 0.7), col)
				ci.draw_set_transform(Vector2.ZERO)
			Kind.TEXT:
				# megjelenéskor kicsit "kiugrik"; méretezés transzformmal, hogy ne keletkezzen sok betűméret-gyorsítótár
				var pop := 1.0 + 0.35 * maxf(0.0, (k - 0.8) / 0.2)
				ci.draw_set_transform(q.p, 0.0, Vector2(pop, pop))
				Gfx.text(ci, Vector2(-150, 0), q.text, int(q.size), col, HORIZONTAL_ALIGNMENT_CENTER, 300)
				ci.draw_set_transform(Vector2.ZERO)
			Kind.RING:
				ci.draw_arc(q.p, q.size * (1.0 - k * k), 0, TAU, 32, col, 3.0 + 5.0 * k, true)
