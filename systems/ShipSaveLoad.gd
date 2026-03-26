class_name ShipSaveLoad
extends RefCounted
## ShipSaveLoad — save and load ship designs to/from user://ship_designs/*.json
## All functions are static.

const SAVE_DIR := "user://ship_designs/"


## Ensure save directory exists.
static func _ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_absolute(SAVE_DIR)


## Generate a simple unique id from the current timestamp + random bits.
static func _generate_id() -> String:
	return "design_%d_%d" % [int(Time.get_unix_time_from_system()), randi() % 9999]


## Save a design dict. Computes cached_stats before writing.
## Returns "" on success, error string on failure.
static func save_design(design: Dictionary) -> String:
	_ensure_dir()

	# Always recompute stats on save
	var stats: Dictionary = ShipStats.compute(design)
	design["cached_stats"] = stats.duplicate(true)
	design["cached_stats"].erase("_agg")  # strip internal aggregation data

	# Assign id if missing
	if not design.has("design_id") or str(design.get("design_id", "")).is_empty():
		design["design_id"] = _generate_id()

	var file_name: String = design["design_id"] as String
	var path: String = SAVE_DIR + file_name + ".json"

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "Cannot write to %s" % path
	file.store_string(JSON.stringify(design, "\t"))
	file.close()
	return ""


## Load a design by its design_id. Returns empty dict on failure.
static func load_design(design_id: String) -> Dictionary:
	var path: String = SAVE_DIR + design_id + ".json"
	if not FileAccess.file_exists(path):
		push_error("ShipSaveLoad: file not found — %s" % path)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("ShipSaveLoad: cannot open — %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		push_error("ShipSaveLoad: invalid JSON in %s" % path)
		return {}
	return parsed as Dictionary


## Return an Array of all saved design dicts (just cached_stats + name + id for roster display).
static func list_designs() -> Array:
	_ensure_dir()
	var result: Array = []
	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		return result
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			var design_id: String = file_name.trim_suffix(".json")
			var d: Dictionary = load_design(design_id)
			if not d.is_empty():
				result.append({
					"design_id":   d.get("design_id", design_id),
					"name":        d.get("name", "Unnamed"),
					"hull_framework": d.get("hull_framework", ""),
					"cached_stats": d.get("cached_stats", {}),
				})
		file_name = dir.get_next()
	dir.list_dir_end()
	return result


## Delete a saved design by id.
static func delete_design(design_id: String) -> void:
	var path: String = SAVE_DIR + design_id + ".json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
