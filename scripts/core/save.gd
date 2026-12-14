extends Node
## Egyszerű JSON-mentés: szekciókra (pl. "settings", játék-azonosítók) bontott kulcs-érték párok.

const PATH := "user://save.json"

var data: Dictionary = {}


func _ready() -> void:
	load_data()


func load_data() -> void:
	data = {}
	if not FileAccess.file_exists(PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		data = parsed


func save_data() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func get_value(section: String, key: String, default: Variant = null) -> Variant:
	return data.get(section, {}).get(key, default)


func set_value(section: String, key: String, value: Variant) -> void:
	if not data.has(section):
		data[section] = {}
	data[section][key] = value
	save_data()
