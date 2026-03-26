class_name TerminalPanel
extends Control
## TerminalPanel — phosphor-green terminal UI base control.
## Usage: add lines via add_line(text, color_prefix).
## Emits line_clicked(index) when a line is clicked.
## Color prefixes: "ok" "warn" "crit" "grey" "box"

signal line_clicked(index: int)

# ── Palette ──────────────────────────────────────────────────────────────────
const COLOR_OK   := Color(0.20, 1.00, 0.40)   # phosphor green
const COLOR_WARN := Color(1.00, 0.85, 0.15)   # amber
const COLOR_CRIT := Color(1.00, 0.25, 0.20)   # red alert
const COLOR_GREY := Color(0.55, 0.65, 0.55)   # dim
const COLOR_BOX  := Color(0.15, 0.65, 0.30)   # border / decorative
const COLOR_BG   := Color(0.04, 0.07, 0.04)   # near-black background

# ── Layout constants ──────────────────────────────────────────────────────────
const PADDING_X  := 10
const PADDING_Y  := 8
const LINE_H     := 18          # pixels per text line
const BORDER_W   := 1

# ── State ─────────────────────────────────────────────────────────────────────
var _lines: Array[Dictionary] = []     # { "text": String, "color": Color }
var _scroll_offset: int = 0            # lines scrolled up from bottom
var _title: String = ""
var _font: Font = null
var _font_size: int = 13


func _ready() -> void:
	_font = ThemeDB.fallback_font
	clip_contents = true
	set_process_input(true)


# ── Public API ────────────────────────────────────────────────────────────────

## Add a line to the terminal. prefix maps to a color constant.
func add_line(text: String, prefix: String = "ok") -> void:
	_lines.append({"text": text, "color": _get_color(prefix)})
	# Auto-scroll to bottom when new content arrives
	_scroll_offset = 0
	queue_redraw()


## Clear all lines.
func clear() -> void:
	_lines.clear()
	_scroll_offset = 0
	queue_redraw()


## Set the title shown in the top border bar.
func set_title(title: String) -> void:
	_title = title
	queue_redraw()


# ── Drawing ───────────────────────────────────────────────────────────────────

func _draw() -> void:
	var rect := get_rect()
	var w := rect.size.x
	var h := rect.size.y

	# Background fill
	draw_rect(Rect2(0, 0, w, h), COLOR_BG)

	# Outer border
	_draw_border(0, 0, w, h)

	# Title bar
	var title_h := LINE_H + PADDING_Y
	draw_rect(Rect2(BORDER_W, BORDER_W, w - BORDER_W * 2, title_h), COLOR_BOX * Color(1, 1, 1, 0.18))
	_draw_border(BORDER_W, BORDER_W, w - BORDER_W * 2, title_h)

	if _title.length() > 0:
		var title_str := " [ %s ] " % _title.to_upper()
		draw_string(
			_font,
			Vector2(PADDING_X, BORDER_W + title_h * 0.72),
			title_str,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			_font_size,
			COLOR_BOX
		)

	# Content area
	var content_y_start := title_h + BORDER_W + PADDING_Y
	var content_h := h - content_y_start - PADDING_Y
	var visible_lines := int(content_h / LINE_H)

	var total := _lines.size()
	# Clamp scroll
	_scroll_offset = clampi(_scroll_offset, 0, max(0, total - visible_lines))

	var start_index: int = maxi(0, total - visible_lines - _scroll_offset)
	var end_index: int   = mini(total, start_index + visible_lines)

	for i in range(start_index, end_index):
		var line_dict: Dictionary = _lines[i]
		var y: float = content_y_start + (i - start_index) * LINE_H + LINE_H * 0.72
		draw_string(
			_font,
			Vector2(PADDING_X, y),
			line_dict["text"] as String,
			HORIZONTAL_ALIGNMENT_LEFT,
			int(w - PADDING_X * 2),
			_font_size,
			line_dict["color"] as Color
		)

	# Scroll indicator  (right edge)
	if total > visible_lines:
		var bar_h: float     = content_h
		var thumb_frac: float = float(visible_lines) / float(total)
		var thumb_h: float   = maxf(12.0, bar_h * thumb_frac)
		var scroll_frac: float = float(_scroll_offset) / float(maxi(1, total - visible_lines))
		var thumb_y: float   = content_y_start + (bar_h - thumb_h) * (1.0 - scroll_frac)
		draw_rect(
			Rect2(w - 5, thumb_y, 3, thumb_h),
			COLOR_BOX
		)


func _draw_border(x: float, y: float, w: float, h: float) -> void:
	draw_rect(Rect2(x, y, w, BORDER_W),         COLOR_BOX)
	draw_rect(Rect2(x, y + h, w, BORDER_W),     COLOR_BOX)
	draw_rect(Rect2(x, y, BORDER_W, h),         COLOR_BOX)
	draw_rect(Rect2(x + w, y, BORDER_W, h + BORDER_W), COLOR_BOX)


# ── Input ─────────────────────────────────────────────────────────────────────

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			match mb.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					_scroll_offset = mini(_scroll_offset + 2, max(0, _lines.size() - 1))
					queue_redraw()
				MOUSE_BUTTON_WHEEL_DOWN:
					_scroll_offset = maxi(_scroll_offset - 2, 0)
					queue_redraw()
				MOUSE_BUTTON_LEFT:
					_handle_click(mb.position)

	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed:
			match ke.keycode:
				KEY_PAGEUP:
					_scroll_offset = mini(_scroll_offset + 10, max(0, _lines.size() - 1))
					queue_redraw()
				KEY_PAGEDOWN:
					_scroll_offset = maxi(_scroll_offset - 10, 0)
					queue_redraw()


func _handle_click(pos: Vector2) -> void:
	var title_h := LINE_H + PADDING_Y
	var content_y_start := title_h + BORDER_W + PADDING_Y
	if pos.y < content_y_start:
		return

	var visible_lines := int((size.y - content_y_start - PADDING_Y) / LINE_H)
	var row := int((pos.y - content_y_start) / LINE_H)
	var total := _lines.size()
	var start_index: int = maxi(0, total - visible_lines - _scroll_offset)
	var clicked_index: int = start_index + row

	if clicked_index >= 0 and clicked_index < total:
		line_clicked.emit(clicked_index)


# ── Helpers ───────────────────────────────────────────────────────────────────

func _get_color(prefix: String) -> Color:
	match prefix:
		"ok":   return COLOR_OK
		"warn": return COLOR_WARN
		"crit": return COLOR_CRIT
		"grey": return COLOR_GREY
		"box":  return COLOR_BOX
		_:      return COLOR_OK
