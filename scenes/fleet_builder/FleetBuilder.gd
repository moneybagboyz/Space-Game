class_name FleetBuilder
extends Control
## FleetBuilder — Fleet data model + roster UI.
## Manages a list of ship slots (references to saved design IDs + quantity),
## a credit budget, and fleet-level metadata.
## Save path: user://fleets/<fleet_id>.json
##
## Expected scene tree:
##   VBoxContainer/
##     TopBar/                    HBoxContainer
##       FleetNameField           LineEdit
##       BudgetLabel              Label  ("BUDGET:")
##       BudgetValue              Label  (e.g. "320,000 / 500,000 ¢")
##     ShipList                   ItemList  (multi-select off)
##     DesignPickerPanel/         Control  (hidden by default)
##       DesignList               ItemList  (all saved ship designs)
##       PickerCloseBtn           Button
##     BottomBar/                 HBoxContainer
##       AddShipBtn               Button
##       RemoveBtn                Button
##       AIFillBtn                Button
##       SaveBtn                  Button
##       LoadBtn                  Button
##       StartCombatBtn           Button

const SAVE_DIR: String = "user://fleets/"

# ── Fleet data structure ──────────────────────────────────────────────────────
# {
#   "fleet_id":    String,
#   "name":        String,
#   "budget":      float,
#   "ships":       Array of { "design_id": String, "count": int, "role": String }
#   "cached_cost": float,
# }

var _fleet: Dictionary = {}
var _budget_limit: float = 0.0

signal fleet_changed()

# ── UI node refs ──────────────────────────────────────────────────────────────
@onready var _name_field: LineEdit       = $VBoxContainer/TopBar/FleetNameField
@onready var _budget_value: Label        = $VBoxContainer/TopBar/BudgetValue
@onready var _ship_list: ItemList        = $VBoxContainer/ShipList
@onready var _picker_panel: Control      = $VBoxContainer/DesignPickerPanel
@onready var _design_list: ItemList      = $VBoxContainer/DesignPickerPanel/DesignList
@onready var _picker_close: Button       = $VBoxContainer/DesignPickerPanel/PickerCloseBtn
@onready var _add_btn: Button            = $VBoxContainer/BottomBar/AddShipBtn
@onready var _remove_btn: Button         = $VBoxContainer/BottomBar/RemoveBtn
@onready var _ai_fill_btn: Button        = $VBoxContainer/BottomBar/AIFillBtn
@onready var _save_btn: Button           = $VBoxContainer/BottomBar/SaveBtn
@onready var _load_btn: Button           = $VBoxContainer/BottomBar/LoadBtn
@onready var _combat_btn: Button         = $VBoxContainer/BottomBar/StartCombatBtn
@onready var _back_btn: Button           = $VBoxContainer/BottomBar/BackBtn

# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	_ensure_dir()
	_connect_ui()
	_picker_panel.visible = false
	new_fleet("New Fleet", 500000.0)


# ── Public API ────────────────────────────────────────────────────────────────

## Start a fresh fleet.
func new_fleet(fleet_name: String, budget: float) -> void:
	_fleet = {
		"fleet_id":    "",
		"name":        fleet_name,
		"budget":      budget,
		"ships":       [],
		"cached_cost": 0.0,
	}
	_budget_limit = budget
	_recalc_cost()
	fleet_changed.emit()


