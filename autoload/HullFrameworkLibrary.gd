extends Node

var _frameworks: Dictionary = {}   # id → framework dict

func _ready() -> void:
	var f := FileAccess.open("res://data/hull_frameworks.json", FileAccess.READ)
	if f == null:
		push_error("HullFrameworkLibrary: hull_frameworks.json not found")
		return
	var raw: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	for fw: Dictionary in raw["frameworks"]:
		_frameworks[fw["id"]] = fw

func get_framework(id: String) -> Dictionary:
	return _frameworks.get(id, {}) as Dictionary

func all_frameworks() -> Array:
	return _frameworks.values()
