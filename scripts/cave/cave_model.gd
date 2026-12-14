class_name CaveModel
extends RefCounted
## A Kincsbarlang logikája rajzolás nélkül. Két réteg: terep (fal, levél, ajtó...) és tárgyak (kő, gyémánt...).
## A játékos rácson lép 4 irányba, rá nem hat a gravitáció; a kövek esnek, és legurulnak a kerek tárgyakról.
##
## Terep:  # fal  % repedt fal (kalapáccsal törhető)  : levél (átásható, megtartja a követ)
##         G arany ajtó  I ezüst ajtó  = rács (nyomólapok nyitják)  _ nyomólap  @ ellenőrzőpont
##         ^ tüske  f tűzcsapda  X kijárat (elég lila gyémánt kell)
## Tárgyak: O kő  v lila gyémánt  r piros gyémánt  c láda  g arany kulcs  i ezüst kulcs
##          H kalapács  h életerő-ital  + extra élet
## Egyéb:  P játékos  S kígyó (vízszintesen jár)  Q pók (függőlegesen jár)

signal event(kind: String, cell: Vector2i)

const TICK := 0.12
const MOVE_TIME := 0.15
const HOLD_TIME := 1.0
const ENEMY_TIME := {"S": 0.45, "Q": 0.5}
const FIRE_PERIOD := 3.0
const FIRE_ON := 1.2
const INVULN := 1.2
const DEAD_TIME := 1.0
const MAX_HP := 4
const ROUND := "Ovr"
const OBJ_TERRAIN := "._@^f"
const TERRAIN_CHARS := "#%:GI=_@^fX"
const OBJECT_CHARS := "OvrcgiHh+"

var w := 0
var h := 0
var terrain: Array[String] = []
var objects: Array[String] = []
var falling := {}  # index -> true: az előző lépésben mozgott kő
var obj_from := {}  # index -> Vector2i: honnan érkezett ebben a lépésben (rajzoláshoz)
var enemies: Array = []  # {kind, cell, from, dir, timer, alive}
var chests: Array = []  # ládák tartalma olvasási sorrendben
var chest_i := 0

var player := Vector2i.ZERO
var player_from := Vector2i.ZERO
var facing := Vector2i.RIGHT
var hp := MAX_HP
var lives := 3
var purple := 0
var red := 0
var keys := {"G": 0, "I": 0}
var has_hammer := false
var required := 0
var gates_open := false
var state := "play"  # play, dead, won, over

var time := 0.0
var tick_acc := 0.0
var move_cd := 0.0
var hammer_cd := 0.0
var invuln := 0.0
var hold_t := 0.0
var dead_t := 0.0
var checkpoint := {}
var checkpoint_cell := Vector2i(-1, -1)


func load_level(rows: Array, meta: Dictionary) -> void:
	h = rows.size()
	w = rows[0].length()
	terrain.clear()
	objects.clear()
	enemies.clear()
	for y in h:
		for x in w:
			var ch: String = rows[y][x]
			var t := "."
			var o := ""
			if TERRAIN_CHARS.contains(ch):
				t = ch
			elif OBJECT_CHARS.contains(ch):
				o = ch
			elif ch == "P":
				player = Vector2i(x, y)
			elif ch == "S" or ch == "Q":
				var d := Vector2i.LEFT if ch == "S" else Vector2i.DOWN
				enemies.append({"kind": ch, "cell": Vector2i(x, y), "from": Vector2i(x, y), "dir": d, "timer": 0.0, "alive": true})
			terrain.append(t)
			objects.append(o)
	chests = meta.get("chests", [])
	required = meta.get("required", 0)
	player_from = player
	_snapshot()


func idx(c: Vector2i) -> int:
	return c.y * w + c.x


func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h


func terrain_at(c: Vector2i) -> String:
	return terrain[idx(c)] if inside(c) else "#"


func object_at(c: Vector2i) -> String:
	return objects[idx(c)] if inside(c) else ""


func enemy_at(c: Vector2i) -> Dictionary:
	for e: Dictionary in enemies:
		if e.alive and e.cell == c:
			return e
	return {}


