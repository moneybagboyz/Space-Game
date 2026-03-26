class_name ComponentLibraryPanel
extends Control
## ComponentLibraryPanel — scrollable component browser.
## Scene tree expects:
##   VBoxContainer/SearchBar  (LineEdit)
##   VBoxContainer/CategoryFilter  (OptionButton)
##   VBoxContainer/ScrollContainer/ItemList  (ItemList)
## Emits component_selected(component_id) on double-click or Enter.

signal component_selected(component_id: String)

# Categories shown in the filter dropdown (order matters).
const CATEGORIES: Array[String] = [
	"all",
	"engines", "reactors", "fuel_storage",
	"weapons_beam", "weapons_kinetic", "weapons_missiles", "weapons_spinal",
	"weapons_fighter", "weapons_mass_drivers", "mine_layers",
	"kinetic_magazines",
	"sensors", "fire_controls", "ecm_eccm",
	"shields",
	"crew_quarters", "bridge_cic", "marines",
	"damage_control", "medical", "spare_parts_storage",
	"hangars", "boarding_pod_bays",
	"capacitor_banks", "jump_drives", "meson_foci",
	"ciws", "laser_pd", "decoy_launchers",
	"escape_pods", "mine_storage",
	"tractor_beams", "maintenance", "cryogenics",
	"custom",
]

@onready var _search_bar: LineEdit    = $VBoxContainer/SearchBar
@onready var _cat_filter: OptionButton = $VBoxContainer/CategoryFilter
@onready var _item_list: ItemList     = $VBoxContainer/ScrollContainer/ItemList

# Internal: id list parallel to _item_list rows.
var _ids: Array[String] = []
# Current active framework filter ("" = all frameworks).
var _framework_filter: String = ""


func _ready() -> void:
	_build_category_filter()
	_search_bar.text_changed.connect(_on_filter_changed)
	_cat_filter.item_selected.connect(_on_filter_changed.unbind(1).bind(""))
	_item_list.item_activated.connect(_on_item_activated)
	refresh()


## Call when the player selects a hull framework so irrelevant components hide.
func set_framework(framework_id: String) -> void:
	_framework_filter = framework_id
	refresh()


## Rebuild the list from ComponentLibrary data.
func refresh() -> void:
	_item_list.clear()
	_ids.clear()

	var search: String  = _search_bar.text.to_lower().strip_edges()
	var cat_idx: int    = _cat_filter.selected
	var selected_cat: String = CATEGORIES[cat_idx] if cat_idx >= 0 else "all"

	# Gather all component ids from the library.
	var all_ids: Array = ComponentLibrary.get_all_ids()
	# Group by category for sorted display.
	var grouped: Dictionary = {}
	for cat: String in CATEGORIES:
		grouped[cat] = []

	for cid_v: Variant in all_ids:
		var cid: String = cid_v as String
		var comp: Dictionary = ComponentLibrary.get_component(cid) as Dictionary
		var cat: String = comp.get("category", "custom") as String

		# Framework filter.
		if not _framework_filter.is_empty():
			var compat: Array = comp.get("compatible_frameworks", []) as Array
			if not compat.is_empty() and not compat.has(_framework_filter):
				continue

		# Category filter.
		if selected_cat != "all" and cat != selected_cat:
			continue

		# Search filter.
		var name_str: String = (comp.get("name", cid) as String).to_lower()
		if not search.is_empty() and not name_str.contains(search) and not cid.contains(search):
			continue

		var bucket: String = cat if grouped.has(cat) else "custom"
		(grouped[bucket] as Array).append(cid)

	# Populate ItemList with header rows and component rows.
	for cat: String in CATEGORIES:
		var items: Array = grouped[cat] as Array
		if items.is_empty():
			continue

		# Section header (non-selectable).
		var header_idx: int = _item_list.add_item("── %s ──" % cat.to_upper().replace("_", " "))
		_item_list.set_item_selectable(header_idx, false)
		_item_list.set_item_custom_fg_color(header_idx, Color("#39FF14"))
		_ids.append("")   # placeholder so indices stay parallel

		for cid: String in items:
			var comp: Dictionary = ComponentLibrary.get_component(cid) as Dictionary
			var label: String    = _format_row(cid, comp)
			var row_idx: int     = _item_list.add_item(label)
			_item_list.set_item_tooltip(row_idx, _build_tooltip(cid, comp))
			_ids.append(cid)


# ── Private helpers ───────────────────────────────────────────────────────────

func _build_category_filter() -> void:
	_cat_filter.clear()
	for cat: String in CATEGORIES:
		_cat_filter.add_item(cat.to_upper().replace("_", " "))
	_cat_filter.select(0)


func _format_row(cid: String, comp: Dictionary) -> String:
	var name_str: String = comp.get("name", cid) as String
	var comp_size: Variant = comp.get("size_tons", comp.get("base_size_tons", null))
	var cost: Variant    = comp.get("cost_credits", null)
	var line: String     = name_str
	if comp_size != null:
		line += "  [%st]" % str(comp_size)
	if cost != null:
		line += "  %s¢" % str(cost)
	return line


func _build_tooltip(cid: String, comp: Dictionary) -> String:
	var lines: Array[String] = []
	lines.append("ID: %s" % cid)
	for key_v: Variant in comp.keys():
		var key: String = key_v as String
		if key in ["name", "category", "id"]:
			continue
		lines.append("%s: %s" % [key, str(comp[key])])
	return "\n".join(lines)


func _on_filter_changed(_arg: Variant = null) -> void:
	refresh()


func _on_item_activated(index: int) -> void:
	if index < 0 or index >= _ids.size():
		return
	var cid: String = _ids[index]
	if cid.is_empty():
		return
	component_selected.emit(cid)
