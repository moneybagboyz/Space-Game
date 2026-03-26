class_name ShipDesigner
extends Control
## ShipDesigner — single-screen ship design workspace (Aurora/RTW style).
##
## Expected scene tree (all @onready paths must match ShipDesigner.tscn):
##   TopBar/
##     FrameworkOption     OptionButton
##     NameField           LineEdit
##     StyleOption         OptionButton
##     WorkshopToggle      Button
##     SaveBtn             Button
##     BackBtn             Button
##   MainSplit/            HSplitContainer
##     LeftColumn/         VBoxContainer
##       ComponentLibraryPanel
##       DetailLabel       RichTextLabel
##     RightSplit/         HSplitContainer
##       CenterColumn/     VBoxContainer
##         InstalledComponentsList
##         ArmorStrip
##       RightColumn/      VSplitContainer
##         HullDiagramView
##         StatsReadoutPanel
##   WorkshopPanel         ComponentWorkshop (full-screen overlay, hidden)

signal design_saved(design_id: String)

# ── Node refs ─────────────────────────────────────────────────────────────────
@onready var _framework_option: OptionButton         = $TopBar/FrameworkOption
@onready var _name_field: LineEdit                   = $TopBar/NameField
@onready var _style_option: OptionButton             = $TopBar/StyleOption
@onready var _workshop_toggle: Button                = $TopBar/WorkshopToggle
@onready var _save_btn: Button                       = $TopBar/SaveBtn
@onready var _back_btn: Button                       = $TopBar/BackBtn

@onready var _comp_library: ComponentLibraryPanel    = $MainSplit/LeftColumn/ComponentLibraryPanel
@onready var _detail_label: RichTextLabel            = $MainSplit/LeftColumn/DetailLabel

@onready var _installed_list: InstalledComponentsList = $MainSplit/RightSplit/CenterColumn/InstalledComponentsList
@onready var _armor_strip: ArmorStrip                = $MainSplit/RightSplit/CenterColumn/ArmorStrip

@onready var _hull_view: HullDiagramView             = $MainSplit/RightSplit/RightColumn/HullDiagramView
@onready var _stats_panel: StatsReadoutPanel         = $MainSplit/RightSplit/RightColumn/StatsReadoutPanel

@onready var _workshop_panel: ComponentWorkshop      = $WorkshopPanel
@onready var _auto_btn: Button                       = $TopBar/AutoBtn

# ── State ─────────────────────────────────────────────────────────────────────
var _design: Dictionary = {}
var _refit_mode: bool   = false
var _auto_dlg: AutoDesignDialog


# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	_auto_dlg = AutoDesignDialog.new()
	add_child(_auto_dlg)
	_build_framework_option()
	_connect_signals()
	_new_design()


## Open an existing design for refit.
func open_refit(design_id: String) -> void:
	var loaded: Dictionary = ShipSaveLoad.load_design(design_id) as Dictionary
	if loaded.is_empty():
		push_warning("ShipDesigner.open_refit: design not found — %s" % design_id)
		return
	_design = loaded
	_refit_mode = true
	# Populate UI from loaded design.
	_name_field.text = _design.get("name", "") as String
	_select_framework_option(_design.get("hull_framework", "") as String)
	_armor_strip.refresh(_design.get("armor_zones", {}) as Dictionary)
	_refresh_design()


# ── Internal init ─────────────────────────────────────────────────────────────

func _new_design() -> void:
	_design = {
		"design_id":      "",
		"name":           "",
		"hull_framework": "",
		"hull_style":     "",
		"base_tonnage":   0.0,
		"components":     [],
		"armor_zones":    {},
		"power_priority": [],
		"cached_stats":   {},
	}
	_refit_mode = false
	_name_field.text = ""
	_framework_option.selected = -1
	_style_option.clear()
	_armor_strip.refresh({})
	_installed_list.refresh(_design)
	_hull_view.update_design(_design)
	_stats_panel.update_stats({})


func _build_framework_option() -> void:
	_framework_option.clear()
	var frameworks: Array = HullFrameworkLibrary.all_frameworks()
	for fw_v: Variant in frameworks:
		var fw: Dictionary = fw_v as Dictionary
		_framework_option.add_item(
			"%s" % (fw.get("name", "?") as String).to_upper()
		)
		_framework_option.set_item_metadata(
			_framework_option.item_count - 1,
			fw.get("id", "") as String
		)


func _connect_signals() -> void:
	_back_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main/MainMenu.tscn"))
	_save_btn.pressed.connect(_on_save_pressed)
	_workshop_toggle.pressed.connect(_on_workshop_toggle)

	_auto_btn.pressed.connect(_on_auto_pressed)
	_auto_dlg.generate_requested.connect(_on_auto_generate)

	_framework_option.item_selected.connect(_on_framework_selected)
	_style_option.item_selected.connect(_on_style_selected)
	_name_field.text_changed.connect(func(t: String) -> void: _design["name"] = t)

	_comp_library.component_selected.connect(_on_component_selected)
	_installed_list.component_remove_requested.connect(_on_remove_requested)
	_armor_strip.armor_changed.connect(_on_armor_changed)
	_workshop_panel.component_saved.connect(_on_workshop_saved)


# ── Framework & style ─────────────────────────────────────────────────────────

func _on_framework_selected(index: int) -> void:
	var fw_id: String = _framework_option.get_item_metadata(index) as String
	_design["hull_framework"] = fw_id

	var fw: Dictionary = HullFrameworkLibrary.get_framework(fw_id) as Dictionary
	var min_t: float = float(fw.get("min_tonnage", 100))
	var max_t: float = float(fw.get("max_tonnage", 10000))
	_design["base_tonnage"] = (min_t + max_t) * 0.5

	var zones: Array = fw.get("zones", ["bow", "core", "stern"]) as Array
	_armor_strip.set_zones(zones)
	_comp_library.set_framework(fw_id)
	_populate_style_option(fw_id)
	_refresh_design()