## Tárgy (kő) beléphet-e a cellába.
func obj_free(c: Vector2i) -> bool:
	if not inside(c) or c == player or objects[idx(c)] != "" or not enemy_at(c).is_empty():
		return false
	var t := terrain[idx(c)]
	return OBJ_TERRAIN.contains(t) or t == "_" or (t == "=" and gates_open)


func fire_active(c: Vector2i) -> bool:
	return fmod(time + c.x * 0.37, FIRE_PERIOD) < FIRE_ON


# ---------------------------------------------------------------- frissítés


func update(delta: float, held: Vector2i, hammer := false) -> void:
	if state == "dead":
		dead_t -= delta
		if dead_t <= 0.0:
			_respawn()
		return
	if state != "play":
		return
	time += delta
	invuln = maxf(0.0, invuln - delta)
	move_cd = maxf(0.0, move_cd - delta)
	hammer_cd = maxf(0.0, hammer_cd - delta)
	if hammer:
		use_hammer()
	if held != Vector2i.ZERO and move_cd <= 0.0:
		if not try_move(held):
			move_cd = 0.12
	tick_acc += delta
	while tick_acc >= TICK and state == "play":
		tick_acc -= TICK
		_tick_objects()
	if state != "play":
		return
	_update_enemies(delta)
	_update_gates()
	# kő a fej fölött: rövid ideig tartható
	if object_at(player + Vector2i.UP) == "O":
		hold_t += delta
		if hold_t >= HOLD_TIME:
			_die("crush")
			return
	else:
		hold_t = 0.0
	if terrain_at(player) == "f" and fire_active(player):
		hurt()
	if not enemy_at(player).is_empty():
		hurt()


func _tick_objects() -> void:
	obj_from.clear()
	var new_falling := {}
	for y in range(h - 2, -1, -1):
		for x in w:
			var i := y * w + x
			if objects[i] != "O" or obj_from.has(i):
				continue
			var was := falling.has(i)
			var below := Vector2i(x, y + 1)
			if below == player:
				if was:
					_die("crush")
					return
				continue
			var e := enemy_at(below)
			if not e.is_empty():
				if was:
					e.alive = false
					event.emit("kill", below)
				else:
					continue
			if obj_free(below):
				_move_obj(i, idx(below))
				new_falling[idx(below)] = true
				continue
			if ROUND.contains(objects[idx(below)]):
				for dx in [-1, 1]:
					var side := Vector2i(x + dx, y)
					if obj_free(side) and obj_free(side + Vector2i.DOWN):
						_move_obj(i, idx(side))
						new_falling[idx(side)] = true
						break
			if was and objects[i] == "O":
				event.emit("land", Vector2i(x, y))  # esés után megállt
	falling = new_falling


func _move_obj(from_i: int, to_i: int) -> void:
	objects[to_i] = objects[from_i]
	objects[from_i] = ""
	obj_from[to_i] = Vector2i(from_i % w, from_i / w)


func _update_enemies(delta: float) -> void:
	for e: Dictionary in enemies:
		if not e.alive:
			continue
		e.timer += delta
		var period: float = ENEMY_TIME[e.kind]
		if e.timer < period:
			continue
		e.timer -= period
		e.from = e.cell
		var next: Vector2i = e.cell + e.dir
		if next == player:
			hurt()
			e.dir = -e.dir
			continue
		var ok := obj_free(next)
		if ok and e.kind == "S":
			ok = not obj_free(next + Vector2i.DOWN) and next + Vector2i.DOWN != player  # kígyó csak talajon
		if ok:
			e.cell = next
		else:
			e.dir = -e.dir


func _update_gates() -> void:
	var plates := 0
	var pressed := 0
	var gate_busy := false
	for i in terrain.size():
		var c := Vector2i(i % w, i / w)
		if terrain[i] == "_":
			plates += 1
			if objects[i] == "O" or c == player:
				pressed += 1
		elif terrain[i] == "=" and (objects[i] != "" or c == player):
			gate_busy = true
	var open := plates > 0 and pressed == plates
	if open != gates_open and not (gates_open and gate_busy):
		gates_open = open
		event.emit("gate", player)


