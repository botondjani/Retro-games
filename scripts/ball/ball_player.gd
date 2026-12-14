class_name BallPlayer
extends CharacterBody2D
## A labda: gurulás tehetetlenséggel, ugrás, 3 forma eltérő fizikával, viselkedés vízben.
## A játék a step()-et hívja fix lépésközzel (a bemenetet is ő adja át), így tesztelhető.

enum Form { NORMAL, LIGHT, HEAVY }

signal landed(speed: float)  # földet ért (a függőleges sebességgel) – por, lapulás

## r: sugár, grav: gravitáció, jump: ugrás kezdősebessége, speed: max. vízszintes sebesség,
## water: függőleges gyorsulás vízben (+ süllyed, - felhajt), sink: max. süllyedési sebesség.
const STATS := {
	Form.NORMAL: {"r": 18.0, "grav": 1900.0, "jump": 760.0, "speed": 330.0, "accel": 1500.0, "water": 300.0, "sink": 140.0, "stroke": 430.0},
	Form.LIGHT: {"r": 23.0, "grav": 1100.0, "jump": 720.0, "speed": 290.0, "accel": 1100.0, "water": -1500.0, "sink": 0.0, "stroke": 0.0},
	Form.HEAVY: {"r": 18.0, "grav": 2600.0, "jump": 600.0, "speed": 250.0, "accel": 900.0, "water": 1700.0, "sink": 420.0, "stroke": 250.0},
}
const COYOTE := 0.1
const JUMP_BUFFER := 0.12

var form := Form.NORMAL
var in_water := false
var at_surface := false  # vízben, közvetlenül a felszín alatt
var roll := 0.0
var _coyote := 0.0
var _buffer := 0.0
var _stroke_cd := 0.0
var _shape := CircleShape2D.new()
# csak a megjelenést befolyásolják:
var squash := 0.0  # + lapul (földet éréskor), - nyúlik (elugráskor); rugóként leng vissza
var _squash_v := 0.0
var _prev_roll := 0.0  # a gördülés két fizikai lépés közti simításához
var look := 1.0  # a szemek iránya (-1 bal, 1 jobb), simítva
var trail: Array[Vector2] = []  # gyors mozgásnál elmosódott "szellemképek"
var _blink := 2.0
var _t := 0.0


func _ready() -> void:
	var cs := CollisionShape2D.new()
	cs.shape = _shape
	add_child(cs)
	floor_snap_length = 10.0
	floor_max_angle = deg_to_rad(50.0)
	floor_stop_on_slope = true
	set_form(form)


func stat(key: String) -> float:
	return STATS[form][key]


func radius() -> float:
	return _shape.radius


func set_form(f: Form) -> void:
	var grow: float = STATS[f].r - _shape.radius
	form = f
	_shape.radius = STATS[f].r
	if grow > 0.0:
		position.y -= grow  # ne akadjon bele a talajba
	queue_redraw()


func step(delta: float, dir: float, jump_pressed: bool) -> void:
	_buffer = JUMP_BUFFER if jump_pressed else maxf(0.0, _buffer - delta)
	_stroke_cd = maxf(0.0, _stroke_cd - delta)
	_coyote = COYOTE if is_on_floor() else maxf(0.0, _coyote - delta)

	var max_speed := stat("speed") * (0.7 if in_water else 1.0)
	var accel := stat("accel") * (1.0 if is_on_floor() else 0.75)
	if dir * velocity.x < 0.0:
		accel *= 1.6  # irányváltáskor gyorsabban fordul: kevésbé "csúszós"
	velocity.x = move_toward(velocity.x, dir * max_speed, accel * delta)

	if in_water:
		velocity.y += stat("water") * delta
		velocity.y = lerpf(velocity.y, 0.0, minf(1.0, 3.0 * delta))
		if stat("sink") > 0.0:
			velocity.y = minf(velocity.y, stat("sink"))
		if _buffer > 0.0:
			if at_surface and form != Form.HEAVY:
				velocity.y = -stat("jump")  # felszínről rendes ugrás
				_buffer = 0.0
			elif _stroke_cd <= 0.0 and stat("stroke") > 0.0:
				velocity.y = -stat("stroke")  # úszótempó
				_stroke_cd = 0.35
				_buffer = 0.0
	else:
		velocity.y += stat("grav") * delta
		if _buffer > 0.0 and _coyote > 0.0:
			velocity.y = -stat("jump")
			_buffer = 0.0
			_coyote = 0.0
			squash = -0.2  # elrugaszkodáskor megnyúlik
			_squash_v = 0.0

	var was_floor := is_on_floor()
	var vy := velocity.y
	move_and_slide()
	_prev_roll = roll
	roll += get_real_velocity().x * delta / radius()
	if not was_floor and is_on_floor() and vy > 250.0:
		squash = clampf(vy / 2200.0, 0.08, 0.32)
		_squash_v = 0.0
		landed.emit(vy)
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	# csillapított rugó: lapulás után kicsit túllendül, "zselés" visszarugózás
	_squash_v += (-squash * 380.0 - _squash_v * 18.0) * delta
	squash = clampf(squash + _squash_v * delta, -0.3, 0.35)
	if absf(velocity.x) > 20.0:
		look = move_toward(look, signf(velocity.x), delta * 6.0)
	_blink -= delta
	if _blink < -0.12:
		_blink = randf_range(2.0, 4.5)
	if velocity.length() >= 420.0:
		trail.push_front(global_position)
		if trail.size() > 6:
			trail.pop_back()
	elif not trail.is_empty():
		trail.pop_back()  # lassulva fokozatosan eltűnik
	queue_redraw()