func _populate_style_option(fw_id: String) -> void:
	_style_option.clear()
	var shapes: Array = HullShapeLibrary.get_shapes_for_framework(fw_id)
	for shape_v: Variant in shapes:
		var shape: Dictionary = shape_v as Dictionary
		var sid: String = shape.get("id", "") as String
		_style_option.add_item(sid.replace("_", " ").to_upper())
		_style_option.set_item_metadata(_style_option.item_count - 1, sid)
	# Auto-select first style.
	if _style_option.item_count > 0:
		_style_option.selected = 0
		_design["hull_style"] = _style_option.get_item_metadata(0) as String


func _on_style_selected(index: int) -> void:
	_design["hull_style"] = _style_option.get_item_metadata(index) as String
	_refresh_design()


func _select_framework_option(fw_id: String) -> void:
	for i: int in range(_framework_option.item_count):
		if _framework_option.get_item_metadata(i) as String == fw_id:
			_framework_option.selected = i
			_on_framework_selected(i)
			return


# ── Component management ──────────────────────────────────────────────────────

func _on_component_selected(comp_id: String) -> void:
	# Show detail in left panel.
	var comp: Dictionary = ComponentLibrary.get_component(comp_id) as Dictionary
	_detail_label.clear()
	_detail_label.append_text(_build_detail_text(comp_id, comp))

	# Add to the zone currently selected in InstalledComponentsList.
	var zone: String = _installed_list.selected_zone()
	var entry: Dictionary = {
		"component_id":    comp_id,
		"instance_id":     "%s_%d" % [comp_id, Time.get_ticks_msec()],
		"zone":            zone,
		"size_multiplier": 1.0,
		"mount_type":      comp.get("default_mount_type", "") as String,
	}
	(_design["components"] as Array).append(entry)
	_refresh_design()


func _on_remove_requested(zone: String, instance_id: String) -> void:
	var comps: Array = _design.get("components", []) as Array
	for i: int in range(comps.size() - 1, -1, -1):
		var e: Dictionary = comps[i] as Dictionary
		if e.get("instance_id", "") == instance_id and e.get("zone", "") == zone:
			comps.remove_at(i)
			break
	_refresh_design()


func _on_armor_changed(armor_zones: Dictionary) -> void:
	_design["armor_zones"] = armor_zones
	_refresh_design()


# ── Auto-design ──────────────────────────────────────────────────────────────

func _on_auto_pressed() -> void:
	var fw_id: String = _design.get("hull_framework", "") as String
	if fw_id.is_empty():
		return  # No framework selected yet.
	_auto_dlg.open(fw_id)


func _on_auto_generate(targets: Dictionary, budget: int) -> void:
	var fw_id: String = _design.get("hull_framework", "") as String
	if fw_id.is_empty():
		return
	var generated: Dictionary = AutoDesigner.generate(fw_id, targets, budget)
	if generated.is_empty():
		return
	# Replace components and armor; preserve current name if the player already set one.
	_design["components"]  = generated.get("components", [])
	_design["armor_zones"] = generated.get("armor_zones", {})
	var current_name: String = _name_field.text.strip_edges()
	if current_name.is_empty():
		_design["name"] = generated.get("name", "") as String
		_name_field.text = _design["name"] as String
	_armor_strip.refresh(_design.get("armor_zones", {}) as Dictionary)
	_refresh_design()
	_detail_label.clear()
	_detail_label.append_text(
		"[color=#39FF14][b]AUTO-DESIGN RESULT[/b][/color]\n%s" % AutoDesigner.generate_summary(_design)
	)


# ── Workshop ──────────────────────────────────────────────────────────────────

func _on_workshop_toggle() -> void:
	_workshop_panel.visible = not _workshop_panel.visible


func _on_workshop_saved(_comp_id: String) -> void:
	_comp_library.refresh()
	_workshop_panel.visible = false


# ── Save ──────────────────────────────────────────────────────────────────────

func _on_save_pressed() -> void:
	_design["name"] = _name_field.text.strip_edges()
	if (_design["name"] as String).is_empty():
		_design["name"] = "Unnamed Ship"

	var err: String = ShipSaveLoad.save_design(_design)
	if not err.is_empty():
		push_error("ShipDesigner: save failed — %s" % err)
		return

	design_saved.emit(_design.get("design_id", "") as String)
	if not _refit_mode:
		_new_design()


# ── Refresh ───────────────────────────────────────────────────────────────────

func _refresh_design() -> void:
	var stats: Dictionary = ShipStats.compute(_design) as Dictionary
	_design["cached_stats"] = stats

	var msgs: Array = ShipValidator.validate(_design, stats)
	_hull_view.update_design(_design)
	_stats_panel.update_stats(stats, msgs)
	_installed_list.refresh(_design)


# ── Detail text helper ────────────────────────────────────────────────────────

func _build_detail_text(cid: String, comp: Dictionary) -> String:
	var lines: Array[String] = []
	lines.append("[color=#39FF14][b]%s[/b][/color]" % (comp.get("name", cid) as String).to_upper())
	lines.append("[color=#39FF14]%s[/color]" % "─".repeat(36))
	for key_v: Variant in comp.keys():
		var key: String = key_v as String
		if key in ["name", "id"]:
			continue
		lines.append("[color=#AAFFAA]%s:[/color]  %s" % [key.replace("_", " ").to_upper(), str(comp[key])])
	return "\n".join(lines)
