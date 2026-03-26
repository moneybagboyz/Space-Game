class_name CombatLogPanel
extends Control
## CombatLogPanel — scrolling terminal combat log.
## Scene tree expects a single RichTextLabel child named "Output"
## with BBCode enabled and scroll_following = true.

const MAX_LINES: int = 400

@onready var _output: RichTextLabel = $Output

var _line_count: int = 0


func clear() -> void:
	_output.clear()
	_line_count = 0


## Append an array of plain-text log lines with colour coding.
func append_lines(lines: Array) -> void:
	for line_v: Variant in lines:
		var line: String = line_v as String
		_output.append_text(_colour_line(line) + "\n")
		_line_count += 1
	# Trim old lines to cap memory.
	if _line_count > MAX_LINES:
		_output.clear()
		_line_count = 0


## Colour-code a log line by keyword.
static func _colour_line(line: String) -> String:
	if line.begins_with("═"):
		return "[color=#39FF14][b]%s[/b][/color]" % line
	if line.contains("DESTROYED"):
		return "[color=#FF2200]%s[/color]" % line
	if line.contains("MISS"):
		return "[color=#666666]%s[/color]" % line
	if line.contains("HIT"):
		return "[color=#FFAA00]%s[/color]" % line
	if line.contains("VICTORY") or line.contains("VICTORIOUS"):
		return "[color=#39FF14][b]%s[/b][/color]" % line
	if line.contains("DEFEAT") or line.contains("DESTRUCTION"):
		return "[color=#FF2200][b]%s[/b][/color]" % line
	if line.contains("OUT OF RANGE"):
		return "[color=#444444]%s[/color]" % line
	return "[color=#AAFFAA]%s[/color]" % line

