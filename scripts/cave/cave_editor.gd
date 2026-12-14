class_name CaveEditor
extends CanvasLayer
## Kincsbarlang pályaszerkesztő: elemek a jobb oldali palettáról, koppintás/húzás a rácson rajzol.
## 3 mentési hely; a pálya a "Próba" gombbal kipróbálható. A keret fala és a Start/Kijárat nem törölhető.

signal play_requested
signal closed
signal changed

const W := 16
const H := 10
const SECTION := "cave_custom"
const TILES := [
	[".", "Üres"], ["#", "Fal"], ["%", "Repedt fal"], [":", "Levél"], ["O", "Kő"], ["v", "Lila"],
	["r", "Piros"], ["c", "Láda"], ["P", "Start"], ["X", "Kijárat"], ["S", "Kígyó"], ["Q", "Pók"],
	["g", "Arany kulcs"], ["G", "Arany ajtó"], ["i", "Ezüst kulcs"], ["I", "Ezüst ajtó"], ["_", "Nyomólap"], ["=", "Rács"],
	["@", "Ellenőrző"], ["^", "Tüske"], ["f", "Tűz"], ["H", "Kalapács"], ["h", "Ital"], ["+", "Élet"],
]

var slot := 0
var rows: Array[String] = []
var required := 0
var tile := "#"
var req_label := Label.new()
var pal := GridContainer.new()
var side := VBoxContainer.new()


static func blank() -> Array[String]:
	var r: Array[String] = []
	for y in H:
		r.append("#".repeat(W) if y == 0 or y == H - 1 else "#" + ".".repeat(W - 2) + "#")
	r[1][1] = "P"
	r[H - 2][W - 2] = "X"
	return r


static func has_slot(i: int) -> bool:
	return Save.get_value(SECTION, "map_%d" % i) != null


func _ready() -> void:
	layer = 6
	pal.columns = 3
	pal.add_theme_constant_override("h_separation", 6)
	pal.add_theme_constant_override("v_separation", 6)
	pal.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	pal.grow_horizontal = Control.GROW_DIRECTION_BEGIN  # a jobb szélhez tapad, balra nő
	pal.grow_vertical = Control.GROW_DIRECTION_BOTH
	pal.offset_right = -12.0
	var group := ButtonGroup.new()
	for t: Array in TILES:
		var b := _button(t[1], func() -> void: tile = t[0], 20)
		b.name = "Tile_" + t[0]
		b.custom_minimum_size = Vector2(96, 50)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = t[0] == tile
		pal.add_child(b)
	add_child(pal)
	side.add_theme_constant_override("separation", 10)
	side.position = Vector2(16, 90)
	add_child(side)
	side.add_child(_button("Próba", func() -> void:
		save()
		play_requested.emit()))
	side.add_child(_button("Kész", func() -> void:
		save()
		closed.emit()))
	side.add_child(_button("Új (törlés)", func() -> void:
		rows = blank()
		required = 0
		_changed()))
	req_label.add_theme_font_size_override("font_size", 26)
	side.add_child(req_label)
	var req := HBoxContainer.new()
	req.add_theme_constant_override("separation", 10)
	req.add_child(_button(" − ", func() -> void: set_required(required - 1)))
	req.add_child(_button(" + ", func() -> void: set_required(required + 1)))
	side.add_child(req)


func _button(text: String, cb: Callable, size := 28) -> Button:
	var b := Button.new()
	b.name = text.strip_edges()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(0, 56)
	b.pressed.connect(func() -> void:
		Audio.play_sfx(Audio.click)
		cb.call())
	return b


## A pálya számára szabad vízszintes sáv a gombok és a paletta között.
func free_x(vp_width: float) -> Vector2:
	return Vector2(side.position.x + side.get_combined_minimum_size().x + 16.0,
		vp_width + pal.offset_right - pal.get_combined_minimum_size().x - 16.0)


func open(i: int) -> void:
	slot = i
	var saved: Variant = Save.get_value(SECTION, "map_%d" % i)
	rows = blank()
	if saved is Array and saved.size() == H:
		rows.assign(saved)
	required = int(Save.get_value(SECTION, "req_%d" % i, 0))
	_changed()


func save() -> void:
	Save.set_value(SECTION, "map_%d" % slot, rows)
	Save.set_value(SECTION, "req_%d" % slot, required)


## Az összes megszerezhető lila gyémánt (a láda alapból lilát ad).
func purple_total() -> int:
	var n := 0
	for r in rows:
		n += r.count("v") + r.count("c")
	return n


func set_required(n: int) -> void:
	required = clampi(n, 0, purple_total())
	_changed()


## Egy cella átírása a kiválasztott elemre; true, ha változott.
func paint(c: Vector2i) -> bool:
	if c.x < 1 or c.y < 1 or c.x > W - 2 or c.y > H - 2:
		return false
	var cur := rows[c.y][c.x]
	if cur == tile or cur == "P" or cur == "X":  # a Start és a Kijárat csak áthelyezhető
		return false
	if tile == "P" or tile == "X":
		for y in H:
			rows[y] = rows[y].replace(tile, ".")
	rows[c.y][c.x] = tile
	required = mini(required, purple_total())
	_changed()
	return true


func _changed() -> void:
	req_label.text = "Kell: %d / %d lila" % [required, purple_total()]
	changed.emit()

