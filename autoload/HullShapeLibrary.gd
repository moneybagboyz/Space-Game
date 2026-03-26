extends Node
## HullShapeLibrary — autoload singleton.
## Loads hull_shapes.json, provides shape lookup and framework filtering.

var _shapes: Dictionary = {}

# Maps auto-label → preferred hull style id (our simplified ids).
const PRIMARY_STYLE: Dictionary = {
	"Fighter":       "arrow",
	"Corvette":      "cigar",
	"Frigate":       "wedge",
	"Destroyer":     "wedge",
	"Cruiser":       "cruiser_classic",
	"Battlecruiser": "hammer",
	"Battleship":    "flattened_disc",
	"Dreadnought":   "hammer",
}


func _ready() -> void:
	var text: String = FileAccess.get_file_as_string("res://data/hull_shapes.json")
	if text.is_empty():
		push_error("HullShapeLibrary: hull_shapes.json not found")
		return
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_error("HullShapeLibrary: invalid JSON in hull_shapes.json")
		return
	for shape: Variant in ((parsed as Dictionary).get("hull_shapes", []) as Array):
		if shape is Dictionary:
			var s: Dictionary = shape as Dictionary
			_shapes[s.get("id", "")] = s


## Return shape dict by id. Falls back to "cruiser_classic" or first shape if missing.
func get_shape(id: String) -> Dictionary:
	if _shapes.has(id):
		return _shapes[id] as Dictionary
	if _shapes.has("cruiser_classic"):
		return _shapes["cruiser_classic"] as Dictionary
	if not _shapes.is_empty():
		return _shapes.values()[0] as Dictionary
	return {}


## Return all shapes compatible with a given framework id string.
func get_shapes_for_framework(framework: String) -> Array:
	var result: Array = []
	for shape: Variant in _shapes.values():
		if shape is Dictionary:
			var s: Dictionary = shape as Dictionary
			var compat: Array = s.get("compatible_frameworks", []) as Array
			if compat.has(framework):
				result.append(s)
	return result


## Return the default primary hull style id for a given auto-label.
func get_primary_style_for_label(auto_label: String) -> String:
	return PRIMARY_STYLE.get(auto_label, "cruiser_classic") as String


## Suggest a new hull style when the auto-label changes.
## Only switches if the current style is a primary (has class_label set).
## Variant styles (class_label absent/null) are never auto-replaced.
func suggest_style_on_label_change(new_label: String, current_style: String) -> String:
	var current_template: Dictionary = get_shape(current_style)
	if not current_template.has("class_label") or current_template.get("class_label") == null:
		return current_style  # player chose a variant — do not touch
	return get_primary_style_for_label(new_label)

