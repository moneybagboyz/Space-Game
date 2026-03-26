class_name ArmorStrip
extends Control
## ArmorStrip — per-zone armor stack manager.
##
## Design data format:
##   design["armor_zones"] = {
##     "bow": [{"comp_id": "armor_thalite", "layers": 5}, ...],
##     ...
##   }
##
## Usage:
##   Call set_zones(zones: Array) when the hull framework changes.
##   Call refresh(armor_zones: Dictionary) to load an existing design.
##   Connect armor_changed(armor_zones: Dictionary) to receive updates.

signal armor_changed(armor_zones: Dictionary)

const GREEN := Color("#39FF14")
const DIM   := Color("#4A5568")
const AMBER := Color("#FFB000")

@onready var _vbox: VBoxContainer = $VBoxContainer

var _zones: Array[String] = ["bow", "core", "stern"]
var _armor_ids: Array[String] = []

var _zone_option: OptionButton
var _mat_option:  OptionButton
var _layer_spin:  SpinBox
var _stack_list:  VBoxContainer

# Current stack: { zone: [{comp_id, layers}, ...] }
var _stack: Dictionary = {}


func _ready() -> void:
	for comp_v: Variant in ComponentLibrary.get_category("armor"):
		var comp: Dictionary = comp_v as Dictionary
		_armor_ids.append(comp.get("id", "") as String)
	_build_ui()
	_rebuild_stack_list()


## Called by ShipDesigner when the hull framework changes.
func set_zones(zones: Array) -> void:
	_zones.clear()
	for z: Variant in zones:
		_zones.append(z as String)
	_rebuild_zone_option()
	_rebuild_stack_list()


## Load armor_zones from an existing design.
func refresh(armor_zones: Dictionary) -> void:
	_stack = {}
	for zone: String in _zones:
		var raw: Variant = armor_zones.get(zone, [])
		_stack[zone] = (raw as Array).duplicate(true) if raw is Array else []
	_rebuild_stack_list()


## Return the current armor_zones dict (deep copy).
func get_armor_zones() -> Dictionary:
	return _stack.duplicate(true)


# ── UI construction ───────────────────────────────────────────────────────────

func _build_ui() -> void:
	var title: Label = Label.new()
	title.text = "ARMOR STACK"
	title.add_theme_color_override("font_color", GREEN)
	_vbox.add_child(title)

	# ── Add row ──────────────────────────────────────────────────────────────
	var add_row: HBoxContainer = HBoxContainer.new()
	_vbox.add_child(add_row)

	var zone_lbl: Label = Label.new()
	zone_lbl.text = "Zone:"
	zone_lbl.add_theme_color_override("font_color", DIM)
	add_row.add_child(zone_lbl)

	_zone_option = OptionButton.new()
	_zone_option.custom_minimum_size = Vector2(110, 0)
	add_row.add_child(_zone_option)
	_rebuild_zone_option()

	var mat_lbl: Label = Label.new()
	mat_lbl.text = "  Mat:"
	mat_lbl.add_theme_color_override("font_color", DIM)
	add_row.add_child(mat_lbl)

	_mat_option = OptionButton.new()
	_mat_option.custom_minimum_size = Vector2(190, 0)
	for cid: String in _armor_ids:
		var comp: Dictionary = ComponentLibrary.get_component(cid)
		_mat_option.add_item(comp.get("name", cid) as String)
		_mat_option.set_item_metadata(_mat_option.item_count - 1, cid)
	add_row.add_child(_mat_option)

	var ly_lbl: Label = Label.new()
	ly_lbl.text = "  ×"
	ly_lbl.add_theme_color_override("font_color", DIM)
	add_row.add_child(ly_lbl)

	_layer_spin = SpinBox.new()
	_layer_spin.min_value = 1
	_layer_spin.max_value = 50
	_layer_spin.step = 1
	_layer_spin.value = 1
	_layer_spin.custom_minimum_size = Vector2(70, 0)
	add_row.add_child(_layer_spin)

	var add_btn: Button = Button.new()
	add_btn.text = "[+ ADD]"
	add_btn.pressed.connect(_on_add_pressed)
	add_row.add_child(add_btn)

	# ── Stack header ─────────────────────────────────────────────────────────
	var header: HBoxContainer = HBoxContainer.new()
	_vbox.add_child(header)
	for h: String in ["ZONE", "DEPTH", "MATERIAL", "LAYERS", "TONS"]:
		var hl: Label = Label.new()
		hl.text = h
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hl.add_theme_color_override("font_color", DIM)
		header.add_child(hl)
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(108, 0)   # ×  ↑  ↓
	header.add_child(gap)

	# ── Scrollable stack list ─────────────────────────────────────────────────
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 80)
	_vbox.add_child(scroll)

	_stack_list = VBoxContainer.new()
	_stack_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_stack_list)