# ---------------------------------------------------------------- játékos


func try_move(d: Vector2i) -> bool:
	if state != "play":
		return false
	facing = d
	var t := player + d
	if not inside(t):
		return false
	if not enemy_at(t).is_empty():
		hurt()
		return false
	var tc := terrain[idx(t)]
	match tc:
		"#", "%":
			return false
		"=":
			if not gates_open:
				return false
		"G", "I":
			if keys[tc] <= 0:
				event.emit("locked", t)
				return false
			keys[tc] -= 1
			terrain[idx(t)] = "."
			event.emit("door", t)
		"X":
			if purple < required:
				event.emit("need", t)
				return false
	var o := objects[idx(t)]
	if o == "O":
		var beyond := t + d
		if d.y != 0 or falling.has(idx(t)) or not obj_free(beyond):
			return false
		_move_obj(idx(t), idx(beyond))
		event.emit("push", beyond)
	elif o == "c":
		objects[idx(t)] = chests[chest_i] if chest_i < chests.size() else "v"
		chest_i += 1
		event.emit("chest", t)
		move_cd = MOVE_TIME
		return true
	elif o != "":
		_collect(o, t)
	if tc == ":":
		terrain[idx(t)] = "."
		event.emit("dig", t)
	player_from = player
	player = t
	move_cd = MOVE_TIME
	match terrain[idx(t)]:
		"X":
			state = "won"
			event.emit("win", t)
		"@":
			_snapshot()  # újralépéskor is frissül, de csak az első alkalom jelez
			if checkpoint_cell != t:
				checkpoint_cell = t
				event.emit("checkpoint", t)
		"^":
			hurt()
	return true


func _collect(o: String, c: Vector2i) -> void:
	objects[idx(c)] = ""
	match o:
		"v":
			purple += 1
		"r":
			red += 1
		"g":
			keys.G += 1
		"i":
			keys.I += 1
		"H":
			has_hammer = true
		"h":
			hp = mini(hp + 1, MAX_HP)
		"+":
			lives += 1
	event.emit("get_" + o, c)


func use_hammer() -> void:
	if not has_hammer or hammer_cd > 0.0 or state != "play":
		return
	hammer_cd = 0.3
	var t := player + facing
	event.emit("swing", t)
	var e := enemy_at(t)
	if not e.is_empty():
		e.alive = false
		event.emit("kill", t)
	elif terrain_at(t) == "%":
		terrain[idx(t)] = "."
		event.emit("break", t)


func hurt() -> void:
	if invuln > 0.0 or state != "play":
		return
	hp -= 1
	invuln = INVULN
	event.emit("hurt", player)
	if hp <= 0:
		_die("hurt")


func _die(kind: String) -> void:
	state = "dead"
	dead_t = DEAD_TIME
	lives -= 1
	event.emit("die_" + kind, player)


## Visszatérés az utolsó ellenőrzőponthoz (elakadás esetén); egy életbe kerül.
func return_to_checkpoint() -> void:
	if state != "play":
		return
	lives -= 1
	event.emit("return", player)
	_respawn()


func _respawn() -> void:
	if lives <= 0:
		state = "over"
		event.emit("over", player)
		return
	_restore()
	hp = MAX_HP
	invuln = INVULN
	hold_t = 0.0
	state = "play"


func _snapshot() -> void:
	checkpoint = {
		"terrain": terrain.duplicate(), "objects": objects.duplicate(),
		"enemies": enemies.map(func(e: Dictionary) -> Dictionary: return e.duplicate()),
		"player": player, "purple": purple, "red": red, "keys": keys.duplicate(),
		"hammer": has_hammer, "chest_i": chest_i,
	}


func _restore() -> void:
	var s := checkpoint
	terrain.assign(s.terrain.duplicate())
	objects.assign(s.objects.duplicate())
	enemies = s.enemies.map(func(e: Dictionary) -> Dictionary: return e.duplicate())
	player = s.player
	player_from = player
	purple = s.purple
	red = s.red
	keys = s.keys.duplicate()
	has_hammer = s.hammer
	chest_i = s.chest_i
	falling.clear()
	obj_from.clear()
	gates_open = false
