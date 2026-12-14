class_name Gfx
## Kódból generált, gyorsítótárazott textúrák: árnyalt gömbök, fényudvarok, zajos csempék.
## (Képfájlok helyett; egyszer készülnek el, utána csak kirajzoljuk őket.)

const LIGHT := Vector3(-0.45, -0.6, 0.66)

static var _cache := {}


## Árnyalt gömb (szórt fény, csúcsfény, perem); r a sugár pixelben.
static func sphere(color: Color, r: int, shine := 1.0) -> ImageTexture:
	var key := "s%s%d%.2f" % [color.to_html(), r, shine]
	if _cache.has(key):
		return _cache[key]
	var size := r * 2 + 2
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var l := LIGHT.normalized()
	var h := (l + Vector3(0, 0, 1)).normalized()
	var c0 := Vector2(r + 1, r + 1)
	for y in size:
		for x in size:
			var v := (Vector2(x + 0.5, y + 0.5) - c0) / r
			var d := v.length()
			if d > 1.0 + 1.0 / r:
				continue
			var z := sqrt(maxf(0.0, 1.0 - minf(d, 1.0) * minf(d, 1.0)))
			var n := Vector3(v.x, v.y, z).normalized()
			var diff := maxf(0.0, n.dot(l))
			var spec := pow(maxf(0.0, n.dot(h)), 48.0) * 0.9 * shine
			var bounce := maxf(0.0, n.dot(Vector3(0.3, 0.8, 0.2))) * 0.18  # alulról visszavert fény
			var col := color * (0.38 + 0.72 * diff + bounce)
			col = col.lerp(Color.WHITE, clampf(spec, 0.0, 1.0))
			col.a = clampf((1.0 - d) * r + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, col)
	return _store(key, img)


## Puha fényudvar: középen telt, kifelé elhal.
static func glow(color: Color, r: int) -> ImageTexture:
	var key := "g%s%d" % [color.to_html(), r]
	if _cache.has(key):
		return _cache[key]
	var size := r * 2
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := (Vector2(x + 0.5, y + 0.5) - Vector2(r, r)).length() / r
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(color, color.a * a * a))
	return _store(key, img)


## Négyzetes, zajjal textúrázott csempe (kő, föld): alapszín ± változás, opcionális élkiemelés.
static func tile(base: Color, size: int, amount: float, seed_: int, bevel := 0.0, freq := 0.08) -> ImageTexture:
	var key := "t%s%d%.2f%d%.2f%.3f" % [base.to_html(), size, amount, seed_, bevel, freq]
	if _cache.has(key):
		return _cache[key]
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = 3
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var v := n.get_noise_2d(x, y) * amount
			var col := base.lightened(v) if v > 0.0 else base.darkened(-v)
			if bevel > 0.0:
				var e := mini(mini(x, y), mini(size - 1 - x, size - 1 - y))
				if e < 3:
					col = col.lightened(bevel) if x < size - 1 - y else col.darkened(bevel)  # bal-felső világos, jobb-alsó sötét
			img.set_pixel(x, y, col)
	return _store(key, img)


## Függőleges színátmenet (égbolt, háttér).
static func vgradient(top: Color, bottom: Color, h := 256) -> ImageTexture:
	var key := "v%s%s%d" % [top.to_html(), bottom.to_html(), h]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(1, h, false, Image.FORMAT_RGBA8)
	for y in h:
		img.set_pixel(0, y, top.lerp(bottom, float(y) / (h - 1)))
	return _store(key, img)


static func _store(key: String, img: Image) -> ImageTexture:
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## Gömb kirajzolása p középponttal (a textúra méretétől függetlenül r sugárral).
static func draw_sphere(ci: CanvasItem, p: Vector2, r: float, color: Color, shine := 1.0) -> void:
	var tex := sphere(color, clampi(int(r), 6, 64), shine)
	var s := r * 2.0 * tex.get_width() / (tex.get_width() - 2.0)
	ci.draw_texture_rect(tex, Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false)


## Egyetlen fehér textúra, a színt modulálással kapja: így tetszőleges (akár képkockánként
## változó) szín sem hoz létre új textúrát a gyorsítótárban.
static func draw_glow(ci: CanvasItem, p: Vector2, r: float, color: Color) -> void:
	ci.draw_texture_rect(glow(Color.WHITE, 64), Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, color)


## Kontúros szöveg (pontfelirat, HUD).
static func text(ci: CanvasItem, p: Vector2, s: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER, width := -1.0) -> void:
	var f := Style.font(800)
	ci.draw_string_outline(f, p, s, align, width, size, maxi(4, size / 5), Color(0, 0, 0, color.a * 0.8))
	ci.draw_string(f, p, s, align, width, size, color)


## Csiszolt drágakő (felülnézeti "briliáns"): lapok eltérő fényességgel.
static func draw_gem(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var top := c + Vector2(0, -r * 0.55)
	var mid := c + Vector2(0, -r * 0.2)
	var p := [c + Vector2(-r, -r * 0.2), c + Vector2(-r * 0.5, -r * 0.7), c + Vector2(r * 0.5, -r * 0.7), c + Vector2(r, -r * 0.2), c + Vector2(0, r)]
	ci.draw_colored_polygon(PackedVector2Array(p), col)
	ci.draw_colored_polygon(PackedVector2Array([p[0], p[1], top, mid]), col.lightened(0.35))
	ci.draw_colored_polygon(PackedVector2Array([p[1], p[2], top]), col.lightened(0.55))
	ci.draw_colored_polygon(PackedVector2Array([p[2], p[3], mid, top]), col.lightened(0.15))
	ci.draw_colored_polygon(PackedVector2Array([p[3], p[4], mid]), col.darkened(0.35))
	ci.draw_colored_polygon(PackedVector2Array([p[0], mid, p[4]]), col.darkened(0.1))


## Négyágú csillanás (s: méret; túl kicsinél nem rajzol, mert elfajult sokszög lenne).
static func draw_sparkle(ci: CanvasItem, p: Vector2, s: float, col := Color.WHITE) -> void:
	if s < 1.0:
		return
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s * 2), p + Vector2(s * 0.35, 0), p + Vector2(0, s * 2), p + Vector2(-s * 0.35, 0)]), col)
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 2, 0), p + Vector2(0, s * 0.35), p + Vector2(s * 2, 0), p + Vector2(0, -s * 0.35)]), col)