func _rebuild_zone_option() -> void:
	if _zone_option == null:
		return
	_zone_option.clear()
	for z: String in _zones:
		_zone_option.add_item(z.to_upper())
		_zone_option.set_item_metadata(_zone_option.item_count - 1, z)


func _rebuild_stack_list() -> void:
	if _stack_list == null:
		return
	for child: Node in _stack_list.get_children():
		child.queue_free()

	for zone: String in _zones:
		var entries: Array = _stack.get(zone, []) as Array
		for i: int in range(entries.size()):
			var entry: Dictionary = entries[i] as Dictionary
			var comp_id: String = entry.get("comp_id", "") as String
			var layers: int = int(entry.get("layers", 1))
			var comp: Dictionary = ComponentLibrary.get_component(comp_id)
			var tons_per: float = float(comp.get("size_tons_per_layer", 1.0))

			var row: HBoxContainer = HBoxContainer.new()
			_stack_list.add_child(row)

			var zone_lbl: Label = Label.new()
			zone_lbl.text = zone.to_upper()
			zone_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			zone_lbl.add_theme_color_override("font_color", GREEN)
			row.add_child(zone_lbl)

			# Depth tag — tells the player which face this layer is on.
			var depth_tag: String
			if entries.size() == 1:
				depth_tag = "ONLY"
			elif i == 0:
				depth_tag = "OUTER"
			elif i == entries.size() - 1:
				depth_tag = "INNER"
			else:
				depth_tag = "  %d  " % (i + 1)
			var depth_lbl: Label = Label.new()
			depth_lbl.text = depth_tag
			depth_lbl.custom_minimum_size = Vector2(52, 0)
			depth_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			depth_lbl.add_theme_color_override("font_color",
				Color("#00FFFF") if i == 0 else Color("#4A5568"))
			row.add_child(depth_lbl)

			var name_lbl: Label = Label.new()
			name_lbl.text = comp.get("name", comp_id) as String
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.add_theme_color_override("font_color", AMBER)
			row.add_child(name_lbl)

			var layers_lbl: Label = Label.new()
			layers_lbl.text = "×%d" % layers
			layers_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(layers_lbl)

			var tons_lbl: Label = Label.new()
			tons_lbl.text = "%.1ft" % (tons_per * layers)
			tons_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(tons_lbl)

			var rm_btn: Button = Button.new()
			rm_btn.text = "[×]"
			rm_btn.custom_minimum_size = Vector2(36, 0)
			rm_btn.pressed.connect(_on_remove_pressed.bind(zone, i))
			row.add_child(rm_btn)

			var up_btn: Button = Button.new()
			up_btn.text = "[↑]"
			up_btn.custom_minimum_size = Vector2(36, 0)
			up_btn.disabled = (i == 0)
			up_btn.pressed.connect(_on_move_pressed.bind(zone, i, -1))
			row.add_child(up_btn)

			var dn_btn: Button = Button.new()
			dn_btn.text = "[↓]"
			dn_btn.custom_minimum_size = Vector2(36, 0)
			dn_btn.disabled = (i == entries.size() - 1)
			dn_btn.pressed.connect(_on_move_pressed.bind(zone, i, 1))
			row.add_child(dn_btn)


# ── Event handlers ────────────────────────────────────────────────────────────

func _on_add_pressed() -> void:
	var zone_idx: int = _zone_option.selected
	if zone_idx < 0:
		return
	var zone: String = _zone_option.get_item_metadata(zone_idx) as String
	var mat_idx: int = _mat_option.selected
	if mat_idx < 0:
		return
	var comp_id: String = _mat_option.get_item_metadata(mat_idx) as String
	var layers: int = int(_layer_spin.value)

	if not _stack.has(zone):
		_stack[zone] = []
	# Merge with an existing same-material entry if present.
	var merged: bool = false
	for entry_v: Variant in (_stack[zone] as Array):
		var entry: Dictionary = entry_v as Dictionary
		if entry.get("comp_id", "") == comp_id:
			entry["layers"] = int(entry["layers"]) + layers
			merged = true
			break
	if not merged:
		(_stack[zone] as Array).append({"comp_id": comp_id, "layers": layers})

	_rebuild_stack_list()
	armor_changed.emit(get_armor_zones())


func _on_remove_pressed(zone: String, index: int) -> void:
	if not _stack.has(zone):
		return
	var entries: Array = _stack[zone] as Array
	if index < entries.size():
		entries.remove_at(index)
	_rebuild_stack_list()
	armor_changed.emit(get_armor_zones())


func _on_move_pressed(zone: String, index: int, direction: int) -> void:
	if not _stack.has(zone):
		return
	var entries: Array = _stack[zone] as Array
	var new_idx: int = index + direction
	if new_idx < 0 or new_idx >= entries.size():
		return
	var tmp: Variant = entries[index]
	entries[index] = entries[new_idx]
	entries[new_idx] = tmp
	_rebuild_stack_list()
	armor_changed.emit(get_armor_zones())
