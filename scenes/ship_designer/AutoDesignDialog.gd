class_name AutoDesignDialog
extends PanelContainer
## AutoDesignDialog — player-set target selector for auto-design.
## Built entirely in code; no .tscn required.
## Usage: add as a child of ShipDesigner, call open(framework_id) to show.

signal generate_requested(targets: Dictionary, budget: int)

# ── Per-framework default targets ────────────────────────────────────────────
var FRAMEWORK_DEFAULTS: Dictionary = {
	"fighter":      { "main_guns": 2,  "secondary_guns": 0,  "missile_tubes": 0, "extra_engines": 0, "armor_bow": 2,  "armor_stern": 1,  "armor_core": 1 },
	"corvette":     { "main_guns": 2,  "secondary_guns": 2,  "missile_tubes": 0, "extra_engines": 1, "armor_bow": 3,  "armor_stern": 2,  "armor_core": 2 },
	"frigate":      { "main_guns": 4,  "secondary_guns": 4,  "missile_tubes": 0, "extra_engines": 1, "armor_bow": 4,  "armor_stern": 3,  "armor_core": 2 },
	"destroyer":    { "main_guns": 4,  "secondary_guns": 6,  "missile_tubes": 0, "extra_engines": 2, "armor_bow": 6,  "armor_stern": 4,  "armor_core": 3 },
	"cruiser":      { "main_guns": 6,  "secondary_guns": 8,  "missile_tubes": 0, "extra_engines": 3, "armor_bow": 8,  "armor_stern": 6,  "armor_core": 4 },
	"battlecruiser":{ "main_guns": 8,  "secondary_guns": 10, "missile_tubes": 0, "extra_engines": 3, "armor_bow": 10, "armor_stern": 7,  "armor_core": 5 },
	"battleship":   { "main_guns": 10, "secondary_guns": 12, "missile_tubes": 0, "extra_engines": 2, "armor_bow": 14, "armor_stern": 10, "armor_core": 7 },
	"dreadnought":  { "main_guns": 12, "secondary_guns": 14, "missile_tubes": 0, "extra_engines": 2, "armor_bow": 18, "armor_stern": 12, "armor_core": 9 },
}

# ── Widget refs ───────────────────────────────────────────────────────────────
var _opt_main_type:      OptionButton
var _spin_main_guns:     SpinBox
var _spin_secondary:     SpinBox
var _spin_missiles:      SpinBox
var _spin_extra_engines: SpinBox
var _spin_armor_bow:     SpinBox
var _spin_armor_stern:   SpinBox
var _spin_armor_core:    SpinBox
var _cb_fill_armor:      CheckBox
var _cb_ciws:            CheckBox
var _cb_shields:         CheckBox
var _cb_ecm:             CheckBox
var _cb_eccm:            CheckBox
var _cb_hangar:          CheckBox
var _cb_decoys:          CheckBox
var _cb_capacitor:       CheckBox
var _cb_passive_sensor:  CheckBox
var _budget_spin:        SpinBox


func _ready() -> void:
	_build_ui()
	hide()


