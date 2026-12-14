class_name ChainModel
extends RefCounted
## A golyólánc logikája rajzolás nélkül. Minden golyó helye a pálya mentén mért távolság (dist).
## A lánc hátsó szakaszát a kezdőpont felől érkező golyók tolják előre; a robbanások után
## elöl maradt szakaszok állnak, és ha a rés két szélén azonos szín van, visszagurulnak (kombó).

signal exploded(removed: Array, level: int)  # level: 1 = közvetlen találat, 2+ = kombó
signal power_triggered(kind: int, ball: Ball)
signal reached_end

enum Power { NONE, REVERSE, SLOW, AIM, BOMB }

const D := 36.0  # golyóátmérő
const TOUCH_EPS := 0.5
const PULL_SPEED := 520.0
const BOMB_RANGE := 2.6 * D
const POWER_TIME := 18.0
const REVERSE_TIME := 3.0
const SLOW_TIME := 8.0


class Ball:
	var id := 0
	var color := 0
	var dist := 0.0
	var power := 0
	var power_left := 0.0
	var combo := 0  # >0: egy robbanás utáni rés elején áll; ennyi volt a robbanás szintje
	var shown_dist := 0.0  # rajzoláshoz simított hely
	var from_pos := Vector2.ZERO  # beillesztési animáció kezdőpontja
	var from_t := 1.0


var balls: Array[Ball] = []
var length := 1000.0
var colors := 4
var speed := 40.0
var rush_speed := 420.0
var rush_until := 0.0  # amíg az első golyó ide nem ér, gyorsan gurul be a lánc
var spawning := true
var dying := false
var reverse_left := 0.0
var slow_left := 0.0
var last_insert_exploded := false
var rng := RandomNumberGenerator.new()

var _ids := 0
var _ended := false


func new_ball(color: int, dist: float) -> Ball:
	_ids += 1
	var b := Ball.new()
	b.id = _ids
	b.color = color
	b.dist = dist
	b.shown_dist = dist
	return b


func front_dist() -> float:
	return balls[-1].dist if not balls.is_empty() else -INF


func touching(i: int) -> bool:
	return balls[i].dist - balls[i - 1].dist <= D + TOUCH_EPS


func segments() -> Array:
	var segs := []
	if balls.is_empty():
		return segs
	var s := 0
	for i in range(1, balls.size()):
		if not touching(i):
			segs.append([s, i - 1])
			s = i
	segs.append([s, balls.size() - 1])
	return segs


func present_colors() -> Array[int]:
	var out: Array[int] = []
	for b in balls:
		if not out.has(b.color):
			out.append(b.color)
	return out


## Lövedékszín: csak a láncban még meglévő színekből.
func random_shot_color() -> int:
	var cs := present_colors()
	return cs[rng.randi() % cs.size()] if not cs.is_empty() else rng.randi() % colors


func update(delta: float) -> void:
	reverse_left = maxf(0.0, reverse_left - delta)
	slow_left = maxf(0.0, slow_left - delta)
	if dying:
		for b in balls:
			b.dist += rush_speed * 1.5 * delta
		for i in range(balls.size() - 1, -1, -1):
			if balls[i].dist > length + D:
				balls.remove_at(i)
		_update_shown(delta)
		return

	for b in balls:
		if b.power != Power.NONE:
			b.power_left -= delta
			if b.power_left <= 0.0:
				b.power = Power.NONE

	if spawning:
		if balls.is_empty():
			balls.append(new_ball(_spawn_color(), -D))
		while balls[0].dist >= 0.0:
			balls.insert(0, new_ball(_spawn_color(), balls[0].dist - D))
	if balls.is_empty():
		return

	var before := _gap_fronts()
	var segs := segments()
	var rushing := front_dist() < rush_until
	var v := speed * (0.4 if slow_left > 0.0 else 1.0)
	if rushing:
		v = rush_speed
	elif reverse_left > 0.0:
		v = -speed * 1.5
	var back: Array = segs[0]
	for i in range(back[0], back[1] + 1):
		balls[i].dist += v * delta
	for k in range(1, segs.size()):
		var seg: Array = segs[k]
		if balls[seg[0]].color == balls[seg[0] - 1].color:
			for i in range(seg[0], seg[1] + 1):
				balls[i].dist -= PULL_SPEED * delta
	_resolve()
	_handle_joins(before)
	_update_shown(delta)

	if not _ended and not balls.is_empty() and front_dist() >= length:
		_ended = true
		reached_end.emit()


