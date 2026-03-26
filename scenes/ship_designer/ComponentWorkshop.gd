class_name ComponentWorkshop
extends Control
## ComponentWorkshop — custom component designer.
## Three sub-modes: ENGINE, WEAPON, SENSOR.
## Scene tree expects:
##   TabContainer  (tabs: Engine | Weapon | Sensor)
##     Engine/    VBoxContainer with sliders: SizeTons, PowerMod, TechType (OptionButton)
##     Weapon/    VBoxContainer with: WeaponType (OptionButton), dynamic param area, BarrelCount
##     Sensor/    VBoxContainer with sliders: ApertureMod, ResolutionMod, SensitivityMod
##   PreviewLabel  (RichTextLabel) — derived stat preview
##   SaveButton    (Button)
##   NameField     (LineEdit)
## Emits component_saved(component_id) when the player saves.

signal component_saved(component_id: String)

# ── Engine tech bases ─────────────────────────────────────────────────────────
const ENGINE_TECH: Dictionary = {
	"conventional": {"thrust": 120.0, "fuel": 0.8,  "thermal": 18.0},
	"ion":          {"thrust":  85.0, "fuel": 0.25, "thermal": 8.0},
	"mcf":          {"thrust": 220.0, "fuel": 1.8,  "thermal": 45.0},
}

# ── Weapon base stats by type ─────────────────────────────────────────────────
const WEAPON_BASES: Dictionary = {
	"laser":         {"damage": 18.0, "range_km": 180000.0, "recharge_s": 4.0,  "power_draw": 28.0, "thermal": 22.0},
	"particle_beam": {"damage": 24.0, "range_km": 140000.0, "recharge_s": 6.0,  "power_draw": 40.0, "thermal": 35.0},
	"gauss":         {"damage": 32.0, "range_km":  80000.0, "recharge_s": 2.5,  "power_draw":  8.0, "thermal":  5.0},
	"railgun":       {"damage": 55.0, "range_km": 120000.0, "recharge_s": 8.0,  "power_draw": 12.0, "thermal":  8.0},
	"mass_driver":   {"damage": 90.0, "range_km":  60000.0, "recharge_s": 12.0, "power_draw": 18.0, "thermal": 12.0},
	"missile":       {"damage": 45.0, "range_km": 500000.0, "recharge_s": 15.0, "power_draw":  4.0, "thermal":  2.0},
}

# Sensor base stats
const SENSOR_BASE: Dictionary = {
	"active_range_km":  200000.0,
	"passive_range_km": 350000.0,
	"resolution":       1.0,
	"power_draw":       12.0,
	"thermal":          8.0,
}

# ── Node refs ─────────────────────────────────────────────────────────────────
@onready var _tabs: TabContainer       = $TabContainer
@onready var _preview: RichTextLabel   = $PreviewLabel
@onready var _save_btn: Button         = $SaveButton
@onready var _name_field: LineEdit     = $NameField

# Engine tab
@onready var _eng_size: HSlider        = $TabContainer/Engine/VBoxContainer/SizeTons
@onready var _eng_pm: HSlider          = $TabContainer/Engine/VBoxContainer/PowerMod
@onready var _eng_tech: OptionButton   = $TabContainer/Engine/VBoxContainer/TechType

# Weapon tab
@onready var _wpn_type: OptionButton   = $TabContainer/Weapon/VBoxContainer/WeaponType
@onready var _wpn_params: VBoxContainer = $TabContainer/Weapon/VBoxContainer/Params
@onready var _wpn_barrels: SpinBox     = $TabContainer/Weapon/VBoxContainer/BarrelCount

# Sensor tab
@onready var _sen_aperture: HSlider    = $TabContainer/Sensor/VBoxContainer/ApertureMod
@onready var _sen_resolution: HSlider  = $TabContainer/Sensor/VBoxContainer/ResolutionMod
@onready var _sen_sensitivity: HSlider = $TabContainer/Sensor/VBoxContainer/SensitivityMod
@onready var _sen_type: OptionButton   = $TabContainer/Sensor/VBoxContainer/SensorType

# Dynamically created weapon param sliders — rebuilt on type change.
var _wpn_slider_refs: Dictionary = {}   # param_name → HSlider