func _build_ui() -> void:
	custom_minimum_size = Vector2(480, 0)
	set_anchors_preset(Control.PRESET_CENTER)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top",    12)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.add_theme_constant_override("margin_left",   16)
	margin.add_theme_constant_override("margin_right",  16)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	_add_header(vbox, "AUTO-DESIGN")
	vbox.add_child(HSeparator.new())

	# ── Weapon Systems ──────────────────────────────────────────────────────
	_add_section_label(vbox, "WEAPON SYSTEMS")

	var type_row := HBoxContainer.new()
	vbox.add_child(type_row)
	_add_row_label(type_row, "Main type:")
	_opt_main_type = OptionButton.new()
	_opt_main_type.add_item("BEAM",    0)
	_opt_main_type.add_item("MISSILE", 1)
	_opt_main_type.selected = 0
	_opt_main_type.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	type_row.add_child(_opt_main_type)

	_spin_main_guns     = _add_spin_row(vbox, "Main battery:",   0, 30, 1)
	_spin_secondary     = _add_spin_row(vbox, "Secondary:",      0, 30, 1)
	_spin_missiles      = _add_spin_row(vbox, "Missile tubes:",  0, 30, 1)

	vbox.add_child(HSeparator.new())

	# ── Propulsion ──────────────────────────────────────────────────────────
	_add_section_label(vbox, "PROPULSION")
	_spin_extra_engines = _add_spin_row(vbox, "Extra engines:", 0, 12, 1)

	vbox.add_child(HSeparator.new())

	# ── Armor ───────────────────────────────────────────────────────────────
	_add_section_label(vbox, "ARMOR")
	_spin_armor_bow   = _add_spin_row(vbox, "Bow layers:",   0, 40, 1)
	_spin_armor_stern = _add_spin_row(vbox, "Stern layers:", 0, 40, 1)
	_spin_armor_core  = _add_spin_row(vbox, "Core layers:",  0, 40, 1)

	_cb_fill_armor = CheckBox.new()
	_cb_fill_armor.text = "Fill remaining tonnage → armor"
	_cb_fill_armor.button_pressed = true
	vbox.add_child(_cb_fill_armor)

	vbox.add_child(HSeparator.new())

	# ── Electronics & Extras ────────────────────────────────────────────────
	_add_section_label(vbox, "ELECTRONICS & EXTRAS")

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 2)
	vbox.add_child(grid)

	_cb_ciws           = _add_cb(grid, "CIWS")
	_cb_shields        = _add_cb(grid, "SHIELDS")
	_cb_ecm            = _add_cb(grid, "ECM")
	_cb_eccm           = _add_cb(grid, "ECCM")
	_cb_hangar         = _add_cb(grid, "HANGAR")
	_cb_decoys         = _add_cb(grid, "DECOYS")
	_cb_capacitor      = _add_cb(grid, "CAPACITOR")
	_cb_passive_sensor = _add_cb(grid, "PASSIVE SENSOR")

	vbox.add_child(HSeparator.new())

	# ── Budget ──────────────────────────────────────────────────────────────
	var budget_row := HBoxContainer.new()
	budget_row.add_theme_constant_override("separation", 8)
	vbox.add_child(budget_row)
	_add_row_label(budget_row, "BUDGET CAP (0 = unlimited):")
	_budget_spin = SpinBox.new()
	_budget_spin.min_value              = 0
	_budget_spin.max_value              = 10_000_000
	_budget_spin.step                   = 10000
	_budget_spin.value                  = 0
	_budget_spin.custom_minimum_size    = Vector2(130, 0)
	budget_row.add_child(_budget_spin)

	vbox.add_child(HSeparator.new())

	# ── Buttons ─────────────────────────────────────────────────────────────
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	vbox.add_child(btn_row)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_child(spacer)

	var gen_btn := Button.new()
	gen_btn.text = "[ GENERATE ]"
	gen_btn.pressed.connect(_on_generate_pressed)
	btn_row.add_child(gen_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "[ CANCEL ]"
	cancel_btn.pressed.connect(func() -> void: hide())
	btn_row.add_child(cancel_btn)


# ── UI helpers ────────────────────────────────────────────────────────────────

func _add_header(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", Color(0.224, 1.0, 0.082))
	parent.add_child(lbl)


func _add_section_label(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", Color(0.224, 1.0, 0.082))
	parent.add_child(lbl)


func _add_row_label(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", Color(0.224, 1.0, 0.082))
	parent.add_child(lbl)


func _add_spin_row(parent: Control, label: String, min_v: float, max_v: float, step: float) -> SpinBox:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	_add_row_label(row, label)
	var spin := SpinBox.new()
	spin.min_value           = min_v
	spin.max_value           = max_v
	spin.step                = step
	spin.custom_minimum_size = Vector2(100, 0)
	row.add_child(spin)
	return spin


func _add_cb(parent: Control, text: String) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = text
	parent.add_child(cb)
	return cb


# ── Public API ────────────────────────────────────────────────────────────────

## Show the dialog with sensible default targets for the given hull framework.
func open(framework_id: String) -> void:
	var d: Dictionary = FRAMEWORK_DEFAULTS.get(framework_id,
		{ "main_guns": 4, "secondary_guns": 4, "missile_tubes": 0, "extra_engines": 2,
		  "armor_bow": 6, "armor_stern": 4, "armor_core": 3 }) as Dictionary

	_spin_main_guns.value     = int(d.get("main_guns",     4))
	_spin_secondary.value     = int(d.get("secondary_guns", 4))
	_spin_missiles.value      = int(d.get("missile_tubes",  0))
	_spin_extra_engines.value = int(d.get("extra_engines",  2))
	_spin_armor_bow.value     = int(d.get("armor_bow",      6))
	_spin_armor_stern.value   = int(d.get("armor_stern",    4))
	_spin_armor_core.value    = int(d.get("armor_core",     3))

	_opt_main_type.selected = 0  # BEAM
	_cb_fill_armor.button_pressed = true
	for cb: CheckBox in [_cb_ciws, _cb_shields, _cb_ecm, _cb_eccm,
						 _cb_hangar, _cb_decoys, _cb_capacitor, _cb_passive_sensor]:
		cb.button_pressed = false
	show()


# ── Handlers ─────────────────────────────────────────────────────────────────

func _on_generate_pressed() -> void:
	var targets: Dictionary = {
		"main_type":            "missile" if _opt_main_type.selected == 1 else "beam",
		"main_guns":            int(_spin_main_guns.value),
		"secondary_guns":       int(_spin_secondary.value),
		"missile_tubes":        int(_spin_missiles.value),
		"extra_engines":        int(_spin_extra_engines.value),
		"armor_bow":            int(_spin_armor_bow.value),
		"armor_stern":          int(_spin_armor_stern.value),
		"armor_core":           int(_spin_armor_core.value),
		"armor_material":       "auto",
		"fill_remaining_armor": _cb_fill_armor.button_pressed,
		"ciws":                 _cb_ciws.button_pressed,
		"shields":              _cb_shields.button_pressed,
		"ecm":                  _cb_ecm.button_pressed,
		"eccm":                 _cb_eccm.button_pressed,
		"hangar":               _cb_hangar.button_pressed,
		"decoys":               _cb_decoys.button_pressed,
		"capacitor":            _cb_capacitor.button_pressed,
		"passive_sensor":       _cb_passive_sensor.button_pressed,
	}
	hide()
	generate_requested.emit(targets, int(_budget_spin.value))
