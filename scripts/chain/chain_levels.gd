class_name ChainLevels
## A golyólövő pályái 1280×720-as logikai térben. Saját tervezésű útvonalak.


static func all() -> Array:
	return [
		{
			"name": "Kanyargó", "colors": 4, "speed": 32.0, "target": 3500, "ace": 100.0,
			"rush": 0.25, "shooter": Vector2(640, 380),
			"points": _smooth([Vector2(-60, 125), Vector2(1180, 125), Vector2(1180, 640),
				Vector2(120, 640), Vector2(120, 330), Vector2(380, 330)]),
		},
		{
			"name": "Örvény", "colors": 5, "speed": 38.0, "target": 5000, "ace": 130.0,
			"rush": 0.3, "shooter": Vector2(640, 380),
			"points": _spiral(Vector2(640, 380), Vector2(560, 280), Vector2(230, 140), 1.75),
		},
		{
			"name": "Kígyóút", "colors": 6, "speed": 44.0, "target": 6500, "ace": 150.0,
			"rush": 0.3, "shooter": Vector2(640, 625),
			"points": _smooth([Vector2(-60, 120), Vector2(1190, 120), Vector2(1190, 280),
				Vector2(90, 280), Vector2(90, 440), Vector2(1000, 440)]),
		},
	]


static func curve_for(points: PackedVector2Array) -> Curve2D:
	var c := Curve2D.new()
	c.bake_interval = 4.0
	for p in points:
		c.add_point(p)
	return c


## Sarkok lekerekítése (Chaikin), a végpontok maradnak.
static func _smooth(pts: Array, iterations := 4) -> PackedVector2Array:
	var cur := PackedVector2Array(pts)
	for it in iterations:
		var out := PackedVector2Array([cur[0]])
		for i in cur.size() - 1:
			var a := cur[i]
			var b := cur[i + 1]
			out.append(a.lerp(b, 0.25))
			out.append(a.lerp(b, 0.75))
		out.append(cur[-1])
		cur = out
	return cur


## Befelé tekeredő ellipszisspirál, bal oldalról beérkezve.
static func _spiral(center: Vector2, r0: Vector2, r1: Vector2, turns: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(-60, center.y)])
	var steps := int(turns * 64)
	for i in steps + 1:
		var t := float(i) / steps
		var a := PI + t * turns * TAU
		var r := r0.lerp(r1, t)
		pts.append(center + Vector2(cos(a) * r.x, sin(a) * r.y))
	return pts