func bounce(v: float) -> void:
	velocity.y = -v
	_coyote = 0.0


func _draw() -> void:
	var r := radius()
	var roll := lerpf(_prev_roll, self.roll, Engine.get_physics_interpolation_fraction())
	var col: Color = {Form.NORMAL: Color("#e8352c"), Form.LIGHT: Color("#f4d35e"), Form.HEAVY: Color("#7d8597")}[form]
	for i in range(trail.size() - 1, 0, -1):  # szellemképek
		draw_circle(to_local(trail[i]), r * (1.0 - i * 0.1), Color(col, 0.22 - i * 0.03))
	# lapulás földet éréskor, nyúlás gyors esésnél/emelkedésnél (az alja a talajon marad)
	var k := 0.0 if is_on_floor() else clampf(absf(velocity.y) / 3200.0, 0.0, 0.1)
	var sc := Vector2(1.0 + squash - k, 1.0 - squash + k)
	draw_set_transform(Vector2(0, r * squash), 0.0, sc)
	match form:
		Form.NORMAL:
			Gfx.draw_sphere(self, Vector2.ZERO, r, col)
			var d := Vector2.from_angle(roll)
			draw_arc(d * r * 0.25, r * 0.78, roll + 0.9, roll + 2.25, 12, Color(1, 1, 1, 0.45), 3.0, true)
		Form.LIGHT:
			var cols := [Color("#f4d35e"), Color("#f2f2f2"), Color("#3f8cff")]
			for i in 6:
				var a := roll + i * TAU / 6.0
				var pts := PackedVector2Array([Vector2.ZERO])
				for j in 7:
					pts.append(Vector2.from_angle(a + j * TAU / 36.0) * r)
				draw_colored_polygon(pts, cols[i % 3])
			draw_arc(Vector2.ZERO, r - 1.0, 0, TAU, 32, Color(0, 0, 0, 0.3), 2.0, true)
			Gfx.draw_glow(self, Vector2(-r * 0.3, -r * 0.35), r * 0.7, Color(1, 1, 1, 0.55))
		Form.HEAVY:
			Gfx.draw_sphere(self, Vector2.ZERO, r, col, 1.4)
			for i in 3:
				var p := Vector2.from_angle(roll + i * 2.1) * r * 0.62
				draw_circle(p, r * 0.12, Color("#4a4e59"))
				draw_circle(p + Vector2(-1, -1), r * 0.05, Color(1, 1, 1, 0.5))
	_draw_eyes(r)
	draw_set_transform(Vector2.ZERO)


## Két szem: a mozgás irányába néz, néha pislog; nehéz formában "elszánt" szemöldök.
func _draw_eyes(r: float) -> void:
	var shut := _blink < 0.0
	var dir := Vector2(look, clampf(velocity.y / 900.0, -0.6, 0.6))
	for side in [-1.0, 1.0]:
		var e := Vector2(look * r * 0.28 + side * r * 0.24, -r * 0.18)
		var er := Vector2(r * 0.19, r * (0.03 if shut else 0.25))
		draw_set_transform(Vector2(0, r * squash) + e * Vector2(1.0 + squash, 1.0 - squash), 0.0, er / 10.0)
		draw_circle(Vector2.ZERO, 10.0, Color.WHITE)
		if not shut:
			draw_circle(dir * 4.0, 5.5, Color("#1b1030"))
			draw_circle(dir * 4.0 + Vector2(-2, -3), 2.0, Color.WHITE)
		if form == Form.HEAVY:
			draw_line(Vector2(-12, -14 + side * 4.0 * look), Vector2(12, -14 - side * 4.0 * look), Color("#2a2d36"), 5.0)
	draw_set_transform(Vector2(0, r * squash), 0.0, Vector2(1.0 + squash, 1.0 - squash))
