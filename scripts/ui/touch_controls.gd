class_name TouchControls
extends CanvasLayer
## Képernyős vezérlő: D-pad (nincs / vízszintes / 4 irányú) és akciógombok, többujjas érintéssel.
## A gombok a közös akciókat (Actions) nyomják, így a játékok csak Input.is_action_pressed()-t néznek.

enum DPad { NONE, HORIZONTAL, FOUR_WAY }

const RADIUS := 66.0
const MARGIN := 36.0
const LABELS := {"action_a": "A", "action_b": "B"}

@export var dpad: DPad = DPad.FOUR_WAY
@export var buttons: PackedStringArray = ["action_a", "action_b"]

var pads := {}  # akció -> Pad


func _ready() -> void:
	layer = 10
	if dpad != DPad.NONE:
		_add_pad("move_left", "left")
		_add_pad("move_right", "right")
	if dpad == DPad.FOUR_WAY:
		_add_pad("move_up", "up")
		_add_pad("move_down", "down")
	for a in buttons:
		_add_pad(a, LABELS.get(a, a))
	var back := Button.new()
	back.name = "Back"
	back.icon = _pause_icon()
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(64, 64)
	back.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Style.button_styles(back, Color("#2b2566"))
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb: StyleBoxFlat = back.get_theme_stylebox(st)
		sb.set_content_margin_all(10)
	back.position = Vector2(14, 12)
	back.pressed.connect(Router.go_back)
	add_child(back)
	get_viewport().size_changed.connect(_layout)
	_layout()


static func _pause_icon() -> ImageTexture:
	var img := Image.create(30, 30, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(6, 4, 7, 22), Color.WHITE)
	img.fill_rect(Rect2i(17, 4, 7, 22), Color.WHITE)
	return ImageTexture.create_from_image(img)


func _add_pad(action: String, kind: String) -> void:
	var pad := Pad.new()
	pad.kind = kind
	pad.radius = RADIUS
	var btn := TouchScreenButton.new()
	var shape := CircleShape2D.new()
	shape.radius = RADIUS * 1.15  # kicsit nagyobb érintési terület, mint a rajz
	btn.shape = shape
	btn.shape_centered = false
	btn.action = action
	btn.passby_press = kind in ["left", "right", "up", "down"]  # ujjcsúsztatás a D-padon
	btn.pressed.connect(pad.set_pressed.bind(true))
	btn.released.connect(pad.set_pressed.bind(false))
	pad.add_child(btn)
	add_child(pad)
	pads[action] = pad


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var y := vp.y - MARGIN - RADIUS
	var d := RADIUS * 2.15
	if dpad == DPad.FOUR_WAY:
		var c := Vector2(MARGIN + RADIUS + d, vp.y - MARGIN - RADIUS - d)
		pads.move_left.position = c + Vector2(-d, 0)
		pads.move_right.position = c + Vector2(d, 0)
		pads.move_up.position = c + Vector2(0, -d)
		pads.move_down.position = c + Vector2(0, d)
	elif dpad == DPad.HORIZONTAL:
		pads.move_left.position = Vector2(MARGIN + RADIUS, y)
		pads.move_right.position = Vector2(MARGIN + RADIUS + d, y)
	var x := vp.x - MARGIN - RADIUS
	for i in buttons.size():
		# jobbról balra, enyhén lépcsőzve
		pads[buttons[i]].position = Vector2(x - i * d, y - (0.0 if i % 2 == 0 else RADIUS * 0.9))


class Pad extends Node2D:
	var kind := ""
	var radius := 60.0
	var pressed := false
	var k := 0.0  # lenyomottság 0..1, rövid átmenettel (nem kattan egyből)

	func _ready() -> void:
		set_process(false)

	func set_pressed(on: bool) -> void:
		pressed = on
		set_process(true)

	func _process(delta: float) -> void:
		k = move_toward(k, 1.0 if pressed else 0.0, delta * 14.0)
		set_process(k != (1.0 if pressed else 0.0))
		queue_redraw()

	func _draw() -> void:
		var col: Color = {"A": Style.PINK, "B": Color("#3fb8ff")}.get(kind, Color("#8f86ff"))
		var lift := lerpf(-4.0, 0.0, k)  # lenyomva "besüllyed"
		draw_circle(Vector2(0, 5), radius, Color(0, 0, 0, 0.28))  # árnyék
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * (1.0 - 0.05 * k))
		draw_circle(Vector2(0, lift), radius, Color(col.darkened(0.55), lerpf(0.42, 0.55, k)))
		draw_arc(Vector2(0, lift), radius - 2.0, 0, TAU, 48, Color(col.lightened(0.3), lerpf(0.6, 0.95, k)), 4.0, true)
		if k > 0.0:
			draw_circle(Vector2(0, lift), radius * 0.85, Color(col, 0.25 * k))
		var ink := Color(1, 1, 1, lerpf(0.8, 0.95, k))
		var dirs := {"right": 0.0, "down": PI / 2, "left": PI, "up": -PI / 2}
		if dirs.has(kind):
			var r := radius * 0.4
			var pts := PackedVector2Array([Vector2(r, 0), Vector2(-r * 0.55, -r * 0.85), Vector2(-r * 0.55, r * 0.85)])
			var rot := Transform2D(dirs[kind], Vector2(0, lift))
			draw_colored_polygon(rot * pts, ink)
		else:
			Gfx.text(self, Vector2(-radius, lift + 17), kind, 50, ink, HORIZONTAL_ALIGNMENT_CENTER, radius * 2)