## Add a design by ID. Returns false if it would exceed budget.
func add_ship(design_id: String, count: int = 1, role: String = "line") -> bool:
	var design: Dictionary = ShipSaveLoad.load_design(design_id) as Dictionary
	if design.is_empty():
		push_warning("FleetBuilder.add_ship: design not found — %s" % design_id)
		return false

	var unit_cost: float = float(
		(design.get("cached_stats", {}) as Dictionary).get("total_cost_credits", 0.0))
	var added_cost: float = unit_cost * count

	if _budget_limit > 0.0 and _fleet["cached_cost"] + added_cost > _budget_limit:
		return false

	# Check if already in fleet — increment count instead.
	var ships: Array = _fleet["ships"] as Array
	for entry_v: Variant in ships:
		var entry: Dictionary = entry_v as Dictionary
		if entry.get("design_id", "") == design_id:
			entry["count"] = int(entry["count"]) + count
			_recalc_cost()
			fleet_changed.emit()
			return true

	ships.append({"design_id": design_id, "count": count, "role": role})
	_recalc_cost()
	fleet_changed.emit()
	return true


## Remove one or more copies of a design slot. Removes slot if count reaches 0.
func remove_ship(design_id: String, count: int = 1) -> void:
	var ships: Array = _fleet["ships"] as Array
	for i: int in range(ships.size() - 1, -1, -1):
		var entry: Dictionary = ships[i] as Dictionary
		if entry.get("design_id", "") == design_id:
			var new_count: int = int(entry["count"]) - count
			if new_count <= 0:
				ships.remove_at(i)
			else:
				entry["count"] = new_count
			break
	_recalc_cost()
	fleet_changed.emit()


## Reorder ships list: move slot at from_idx to to_idx.
func move_ship(from_idx: int, to_idx: int) -> void:
	var ships: Array = _fleet["ships"] as Array
	if from_idx < 0 or from_idx >= ships.size():
		return
	var entry: Dictionary = ships[from_idx] as Dictionary
	ships.remove_at(from_idx)
	ships.insert(clamp(to_idx, 0, ships.size()), entry)
	fleet_changed.emit()


## Change the role tag on a slot ("line", "screen", "carrier", "support", etc.)
func set_role(design_id: String, role: String) -> void:
	for entry_v: Variant in (_fleet["ships"] as Array):
		var entry: Dictionary = entry_v as Dictionary
		if entry.get("design_id", "") == design_id:
			entry["role"] = role
			fleet_changed.emit()
			return


## Returns the current fleet dict (read-only copy).
func get_fleet() -> Dictionary:
	return _fleet.duplicate(true)


## Returns remaining budget (budget − cached_cost). Negative = over budget.
func budget_remaining() -> float:
	return float(_fleet.get("budget", 0.0)) - float(_fleet.get("cached_cost", 0.0))


## Returns expanded ship list: Array of {design, count, role} with full design dicts.
func get_expanded_ships() -> Array:
	var result: Array = []
	for entry_v: Variant in (_fleet.get("ships", []) as Array):
		var entry: Dictionary = entry_v as Dictionary
		var design: Dictionary = ShipSaveLoad.load_design(
			entry.get("design_id", "") as String) as Dictionary
		if design.is_empty():
			continue
		result.append({
			"design": design,
			"count":  entry.get("count", 1),
			"role":   entry.get("role", "line"),
		})
	return result


# ── Save / Load ───────────────────────────────────────────────────────────────

## Save fleet to disk. Assigns fleet_id if not set. Returns fleet_id.
func save_fleet() -> String:
	if (_fleet.get("fleet_id", "") as String).is_empty():
		_fleet["fleet_id"] = "fleet_%d_%d" % [
			Time.get_unix_time_from_system(),
			randi() % 9999
		]
	var path: String = SAVE_DIR + _fleet["fleet_id"] + ".json"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("FleetBuilder.save_fleet: cannot open %s" % path)
		return ""
	file.store_string(JSON.stringify(_fleet, "\t"))
	file.close()
	return _fleet["fleet_id"] as String


## Load a fleet from disk by id. Returns true on success.
func load_fleet(fleet_id: String) -> bool:
	var path: String = SAVE_DIR + fleet_id + ".json"
	if not FileAccess.file_exists(path):
		return false
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return false
	_fleet = parsed as Dictionary
	_budget_limit = float(_fleet.get("budget", 0.0))
	_recalc_cost()
	fleet_changed.emit()
	return true