func _ready() -> void:
	_build_engine_tech_options()
	_build_weapon_type_options()
	_build_sensor_type_options()
	_connect_signals()
	_rebuild_weapon_params()
	_refresh_preview()


# ── Public API ────────────────────────────────────────────────────────────────

## Load an existing custom component for editing.
func load_component(comp: Dictionary) -> void:
	var cat: String = comp.get("category", "") as String
	_name_field.text = comp.get("name", "") as String

	if cat == "engine":
		_tabs.current_tab = 0
		_eng_size.value = float(comp.get("size_tons", 10))
		_eng_pm.value   = float(comp.get("power_modifier", 1.0))
		var tech: String = comp.get("tech_type", "conventional") as String
		_select_option(_eng_tech, tech)

	elif cat.begins_with("weapon"):
		_tabs.current_tab = 1
		var wtype: String = comp.get("weapon_type", "laser") as String
		_select_option(_wpn_type, wtype)
		_rebuild_weapon_params()
		_wpn_barrels.value = int(comp.get("barrel_count", 1))
		# Load slider values that exist.
		for key_v: Variant in _wpn_slider_refs.keys():
			var key: String = key_v as String
			if comp.has(key):
				(_wpn_slider_refs[key] as HSlider).value = float(comp[key])

	elif cat.begins_with("sensor"):
		_tabs.current_tab = 2
		_sen_aperture.value    = float(comp.get("aperture_mod", 1.0))
		_sen_resolution.value  = float(comp.get("resolution_mod", 1.0))
		_sen_sensitivity.value = float(comp.get("sensitivity_mod", 1.0))
		var stype: String = comp.get("sensor_type", "active") as String
		_select_option(_sen_type, stype)

	_refresh_preview()


# ── Signal wiring ─────────────────────────────────────────────────────────────

func _connect_signals() -> void:
	_eng_size.value_changed.connect(_on_any_changed.unbind(1))
	_eng_pm.value_changed.connect(_on_any_changed.unbind(1))
	_eng_tech.item_selected.connect(_on_any_changed.unbind(1))
	_wpn_type.item_selected.connect(_on_weapon_type_changed.unbind(1))
	_wpn_barrels.value_changed.connect(_on_any_changed.unbind(1))
	_sen_aperture.value_changed.connect(_on_any_changed.unbind(1))
	_sen_resolution.value_changed.connect(_on_any_changed.unbind(1))
	_sen_sensitivity.value_changed.connect(_on_any_changed.unbind(1))
	_sen_type.item_selected.connect(_on_any_changed.unbind(1))
	_save_btn.pressed.connect(_on_save_pressed)


func _on_any_changed() -> void:
	_refresh_preview()

func _on_weapon_type_changed() -> void:
	_rebuild_weapon_params()
	_refresh_preview()

func _on_save_pressed() -> void:
	var comp: Dictionary = _build_component()
	if comp.is_empty():
		return
	var comp_name: String = _name_field.text.strip_edges()
	if comp_name.is_empty():
		comp_name = "custom_%d" % Time.get_ticks_msec()
	comp["name"] = comp_name
	comp["id"]   = "custom_" + comp_name.to_lower().replace(" ", "_")
	ComponentLibrary.save_custom_component(comp)
	component_saved.emit(comp["id"] as String)


# ── Build options ─────────────────────────────────────────────────────────────

func _build_engine_tech_options() -> void:
	_eng_tech.clear()
	for k: String in ENGINE_TECH.keys():
		_eng_tech.add_item(k.to_upper())

func _build_weapon_type_options() -> void:
	_wpn_type.clear()
	for k: String in WEAPON_BASES.keys():
		_wpn_type.add_item(k.to_upper().replace("_", " "))

func _build_sensor_type_options() -> void:
	_sen_type.clear()
	_sen_type.add_item("ACTIVE")
	_sen_type.add_item("PASSIVE")


# ── Dynamic weapon param sliders ──────────────────────────────────────────────

