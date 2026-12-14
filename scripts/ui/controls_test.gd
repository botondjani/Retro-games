extends Node2D
## Helyőrző a játékok helyén: kipróbálható rajta a vezérlő, a hang és a mentés.

var controls: TouchControls
var ball := Vector2(640, 360)
var label := Label.new()
var beep := Audio.tone(520.0, 0.08)
var presses := 0


func _ready() -> void:
	var g := Games.get_game(Router.current_game)
	controls = TouchControls.new()
	controls.dpad = g.get("dpad", TouchControls.DPad.FOUR_WAY)
	add_child(controls)
	presses = int(Save.get_value(Router.current_game, "test_presses", 0))
	label.position = Vector2(120, 24)
	label.add_theme_font_size_override("font_size", 30)
	add_child(label)
	_update_label()


func _process(delta: float) -> void:
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var vp := get_viewport_rect().size
	ball = (ball + dir * 420.0 * delta).clamp(Vector2(40, 40), vp - Vector2(40, 40))
	for a in ["action_a", "action_b"]:
		if Input.is_action_just_pressed(a):
			presses += 1
			Save.set_value(Router.current_game, "test_presses", presses)
			Audio.play_sfx(beep)
	_update_label()
	queue_redraw()


func _update_label() -> void:
	var held: PackedStringArray = []
	for a: String in Actions.KEYS:
		if Input.is_action_pressed(a):
			held.append(a)
	var g := Games.get_game(Router.current_game)
	label.text = "%s – vezérlésteszt\nNyomva: %s\nA/B lenyomások (mentve): %d" % [g.get("title", "?"), ", ".join(held), presses]


func _draw() -> void:
	draw_rect(get_viewport_rect(), Color("#1d2438"))
	var g := Games.get_game(Router.current_game)
	draw_circle(ball, 36, g.get("color", Color.WHITE))
