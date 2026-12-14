class_name Games
## A gyűjtemény játékai. A címek munkacímek, átnevezhetők.

const LIST := [
	{"id": "ball", "title": "Labda kaland", "subtitle": "fizikás platformer", "color": Color("#d9453a"), "scene": "res://scenes/controls_test.tscn", "dpad": 1},
	{"id": "cave", "title": "Kincsbarlang", "subtitle": "rácsos puzzle-kaland", "color": Color("#3f8f4a"), "scene": "res://scenes/controls_test.tscn", "dpad": 2},
	{"id": "chain", "title": "Golyólánc", "subtitle": "golyólövő", "color": Color("#c9952a"), "scene": "res://scenes/controls_test.tscn", "dpad": 0},
]


static func get_game(id: String) -> Dictionary:
	for g: Dictionary in LIST:
		if g.id == id:
			return g
	return {}
