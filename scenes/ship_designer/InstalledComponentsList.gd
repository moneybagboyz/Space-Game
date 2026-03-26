class_name InstalledComponentsList
extends Control
## InstalledComponentsList — Aurora-style table of every installed component.
## Scene tree expects:
##   VBoxContainer/
##     HeaderBar        HBoxContainer (static column headers)
##     ItemList         ItemList      (one row per installed component)
##     BottomBar        HBoxContainer
##       ZoneOption     OptionButton  (zone to assign to when adding)
##       RemoveBtn      Button
##
## Usage:
##   Call refresh(design) whenever the design changes.
##   Connect component_remove_requested(zone, instance_id) to remove a component.

signal component_remove_requested(zone: String, instance_id: String)

const ZONES: Array[String] = ["bow", "core", "stern"]

@onready var _list: ItemList       = $VBoxContainer/ItemList
@onready var _zone_option: OptionButton = $VBoxContainer/BottomBar/ZoneOption
@onready var _remove_btn: Button   = $VBoxContainer/BottomBar/RemoveBtn

# Parallel array to ItemList rows — stores {zone, instance_id} per row.
var _row_meta: Array[Dictionary] = []


func _ready() -> void:
	for z: String in ZONES:
		_zone_option.add_item(z.to_upper())
	_remove_btn.pressed.connect(_on_remove_pressed)
	_list.item_selected.connect(func(_i: int) -> void: _remove_btn.disabled = false)
	_remove_btn.disabled = true


## Rebuild the list from the working design dict.
func refresh(design: Dictionary) -> void:
	_list.clear()
	_row_meta.clear()
	_remove_btn.disabled = true

	var comps: Array = design.get("components", []) as Array
	for entry_v: Variant in comps:
		var entry: Dictionary = entry_v as Dictionary
		var cid: String      = entry.get("component_id", "") as String
		var zone: String     = entry.get("zone", "core") as String
		var iid: String      = entry.get("instance_id", "") as String
		var comp: Dictionary = ComponentLibrary.get_component(cid) as Dictionary

		var cname: String   = comp.get("name", cid) as String
		var size_v: Variant = comp.get("size_tons", comp.get("base_size_tons", null))
		var size_s: String  = ("%st" % str(size_v)) if size_v != null else "?"
		var cost_v: Variant = comp.get("cost_credits", null)
		var cost_s: String  = ("%s¢" % _fmt_num(float(cost_v))) if cost_v != null else ""
		var pwr_v: Variant  = comp.get("power_draw_ep", null)
		var pwr_s: String   = ("-%sEP" % str(pwr_v)) if pwr_v != null else ""

		var label: String = "%-10s  %-28s  %-6s  %-8s  %s" % [
			zone.to_upper().left(10),
			cname.left(28),
			size_s,
			pwr_s,
			cost_s,
		]
		var idx: int = _list.add_item(label)
		_list.set_item_tooltip(idx, _build_tooltip(cid, comp))
		_row_meta.append({"zone": zone, "instance_id": iid})


## Return the currently selected zone name from the zone picker.
func selected_zone() -> String:
	var idx: int = _zone_option.selected
	return ZONES[idx] if idx >= 0 else "core"


# ── Private ───────────────────────────────────────────────────────────────────

func _on_remove_pressed() -> void:
	var sel: int = _list.get_selected_items()[0] if not _list.get_selected_items().is_empty() else -1
	if sel < 0 or sel >= _row_meta.size():
		return
	var meta: Dictionary = _row_meta[sel]
	component_remove_requested.emit(
		meta.get("zone", "core") as String,
		meta.get("instance_id", "") as String,
	)


func _build_tooltip(cid: String, comp: Dictionary) -> String:
	var lines: Array[String] = ["ID: %s" % cid]
	for key_v: Variant in comp.keys():
		var key: String = key_v as String
		if key in ["name", "category", "id"]:
			continue
		lines.append("%s: %s" % [key, str(comp[key])])
	return "\n".join(lines)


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
