extends Node
## ComponentLibrary — autoload singleton
## Loads all component JSON files at startup.
## Provides get_component(id), get_category(category), all_components().

const DATA_PATHS: Array[String] = [
	"res://data/components/engines.json",
	"res://data/components/reactors.json",
	"res://data/components/armor.json",
	"res://data/components/shields.json",
	"res://data/components/weapons_beam.json",
	"res://data/components/weapons_kinetic.json",
	"res://data/components/weapons_missiles.json",
	"res://data/components/weapons_spinal.json",
	"res://data/components/weapons_fighter.json",
	"res://data/components/weapons_mass_drivers.json",
	"res://data/components/fire_controls.json",
	"res://data/components/sensors.json",
	"res://data/components/fuel_storage.json",
	"res://data/components/crew_quarters.json",
	"res://data/components/damage_control.json",
	"res://data/components/ciws.json",
	"res://data/components/laser_pd.json",
	"res://data/components/ecm_eccm.json",
	"res://data/components/hangars.json",
	"res://data/components/marines.json",
	"res://data/components/medical.json",
	"res://data/components/tractor_beams.json",
	"res://data/components/maintenance.json",
	"res://data/components/cryogenics.json",
	"res://data/components/jump_drives.json",
	"res://data/components/meson_foci.json",
	"res://data/components/kinetic_magazines.json",
	"res://data/components/capacitor_banks.json",
	"res://data/components/bridge_cic.json",
	"res://data/components/boarding_pod_bays.json",
	"res://data/components/spare_parts_storage.json",
	"res://data/components/escape_pods.json",
	"res://data/components/mine_layers.json",
	"res://data/components/mine_storage.json",
	"res://data/components/decoy_launchers.json",
]

const CUSTOM_COMPONENTS_PATH: String = "user://custom_components.json"

# Master lookup: id -> component dict
var _by_id: Dictionary = {}
# Category lookup: category_string -> Array[Dictionary]
var _by_category: Dictionary = {}


func _ready() -> void:
	for path in DATA_PATHS:
		_load_file(path)
	_load_custom()


func _load_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("ComponentLibrary: cannot open %s" % path)
		return
	var text := file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_error("ComponentLibrary: invalid JSON in %s" % path)
		return

	var data: Dictionary = parsed as Dictionary
	var category: String = data.get("category", "")
	var entries: Array = data.get("components", [])

	for comp: Variant in entries:
		if not (comp is Dictionary):
			continue
		var c: Dictionary = comp as Dictionary
		var id: String = c.get("id", "")
		if id.is_empty():
			push_warning("ComponentLibrary: entry with no id in %s" % path)
			continue
		if not c.has("category"):
			c["category"] = category
		_by_id[id] = c
		if not _by_category.has(category):
			_by_category[category] = []
		(_by_category[category] as Array).append(c)


func _load_custom() -> void:
	if not FileAccess.file_exists(CUSTOM_COMPONENTS_PATH):
		return
	var file := FileAccess.open(CUSTOM_COMPONENTS_PATH, FileAccess.READ)
	if file == null:
		push_error("ComponentLibrary: cannot open custom components file")
		return
	var text := file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Array):
		push_error("ComponentLibrary: custom_components.json must be a JSON array")
		return

	for comp: Variant in (parsed as Array):
		if not (comp is Dictionary):
			continue
		var c: Dictionary = comp as Dictionary
		var id: String = c.get("id", "")
		if id.is_empty():
			continue
		var category: String = c.get("category", "custom")
		c["is_custom"] = true
		_by_id[id] = c
		if not _by_category.has(category):
			_by_category[category] = []
		(_by_category[category] as Array).append(c)


## Reload custom components from disk (call after player saves a new custom component).
func reload_custom() -> void:
	# Remove existing custom entries from both indexes
	var custom_ids: Array[String] = []
	for id: String in _by_id.keys():
		if (_by_id[id] as Dictionary).get("is_custom", false):
			custom_ids.append(id)
	for id: String in custom_ids:
		var cat: String = (_by_id[id] as Dictionary).get("category", "custom")
		_by_id.erase(id)
		if _by_category.has(cat):
			var arr: Array = _by_category[cat] as Array
			for i: int in range(arr.size() - 1, -1, -1):
				var entry: Dictionary = arr[i] as Dictionary
				if entry.get("id", "") == id:
					arr.remove_at(i)
	_load_custom()


## Return a single component dict by id, or an empty dict if not found.
func get_component(id: String) -> Dictionary:
	return _by_id.get(id, {}) as Dictionary


## Return all components in a category as an Array. Empty array if unknown category.
func get_category(category: String) -> Array:
	return _by_category.get(category, []) as Array


## Return all loaded components as a flat Array.
func all_components() -> Array:
	return _by_id.values()


## Return all component IDs as an Array[String].
func get_all_ids() -> Array:
	return _by_id.keys()


## Persist a custom component dict to disk and hot-reload the custom index.
## The component must have a non-empty "id" field.
func save_custom_component(comp: Dictionary) -> void:
	var id: String = comp.get("id", "") as String
	if id.is_empty():
		push_error("ComponentLibrary.save_custom_component: component has no id")
		return

	# Load existing custom list.
	var existing: Array = []
	if FileAccess.file_exists(CUSTOM_COMPONENTS_PATH):
		var f := FileAccess.open(CUSTOM_COMPONENTS_PATH, FileAccess.READ)
		if f:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Array:
				existing = parsed as Array

	# Replace or append.
	var replaced := false
	for i: int in range(existing.size()):
		if (existing[i] as Dictionary).get("id", "") == id:
			existing[i] = comp
			replaced = true
			break
	if not replaced:
		existing.append(comp)

	# Write back.
	var file := FileAccess.open(CUSTOM_COMPONENTS_PATH, FileAccess.WRITE)
	if file == null:
		push_error("ComponentLibrary: cannot write custom components file")
		return
	file.store_string(JSON.stringify(existing, "\t"))
	file.close()
	reload_custom()