const WEAPON_PARAMS: Dictionary = {
	"laser":         [["focal_size_cm", 10, 100, 50], ["recharge_mod", 0.1, 1.0, 1.0], ["range_mod", 0.1, 1.0, 1.0]],
	"particle_beam": [["aperture_cm", 10, 80, 40],    ["recharge_mod", 0.1, 1.0, 1.0]],
	"gauss":         [["caliber_mm", 20, 500, 80],    ["barrel_length_mod", 0.1, 1.0, 1.0], ["rof_mod", 0.1, 1.0, 1.0]],
	"railgun":       [["caliber_mm", 20, 500, 120],   ["barrel_length_mod", 0.1, 1.0, 1.0]],
	"mass_driver":   [["caliber_mm", 50, 500, 200],   ["barrel_length_mod", 0.1, 1.0, 1.0]],
	"missile":       [["size_cm", 9, 24, 12],         ["warhead_strength", 0.5, 3.0, 1.0], ["engine_mod", 0.5, 2.0, 1.0], ["agility_mod", 0.1, 1.0, 0.7], ["ecm_mod", 0.0, 1.0, 0.0]],
}

func _rebuild_weapon_params() -> void:
	# Clear old sliders.
	for ch: Node in _wpn_params.get_children():
		ch.queue_free()
	_wpn_slider_refs.clear()

	var wtype_key: String = _current_weapon_type()
	var param_defs: Array = WEAPON_PARAMS.get(wtype_key, []) as Array

	for def_v: Variant in param_defs:
		var def: Array  = def_v as Array
		var param: String = def[0] as String
		var mn: float   = float(def[1])
		var mx: float   = float(def[2])
		var dv: float   = float(def[3])

		var row: HBoxContainer = HBoxContainer.new()
		var lbl: Label = Label.new()
		lbl.text = param.replace("_", " ").to_upper()
		lbl.custom_minimum_size = Vector2(160, 0)
		var sl: HSlider = HSlider.new()
		sl.min_value = mn; sl.max_value = mx; sl.value = dv
		sl.custom_minimum_size = Vector2(160, 0)
		sl.value_changed.connect(_on_any_changed.unbind(1))
		row.add_child(lbl)
		row.add_child(sl)
		_wpn_params.add_child(row)
		_wpn_slider_refs[param] = sl


# ── Derived stat computation ──────────────────────────────────────────────────

func _build_component() -> Dictionary:
	match _tabs.current_tab:
		0: return _build_engine()
		1: return _build_weapon()
		2: return _build_sensor()
	return {}


func _build_engine() -> Dictionary:
	var eng_tons: float  = _eng_size.value
	var pm: float    = _eng_pm.value
	var tech_key: String = _eng_tech.get_item_text(_eng_tech.selected).to_lower()
	var base: Dictionary = ENGINE_TECH.get(tech_key, ENGINE_TECH["conventional"]) as Dictionary

	return {
		"category":       "engine",
		"tech_type":      tech_key,
		"size_tons":      eng_tons,
		"power_modifier": pm,
		"engine_power":   base["thrust"] * eng_tons * pm,
		"fuel_consumption": base["fuel"] * eng_tons * pow(pm, 2.5),
		"thermal":        base["thermal"] * eng_tons * pm,
		"power_draw":     0.0,
		"crew_req":       max(1, int(eng_tons / 40.0)),
		"cost_credits":   int(eng_tons * pm * 800.0),
	}