## Lövedék beillesztése a hit_idx golyó elé (in_front) vagy mögé.
func insert(hit_idx: int, in_front: bool, color: int) -> Ball:
	var target := balls[hit_idx]
	var b := new_ball(color, target.dist + (D if in_front else 0.0))
	var before := _gap_fronts()
	balls.insert(hit_idx + 1 if in_front else hit_idx, b)
	_resolve()
	last_insert_exploded = _try_match(balls.find(b), 1)
	_handle_joins(before)
	return b


func assign_random_power() -> void:
	var candidates: Array[Ball] = []
	for b in balls:
		if b.power == Power.NONE and b.dist > D and b.dist < length - D:
			candidates.append(b)
	if candidates.is_empty():
		return
	var b := candidates[rng.randi() % candidates.size()]
	b.power = 1 + rng.randi() % 4
	b.power_left = POWER_TIME


func _spawn_color() -> int:
	if balls.is_empty() or colors < 2:
		return rng.randi() % colors
	var c := balls[0].color
	var run2 := balls.size() >= 2 and balls[1].color == c and touching(1)
	if not run2 and rng.randf() < 0.45:
		return c
	var nc := rng.randi() % (colors - 1)
	return nc if nc < c else nc + 1


## Átfedés feloldása: minden golyó legalább D-vel az előző előtt.
func _resolve() -> void:
	for i in range(1, balls.size()):
		var min_d := balls[i - 1].dist + D
		if balls[i].dist < min_d:
			balls[i].dist = min_d


## A rések elülső golyóinak azonosítói.
func _gap_fronts() -> Array[int]:
	var ids: Array[int] = []
	for i in range(1, balls.size()):
		if not touching(i):
			ids.append(balls[i].id)
	return ids


## A korábbi rések közül az összezárultaknál egyezést keres (kombó).
func _handle_joins(before: Array[int]) -> void:
	for id in before:
		var idx := -1
		for i in balls.size():
			if balls[i].id == id:
				idx = i
				break
		if idx <= 0 or not touching(idx):
			continue
		var level := balls[idx].combo + 1 if balls[idx].combo > 0 else 1
		balls[idx].combo = 0
		_try_match(idx, level)


func _try_match(idx: int, level: int) -> bool:
	var c := balls[idx].color
	var lo := idx
	while lo > 0 and balls[lo - 1].color == c and touching(lo):
		lo -= 1
	var hi := idx
	while hi < balls.size() - 1 and balls[hi + 1].color == c and touching(hi + 1):
		hi += 1
	if hi - lo + 1 < 3:
		return false

	var removed: Array[Ball] = []
	for i in range(lo, hi + 1):
		removed.append(balls[i])
	for b in removed.duplicate():
		if b.power == Power.BOMB:
			for o in balls:
				if not removed.has(o) and absf(o.dist - b.dist) <= BOMB_RANGE:
					removed.append(o)
	var max_d := -INF
	for b in removed:
		max_d = maxf(max_d, b.dist)
		balls.erase(b)
	for i in balls.size():
		if balls[i].dist > max_d:
			if i > 0:
				balls[i].combo = level
			break

	exploded.emit(removed, level)
	for b in removed:
		match b.power:
			Power.REVERSE:
				reverse_left = REVERSE_TIME
			Power.SLOW:
				slow_left = SLOW_TIME
		if b.power != Power.NONE:
			power_triggered.emit(b.power, b)
	return true


func _update_shown(delta: float) -> void:
	var k := minf(1.0, 16.0 * delta)
	for b in balls:
		b.shown_dist = lerpf(b.shown_dist, b.dist, k)
		b.from_t = minf(1.0, b.from_t + delta * 7.0)
