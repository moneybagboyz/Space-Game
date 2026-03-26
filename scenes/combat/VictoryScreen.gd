extends Control

## VictoryScreen — full-screen post-battle result overlay.
##
## Instantiate dynamically and add to UILayer:
##
##   var vs = preload("res://scenes/combat/VictoryScreen.gd").new()
##   $UILayer.add_child(vs)
##   vs.present(victor, final_state)
##   vs.dismissed.connect(_on_victory_dismissed)
##
## The node removes itself from the tree when dismissed.

signal dismissed(victor: String)

# ── Constants ─────────────────────────────────────────────────────────────────

const FONT_SIZE_TITLE: int = 48
const FONT_SIZE_STAT:  int = 18

const COLOUR_VICTORY := Color(0.0,  1.0,  0.4,  1.0)   # terminal green
const COLOUR_DEFEAT  := Color(1.0,  0.25, 0.25, 1.0)   # blood red
const COLOUR_DRAW    := Color(1.0,  0.85, 0.2,  1.0)   # amber
const COLOUR_DIM     := Color(0.55, 0.55, 0.55, 1.0)
const COLOUR_BG      := Color(0.0,  0.0,  0.0,  0.82)  # semi-transparent overlay

# ── Private state ─────────────────────────────────────────────────────────────

var _victor: String = ""

# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	anchor_left   = 0.0
	anchor_top    = 0.0
	anchor_right  = 1.0
	anchor_bottom = 1.0
	mouse_filter  = Control.MOUSE_FILTER_STOP   # block input to scene below


## Configure and animate the screen.
## `state` = CombatSimulator.get_state() dict.
func present(victor: String, state: Dictionary) -> void:
	_victor = victor
	_build_ui(victor, state)
	_animate_in()
	# Optionally play a sound.
	if has_node("/root/SoundManager"):
		var sm: Node = get_node("/root/SoundManager")
		if victor == "player":
			sm.call("play", "battle_victory")
		else:
			sm.call("play", "battle_defeat")


# ── UI construction ───────────────────────────────────────────────────────────

func _build_ui(victor: String, state: Dictionary) -> void:
	# Full-screen dark overlay.
	var bg: ColorRect = ColorRect.new()
	bg.color          = COLOUR_BG
	bg.anchor_right   = 1.0
	bg.anchor_bottom  = 1.0
	add_child(bg)

	# Vertical container centred on screen.
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.anchor_left        = 0.3
	vbox.anchor_right       = 0.7
	vbox.anchor_top         = 0.15
	vbox.anchor_bottom      = 0.92
	vbox.add_theme_constant_override("separation", 12)
	add_child(vbox)

	# ── Title ──────────────────────────────────────────────────────────────
	var title_label: Label = Label.new()
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", FONT_SIZE_TITLE)
	match victor:
		"player":
			title_label.text = "VICTORY"
			title_label.add_theme_color_override("font_color", COLOUR_VICTORY)
		"enemy":
			title_label.text = "DEFEAT"
			title_label.add_theme_color_override("font_color", COLOUR_DEFEAT)
		_:
			title_label.text = "DRAW"
			title_label.add_theme_color_override("font_color", COLOUR_DRAW)
	vbox.add_child(title_label)

	# Separator line.
	vbox.add_child(_make_separator())

	# ── Battle stats ───────────────────────────────────────────────────────
	var stats_label: RichTextLabel = RichTextLabel.new()
	stats_label.bbcode_enabled = true
	stats_label.fit_content    = true
	stats_label.add_theme_font_size_override("normal_font_size", FONT_SIZE_STAT)
	stats_label.text = _build_stats_text(state)
	vbox.add_child(stats_label)

	vbox.add_child(_make_separator())

	# ── Continue button ────────────────────────────────────────────────────
	var btn: Button = Button.new()
	btn.text               = "[ CONTINUE ]"
	btn.flat               = true
	btn.add_theme_font_size_override("font_size", 22)
	var btn_col: Color = COLOUR_VICTORY if victor == "player" else COLOUR_DEFEAT
	if victor != "player" and victor != "enemy":
		btn_col = COLOUR_DRAW
	btn.add_theme_color_override("font_color", btn_col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.pressed.connect(_on_continue_pressed)
	vbox.add_child(btn)


func _build_stats_text(state: Dictionary) -> String:
	var ships: Dictionary = state.get("ships", {}) as Dictionary
	var turn:  int        = int(state.get("turn", 0))

	var p_total: int = 0; var p_lost: int = 0
	var e_total: int = 0; var e_lost: int = 0

	for v: Variant in ships.values():
		var ship: Dictionary = v as Dictionary
		if ship.get("side", "") == "player":
			p_total += 1
			if bool(ship.get("is_destroyed", false)):
				p_lost += 1
		else:
			e_total += 1
			if bool(ship.get("is_destroyed", false)):
				e_lost += 1

	var p_surv: int = p_total - p_lost
	var e_surv: int = e_total - e_lost

	var sb: Array[String] = []
	sb.append("[color=#888888]TURNS ELAPSED    [/color][color=#ffffff]%d[/color]" % turn)
	sb.append("")
	sb.append("[color=#888888]PLAYER FLEET[/color]")
	sb.append("  Ships lost    : [color=#ff6464]%d / %d[/color]" % [p_lost,  p_total])
	sb.append("  Ships surviving: [color=#66ff99]%d[/color]" % p_surv)
	sb.append("")
	sb.append("[color=#888888]ENEMY FLEET[/color]")
	sb.append("  Ships lost    : [color=#66ff99]%d / %d[/color]" % [e_lost,  e_total])
	sb.append("  Ships surviving: [color=#ff6464]%d[/color]" % e_surv)

	return "\n".join(sb)


func _make_separator() -> HSeparator:
	var sep := HSeparator.new()
	sep.add_theme_color_override("separation_color", COLOUR_DIM)
	return sep


# ── Animation ─────────────────────────────────────────────────────────────────

func _animate_in() -> void:
	modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.6).set_ease(Tween.EASE_OUT)


func _on_continue_pressed() -> void:
	var tw: Tween = create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func() -> void:
		dismissed.emit(_victor)
		queue_free()
	)
