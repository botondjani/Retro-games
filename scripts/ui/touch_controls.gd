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
	back.text = " ‖ "
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_font_size_override("font_size", 36)
	back.position = Vector2(16, 16)
	back.pressed.connect(Router.go_back)
	add_child(back)
	get_viewport().size_changed.connect(_layout)
	_layout()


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

	func set_pressed(on: bool) -> void:
		pressed = on
		queue_redraw()

	func _draw() -> void:
		var a := 0.55 if pressed else 0.28
		draw_circle(Vector2.ZERO, radius, Color(1, 1, 1, a * 0.6))
		draw_arc(Vector2.ZERO, radius, 0, TAU, 48, Color(1, 1, 1, a + 0.25), 4.0, true)
		var dirs := {"right": 0.0, "down": PI / 2, "left": PI, "up": -PI / 2}
		if dirs.has(kind):
			var r := radius * 0.42
			var pts := PackedVector2Array([Vector2(r, 0), Vector2(-r * 0.6, -r * 0.8), Vector2(-r * 0.6, r * 0.8)])
			var rot := Transform2D(dirs[kind], Vector2.ZERO)
			draw_colored_polygon(rot * pts, Color(1, 1, 1, a + 0.35))
		else:
			var font := ThemeDB.fallback_font
			draw_string(font, Vector2(-radius, 16), kind, HORIZONTAL_ALIGNMENT_CENTER, radius * 2, 44, Color(1, 1, 1, a + 0.4))
