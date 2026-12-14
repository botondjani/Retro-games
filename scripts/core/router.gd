extends Node
## Jelenetváltás menü és játékok között; az Android vissza gomb / Esc a menübe visz, a menüben kilép.

const MENU := "res://scenes/menu.tscn"

var current_game := ""
var _fade: ColorRect
var _fade_tw: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ThemeDB.fallback_font = Style.font(600)
	# Az alapértelmezett témába olvasztjuk, így CanvasLayer alatti felületekre is érvényes.
	var def := ThemeDB.get_default_theme()
	def.merge_with(Style.theme())
	def.default_font = Style.font(600)
	def.default_font_size = 30


func open_game(id: String) -> void:
	var g := Games.get_game(id)
	if g.is_empty():
		push_error("Ismeretlen játék: %s" % id)
		return
	current_game = id
	get_tree().change_scene_to_file(g.scene)
	_fade_in()


func back_to_menu() -> void:
	current_game = ""
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU)
	_fade_in()


## Jelenetváltás után sötétből kiúszik a kép (a váltást nem késlelteti).
func _fade_in() -> void:
	if _fade == null:
		var layer := CanvasLayer.new()
		layer.layer = 128
		add_child(layer)
		_fade = ColorRect.new()
		_fade.color = Style.BG
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.add_child(_fade)
	if _fade_tw:
		_fade_tw.kill()
	_fade.modulate.a = 1.0
	_fade_tw = create_tween()
	_fade_tw.tween_property(_fade, "modulate:a", 0.0, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## A játék jelenete maga kezelheti (szünetmenü): on_back() -> true, ha lekezelte.
func go_back() -> void:
	if current_game == "":
		get_tree().quit()
		return
	var s := get_tree().current_scene
	if s and s.has_method("on_back") and s.on_back():
		return
	back_to_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		go_back.call_deferred()