func _build_weapon() -> Dictionary:
	var wtype: String = _current_weapon_type()
	var base: Dictionary = WEAPON_BASES.get(wtype, {}) as Dictionary
	var barrels: int = int(_wpn_barrels.value)
	var comp: Dictionary = {
		"category":    "weapon_" + ("kinetic" if wtype in ["gauss","railgun","mass_driver"] else ("missile" if wtype == "missile" else "energy")),
		"weapon_type": wtype,
		"barrel_count": barrels,
		"power_draw":  base.get("power_draw", 0.0) * barrels,
		"thermal":     base.get("thermal", 0.0) * barrels,
		"crew_req":    barrels,
	}

	# Copy dynamic param slider values into the component dict.
	for key_v: Variant in _wpn_slider_refs.keys():
		var key: String = key_v as String
		comp[key] = (_wpn_slider_refs[key] as HSlider).value

	# Derive final stats from params.
	var dmg: float   = base.get("damage", 0.0)
	var rng: float   = base.get("range_km", 0.0)
	var rech: float  = base.get("recharge_s", 0.0)

	match wtype:
		"laser":
			var fs: float = float(comp.get("focal_size_cm", 50.0))
			var rm: float = float(comp.get("recharge_mod", 1.0))
			var rgm: float = float(comp.get("range_mod", 1.0))
			comp["damage_per_shot"]    = dmg * (fs / 50.0) * barrels
			comp["range_km"]           = rng * rgm
			comp["recharge_s"]         = rech / rm
			comp["cost_credits"]       = int(fs * rm * rgm * 600.0 * barrels)
		"particle_beam":
			var ap: float = float(comp.get("aperture_cm", 40.0))
			var rm: float = float(comp.get("recharge_mod", 1.0))
			comp["damage_per_shot"]    = dmg * (ap / 40.0) * barrels
			comp["range_km"]           = rng
			comp["recharge_s"]         = rech / rm
			comp["cost_credits"]       = int(ap * rm * 800.0 * barrels)
		"gauss", "railgun", "mass_driver":
			var cal: float = float(comp.get("caliber_mm", 80.0))
			var blm: float = float(comp.get("barrel_length_mod", 1.0))
			var rof: float = float(comp.get("rof_mod", 1.0)) if wtype == "gauss" else 1.0
			comp["damage_per_shot"]    = dmg * (cal / 80.0) * barrels
			comp["range_km"]           = rng * blm
			comp["recharge_s"]         = rech / rof
			comp["caliber_mm"]         = cal
			comp["cost_credits"]       = int(cal * blm * 400.0 * barrels)
		"missile":
			var ws: float  = float(comp.get("warhead_strength", 1.0))
			var em: float  = float(comp.get("engine_mod", 1.0))
			var agm: float = float(comp.get("agility_mod", 0.7))
			var ecm: float = float(comp.get("ecm_mod", 0.0))
			comp["damage_per_shot"]    = dmg * ws
			comp["range_km"]           = rng * em
			comp["agility"]            = agm
			comp["ecm_strength"]       = ecm
			comp["cost_credits"]       = int(ws * em * agm * 1200.0 * barrels)
	return comp


func _build_sensor() -> Dictionary:
	var ap: float  = _sen_aperture.value
	var res: float = _sen_resolution.value
	var sen: float = _sen_sensitivity.value
	var stype: String = _sen_type.get_item_text(_sen_type.selected).to_lower()
	var is_active: bool = stype == "active"

	return {
		"category":       "sensor_" + stype,
		"sensor_type":    stype,
		"aperture_mod":   ap,
		"resolution_mod": res,
		"sensitivity_mod": sen,
		"active_range_km":  SENSOR_BASE["active_range_km"]  * ap * res if is_active else 0.0,
		"passive_range_km": SENSOR_BASE["passive_range_km"] * ap * sen if not is_active else 0.0,
		"power_draw":     SENSOR_BASE["power_draw"] * ap if is_active else 0.5,
		"thermal":        SENSOR_BASE["thermal"]    * ap if is_active else 0.1,
		"crew_req":       1,
		"cost_credits":   int(ap * res * sen * 2400.0),
	}


# ── Preview ───────────────────────────────────────────────────────────────────

func _refresh_preview() -> void:
	var comp: Dictionary = _build_component()
	if comp.is_empty():
		_preview.clear()
		return
	var lines: Array[String] = ["[color=#39FF14][b]DERIVED STATS[/b][/color]"]
	var skip: Array[String] = ["category", "weapon_type", "sensor_type", "tech_type", "id", "name"]
	for k_v: Variant in comp.keys():
		var k: String = k_v as String
		if k in skip:
			continue
		lines.append("[color=#AAFFAA]%s[/color]  %s" % [k.replace("_", " ").to_upper().rpad(22), str(comp[k])])
	_preview.clear()
	_preview.append_text("\n".join(lines))


# ── Utility ───────────────────────────────────────────────────────────────────

func _current_weapon_type() -> String:
	if _wpn_type.item_count == 0:
		return "laser"
	return _wpn_type.get_item_text(_wpn_type.selected).to_lower().replace(" ", "_")

func _select_option(opt: OptionButton, value: String) -> void:
	for i: int in range(opt.item_count):
		if opt.get_item_text(i).to_lower().replace(" ", "_") == value.to_lower().replace(" ", "_"):
			opt.select(i)
			return

