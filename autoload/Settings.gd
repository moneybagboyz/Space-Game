extends Node
## Settings — autoload singleton.
## Persists player preferences to user://settings.json.

const SAVE_PATH := "user://settings.json"

# ── Defaults ──────────────────────────────────────────────────────────────────
var wego_mode: bool     = true
var font_size: int      = 13
var color_theme: String = "phosphor_green"


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_error("Settings: cannot open %s" % SAVE_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()

	if not (parsed is Dictionary):
		push_error("Settings: invalid JSON in %s" % SAVE_PATH)
		return
	var d: Dictionary = parsed as Dictionary
	if d.has("wego_mode"):
		wego_mode = bool(d["wego_mode"])
	if d.has("font_size"):
		font_size = int(d["font_size"])
	if d.has("color_theme"):
		color_theme = str(d["color_theme"])


func save_settings() -> void:
	var d: Dictionary = {
		"wego_mode":   wego_mode,
		"font_size":   font_size,
		"color_theme": color_theme,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Settings: cannot write %s" % SAVE_PATH)
		return
	file.store_string(JSON.stringify(d, "\t"))
	file.close()