## Returns Array of {fleet_id, name, ship_count, cached_cost} for all saved fleets.
static func list_fleets() -> Array:
	var result: Array = []
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return result
	var dir: DirAccess = DirAccess.open(SAVE_DIR)
	if dir == null:
		return result
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if fname.ends_with(".json"):
			var path: String = SAVE_DIR + fname
			var file: FileAccess = FileAccess.open(path, FileAccess.READ)
			if file != null:
				var parsed: Variant = JSON.parse_string(file.get_as_text())
				file.close()
				if parsed is Dictionary:
					var d: Dictionary = parsed as Dictionary
					result.append({
						"fleet_id":   d.get("fleet_id", fname.trim_suffix(".json")),
						"name":       d.get("name", "?"),
						"ship_count": (d.get("ships", []) as Array).size(),
						"cached_cost": d.get("cached_cost", 0.0),
					})
		fname = dir.get_next()
	dir.list_dir_end()
	return result


## Delete a saved fleet by id.
static func delete_fleet(fleet_id: String) -> void:
	var path: String = SAVE_DIR + fleet_id + ".json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


# ── Private ───────────────────────────────────────────────────────────────────

func _ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)


func _recalc_cost() -> void:
	var total: float = 0.0
	for entry_v: Variant in (_fleet.get("ships", []) as Array):
		var entry: Dictionary = entry_v as Dictionary
		var design: Dictionary = ShipSaveLoad.load_design(
			entry.get("design_id", "") as String) as Dictionary
		var unit_cost: float = float(
			(design.get("cached_stats", {}) as Dictionary).get("total_cost_credits", 0.0))
		total += unit_cost * int(entry.get("count", 1))
	_fleet["cached_cost"] = total


# ── UI wiring ─────────────────────────────────────────────────────────────────

func _connect_ui() -> void:
	fleet_changed.connect(_refresh_ui)
	_name_field.text_changed.connect(_on_name_changed)
	_add_btn.pressed.connect(_on_add_pressed)
	_remove_btn.pressed.connect(_on_remove_pressed)
	_ai_fill_btn.pressed.connect(_on_ai_fill_pressed)
	_save_btn.pressed.connect(_on_save_pressed)
	_load_btn.pressed.connect(_on_load_pressed)
	_combat_btn.pressed.connect(_on_combat_pressed)
	_back_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/main/MainMenu.tscn"))
	_picker_close.pressed.connect(func() -> void: _picker_panel.visible = false)
	_design_list.item_activated.connect(_on_design_picked)


# ── UI refresh ────────────────────────────────────────────────────────────────

func _refresh_ui() -> void:
	# Budget bar.
	var cost: float   = float(_fleet.get("cached_cost", 0.0))
	var budget: float = float(_fleet.get("budget", 0.0))
	var remaining: float = budget - cost
	var status: String = "OVER BUDGET" if remaining < 0.0 else "+%s" % _fmt_num(remaining)
	_budget_value.text = "%s / %s ¢  (%s)" % [_fmt_num(cost), _fmt_num(budget), status]
	_budget_value.modulate = Color("#FF2200") if remaining < 0.0 else Color.WHITE

	# Ship roster list.
	_ship_list.clear()
	var ships: Array = _fleet.get("ships", []) as Array
	for entry_v: Variant in ships:
		var entry: Dictionary = entry_v as Dictionary
		var did: String  = entry.get("design_id", "") as String
		var cnt: int     = int(entry.get("count", 1))
		var role: String = entry.get("role", "line") as String
		var design: Dictionary = ShipSaveLoad.load_design(did) as Dictionary
		var dname: String = (design.get("name", did) as String) if not design.is_empty() else did
		var stats: Dictionary = design.get("cached_stats", {}) as Dictionary
		var unit_cost: float = float(stats.get("total_cost_credits", 0.0))
		var label_tag: String = stats.get("auto_label", "?") as String
		var line: String = "%s × %d  [%s]  [%s]  %s ¢" % [
			dname.to_upper(), cnt, label_tag.to_upper(), role.to_upper(), _fmt_num(unit_cost * cnt)
		]
		_ship_list.add_item(line)
		_ship_list.set_item_metadata(_ship_list.item_count - 1, did)

	_remove_btn.disabled = _ship_list.item_count == 0
	_combat_btn.disabled = ships.is_empty()


