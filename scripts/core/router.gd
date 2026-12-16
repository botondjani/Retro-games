extends Node
## Jelenetváltás menü és játékok között; az Android vissza gomb / Esc a menübe visz, a menüben kilép.

const MENU := "res://scenes/menu.tscn"

var current_game := ""
var _fade: ColorRect
var _fade_tw: Tween
## Ha az előző futás váratlanul ért véget (összeomlás): annak utolsó feljegyzett állapota.
var crash_report := ""
const CRUMB := "user://session.txt"
var _crumb_t := 0.0
var _in_bg := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ThemeDB.fallback_font = Style.font(600)
	# Az alapértelmezett témába olvasztjuk, így CanvasLayer alatti felületekre is érvényes.
	var def := ThemeDB.get_default_theme()
	def.merge_with(Style.theme())
	def.default_font = Style.font(600)
	def.default_font_size = 30
	var prev := FileAccess.get_file_as_string(CRUMB)  # nincs fájl: ""
	if prev.begins_with("RUN"):
		crash_report = prev.substr(prev.find("\n") + 1).strip_edges() + _log_errors()
	# A javított motor natív összeomláskor ide írja a hívási láncot (engine/README.md).
	var native := FileAccess.get_file_as_string("user://crash.txt").strip_edges()
	if native != "":
		var lines := native.split("\n")
		var frames := PackedStringArray()  # a motor saját kódja csak eltolásként, más könyvtár névvel
		for l in lines.slice(1, 16):
			frames.append(l.replace("libgodot_android.so+0x", ""))
		var rows := PackedStringArray([lines[0]])
		for i in range(0, frames.size(), 5):
			rows.append(" ".join(frames.slice(i, i + 5)))
		crash_report = (crash_report + "\n" + "\n".join(rows)).strip_edges()
		DirAccess.remove_absolute("user://crash.txt")
	_crumb(true)


## Kétmásodpercenként feljegyzi az állapotot; rendes kilépéskor / háttérbe kerüléskor "OK"-ra zár.
## Így egy összeomlás után a következő indításkor látszik, hol és milyen állapotban történt.
func _process(delta: float) -> void:
	_crumb_t -= delta
	if _crumb_t <= 0.0 and not _in_bg:
		_crumb_t = 2.0
		_crumb(true)


func _crumb(running: bool) -> void:
	var f := FileAccess.open(CRUMB, FileAccess.WRITE)
	if f == null:
		return
	var s := get_tree().current_scene
	var info: String = s.diag() if s and s.has_method("diag") else ""
	f.store_string("%s\n%s · %s\n%s · %d mp futás · %d FPS\nmemória %.0f MB · videó %.0f MB · node %d\n" % [
		"RUN" if running else "OK",
		Games.get_game(current_game).get("title", "Főmenü") if current_game != "" else "Főmenü", info,
		Time.get_time_string_from_system(), Time.get_ticks_msec() / 1000, Engine.get_frames_per_second(),
		OS.get_static_memory_usage() / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])


## Az előző futás naplójának utolsó hibasorai (ha a naplózás működik a telefonon).
func _log_errors() -> String:
	var newest := ""
	for n in DirAccess.get_files_at("user://logs"):
		if n != "godot.log" and n > newest:
			newest = n
	if newest == "":
		return ""
	var errs := Array(FileAccess.get_file_as_string("user://logs/" + newest).split("\n")).filter(
		func(l: String) -> bool: return l.begins_with("ERROR") or l.begins_with("SCRIPT ERROR") or l.contains("signal"))
	return "" if errs.is_empty() else "\n" + "\n".join(errs.slice(-3).map(func(l: String) -> String: return l.left(90)))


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
		_crumb(false)
		get_tree().quit()
		return
	var s := get_tree().current_scene
	if s and s.has_method("on_back") and s.on_back():
		return
	back_to_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back.call_deferred()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_in_bg = true  # háttérben a rendszer bármikor bezárhatja: az nem összeomlás
		_crumb(false)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_in_bg = false
		_crumb(true)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		go_back.call_deferred()