# ── UI event handlers ─────────────────────────────────────────────────────────

func _on_name_changed(new_name: String) -> void:
	_fleet["name"] = new_name


func _on_add_pressed() -> void:
	_populate_design_picker()
	_picker_panel.visible = true


func _populate_design_picker() -> void:
	_design_list.clear()
	var summaries: Array = ShipSaveLoad.list_designs()
	for s_v: Variant in summaries:
		var s: Dictionary = s_v as Dictionary
		var did: String   = s.get("design_id", "") as String
		var dname: String = s.get("name", did) as String
		var stats: Dictionary = s.get("cached_stats", {}) as Dictionary
		var cost: float   = float(stats.get("total_cost_credits", 0.0))
		var tlabel: String = stats.get("auto_label", "?") as String
		var line: String  = "%s  [%s]  %s ¢" % [
			dname.to_upper(), tlabel.to_upper(), _fmt_num(cost)
		]
		_design_list.add_item(line)
		_design_list.set_item_metadata(_design_list.item_count - 1, did)


func _on_design_picked(index: int) -> void:
	var did: String = _design_list.get_item_metadata(index) as String
	_picker_panel.visible = false
	var ok: bool = add_ship(did)
	if not ok:
		# Over budget — flash button red briefly.
		_add_btn.modulate = Color("#FF2200")
		await get_tree().create_timer(0.8).timeout
		_add_btn.modulate = Color.WHITE


func _on_remove_pressed() -> void:
	var selected: PackedInt32Array = _ship_list.get_selected_items()
	if selected.is_empty():
		return
	var did: String = _ship_list.get_item_metadata(selected[0]) as String
	remove_ship(did, 1)


func _on_ai_fill_pressed() -> void:
	var ai: AIFleetBuilder = AIFleetBuilder.new()
	var remaining: float = budget_remaining()
	if remaining <= 0.0:
		return
	var result: Dictionary = ai.build(remaining, "normal", get_fleet()) as Dictionary
	if result.is_empty():
		return
	for slot_v: Variant in (result.get("ships", []) as Array):
		var slot: Dictionary = slot_v as Dictionary
		add_ship(slot.get("design_id", "") as String,
				 int(slot.get("count", 1)),
				 slot.get("role", "line") as String)


func _on_save_pressed() -> void:
	_fleet["name"] = _name_field.text.strip_edges()
	if (_fleet["name"] as String).is_empty():
		_fleet["name"] = "Unnamed Fleet"
	save_fleet()


func _on_load_pressed() -> void:
	# Simple cycle through saved fleets — a proper picker can replace this later.
	var fleets: Array = list_fleets()
	if fleets.is_empty():
		return
	# Load the most recently modified (last in list).
	var fid: String = (fleets[fleets.size() - 1] as Dictionary).get("fleet_id", "") as String
	if fid.is_empty():
		return
	load_fleet(fid)
	_name_field.text = _fleet.get("name", "") as String


func _on_combat_pressed() -> void:
	GameState.pending_player_fleet = get_fleet()
	get_tree().change_scene_to_file("res://scenes/combat/CombatScene.tscn")


# ── Utility ───────────────────────────────────────────────────────────────────

func _fmt_num(v: float) -> String:
	var s: String = str(int(v))
	var result: String = ""
	var count: int = 0
	for i: int in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			result = "," + result
		result = s[i] + result
		count += 1
	return result
