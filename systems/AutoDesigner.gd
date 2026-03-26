class_name AutoDesigner
extends RefCounted
## AutoDesigner — player-target-driven ship design generator.
##
## The player sets explicit targets (gun counts, armor layers, boolean extras)
## and the designer fills to those targets in phase order, then fills any
## remaining tonnage with armor.
##
## Phase order:
##   1  Place MANDATORY systems (bridge, CIC, sensor, FC, engine, reactor).
##   2  Fill MAIN BATTERY — targets.main_guns × best beam (or missile tubes).
##   3  Fill SECONDARY BATTERY — targets.secondary_guns × secondary beam.
##   4  Place EXTRAS — boolean flags (CIWS, shields, ECM …).
##   5  Fill PROPULSION — targets.extra_engines additional engines.
##   6  Place LOGISTICS (DCS, spare parts, fuel, escape pods, crew).
##   7  Balance POWER — add reactors until surplus ≥ 0.
##   7b Re-check CREW after reactor additions.
##   8  Place ARMOR — explicit layer counts from targets.
##   9  Fill remaining tonnage with armor (if targets.fill_remaining_armor).
##  10  Budget trim — strip non-critical components until total cost ≤ cap.


# == Public API ================================================================

## Generate a complete ship design.
##
## targets — Dictionary with player-set design targets:
##   main_guns:            int    — main battery weapon count
##   secondary_guns:       int    — secondary battery weapon count
##   missile_tubes:        int    — missile launch tube count (used when main_type = "missile")
##   extra_engines:        int    — engines beyond the mandatory first
##   armor_bow:            int    — bow armor layers
##   armor_stern:          int    — stern armor layers
##   armor_core:           int    — core armor layers
##   main_type:            String — "beam" | "missile"
##   armor_material:       String — "auto" | specific comp_id
##   ciws:                 bool
##   shields:              bool
##   ecm:                  bool
##   eccm:                 bool
##   hangar:               bool
##   decoys:               bool
##   capacitor:            bool
##   passive_sensor:       bool
##   fill_remaining_armor: bool   — fill leftover tonnage → bow armor
##
## budget      — credit cap (0 = unlimited).
## tl_override — when > 0, bypasses the hull-class TL gate.
static func generate(framework_id: String, targets: Dictionary, budget: int, tl_override: int = -1) -> Dictionary:
	var fw: Dictionary = HullFrameworkLibrary.get_framework(framework_id)
	if fw.is_empty():
		push_error("AutoDesigner: unknown framework '%s'" % framework_id)
		return {}

	var tl: int          = tl_override if tl_override > 0 else _tl_cap(framework_id)
	var cap: float       = float(fw.get("base_structure_tons", 1000.0)) \
		* float(fw.get("tonnage_cap_multiplier", 4.0))
	# available = tonnage that can actually be filled with components + armor.
	# cap is total displacement (base hull already consumes base_structure_tons).
	var available: float = cap - float(fw.get("base_structure_tons", 1000.0))

	var ctx: Dictionary = {
		"tl":             tl,
		"cap":            cap,
		"available":      available,
		"fw":             fw,
		"used_tons":      0.0,
		"uid_n":          0,
		"beam_fc_iid":    "",
		"missile_fc_iid": "",
		"engine_id":      "",
		"engine_tons":    0.0,
		"main_weapon_id": "",
	}

	var design: Dictionary = {
		"design_id":      "",
		"name":           (fw.get("name", framework_id) as String) + " (Auto)",
		"hull_framework": framework_id,
		"hull_style":     _pick_default_style(framework_id),
		"base_tonnage":   float(fw.get("base_structure_tons", 1000.0)),
		"components":     [],
		"armor_zones":    { "bow": [], "stern": [], "core": [] },
		"power_priority": [],
		"cached_stats":   {},
	}

	# Phase 1 – mandatory
	_place_mandatory(design, ctx, targets)

	# Phase 2 – main battery (beam weapons or missile tubes)
	_fill_main_battery(design, ctx, targets, tl)

	# Phase 3 – secondary battery
	_fill_secondary_battery(design, ctx, targets, tl)

	# Phase 4 – boolean extras (CIWS, shields, ECM …)
	_place_extras(design, ctx, targets)

	# Phase 5 – extra engines
	_fill_propulsion(design, ctx, targets)

	# Phase 6 – logistics
	_place_logistics(design, ctx)

	# Phase 7 – power balance
	_resolve_power(design, ctx)

	# Phase 7b – re-check crew after reactor additions
	_reconcile_crew(design, ctx)

	# Phase 8 – armor scheme (explicit layer counts from targets)
	_place_armor_scheme(design, ctx, targets)

	# Phase 9 – fill remaining tonnage with armor
	if targets.get("fill_remaining_armor", true):
		_fill_remaining_armor(design, ctx, targets)

	if budget > 0:
		_trim_to_budget(design, budget)

	design["cached_stats"] = ShipStats.compute(design)
	return design


# == Phase 1 – mandatory ======================================================

static func _place_mandatory(design: Dictionary, ctx: Dictionary, targets: Dictionary) -> void:
	var tl: int           = int(ctx["tl"])
	var main_type: String = targets.get("main_type", "beam") as String

	_append_comp(design, ctx, "bridge_armored" if tl >= 2 else "bridge_standard", "bow")

	if tl >= 2:
		var cic_id: String = _best_by_tl("bridge_cic", tl, "component_type", "cic")
		if not cic_id.is_empty():
			_append_comp(design, ctx, cic_id, "core")

	var sensor_id: String = _best_by_tl("sensors", tl, "sensor_type", "active")
	if not sensor_id.is_empty():
		_append_comp(design, ctx, sensor_id, "bow")

	var fc_type: String = "missile" if main_type == "missile" else "beam"
	var fc_id: String   = _best_fc(tl, fc_type)
	if not fc_id.is_empty():
		var fc_iid: String = _append_comp(design, ctx, fc_id, "bow")
		if fc_type == "beam":
			ctx["beam_fc_iid"] = fc_iid
		else:
			ctx["missile_fc_iid"] = fc_iid

	var engine_id: String = _best_by_tl("engines", tl, "", "")
	if not engine_id.is_empty():
		_append_comp(design, ctx, engine_id, "stern")
		var eng: Dictionary = ComponentLibrary.get_component(engine_id)
		ctx["engine_id"]   = engine_id
		ctx["engine_tons"] = float(eng.get("size_tons", 25.0))

	var reactor_id: String = _best_by_tl("reactors", tl, "", "")
	if not reactor_id.is_empty():
		_append_comp(design, ctx, reactor_id, "core")


# == Phase 2 – main battery ===================================================

static func _fill_main_battery(design: Dictionary, ctx: Dictionary, targets: Dictionary, tl: int) -> void:
	var main_type: String = targets.get("main_type", "beam") as String

	if main_type == "missile":
		_fill_missile_weapons(design, ctx, targets, tl)
		return

	var count: int = int(targets.get("main_guns", 0))
	if count <= 0:
		return

	var remaining: float  = float(ctx["available"]) - float(ctx["used_tons"])
	var weapon_id: String = _select_best_beam(tl, remaining)
	if weapon_id.is_empty():
		return
	ctx["main_weapon_id"] = weapon_id

	if (ctx["beam_fc_iid"] as String).is_empty():
		var bfc_id: String = _best_fc(tl, "beam")
		if not bfc_id.is_empty():
			ctx["beam_fc_iid"] = _append_comp(design, ctx, bfc_id, "bow")
	var fc_iid: String = ctx["beam_fc_iid"] as String
	if fc_iid.is_empty():
		return

	for _i: int in range(count):
		if _append_weapon(design, ctx, weapon_id, "bow", fc_iid).is_empty():
			break


# == Phase 3 – secondary battery ==============================================

static func _fill_secondary_battery(design: Dictionary, ctx: Dictionary, targets: Dictionary, tl: int) -> void:
	var count: int = int(targets.get("secondary_guns", 0))
	if count <= 0:
		return

	var main_id: String  = ctx["main_weapon_id"] as String
	var remaining: float = float(ctx["available"]) - float(ctx["used_tons"])
	var sec_id: String   = _select_secondary_beam(main_id, tl, remaining)
	if sec_id.is_empty():
		return

	var fc_iid: String = ctx["beam_fc_iid"] as String
	if fc_iid.is_empty():
		var bfc_id: String = _best_fc(tl, "beam")
		if not bfc_id.is_empty():
			fc_iid = _append_comp(design, ctx, bfc_id, "stern")
			ctx["beam_fc_iid"] = fc_iid
	if fc_iid.is_empty():
		return

	for _i: int in range(count):
		if _append_weapon(design, ctx, sec_id, "stern", fc_iid).is_empty():
			break


# == Phase 4 – extras =========================================================

static func _place_extras(design: Dictionary, ctx: Dictionary, targets: Dictionary) -> void:
	var tl: int = int(ctx["tl"])

	if bool(targets.get("ciws", false)):
		var ciws_id: String = _best_by_tl("ciws", tl, "", "")
		if not ciws_id.is_empty():
			_append_comp(design, ctx, ciws_id, "bow")
			_append_comp(design, ctx, ciws_id, "stern")

	if bool(targets.get("shields", false)):
		var shield_id: String = _best_by_tl("shields", tl, "", "")
		if not shield_id.is_empty():
			_append_comp(design, ctx, shield_id, "core")

	if bool(targets.get("hangar", false)):
		var hangar_id: String = _best_by_tl("hangars", tl, "", "")
		if not hangar_id.is_empty():
			_append_comp(design, ctx, hangar_id, "core")

	if bool(targets.get("ecm", false)):
		var ecm_id: String = _best_by_tl("ecm_eccm", tl, "ecm_type", "ecm")
		if not ecm_id.is_empty():
			_append_comp(design, ctx, ecm_id, "core")

	if bool(targets.get("eccm", false)):
		var eccm_id: String = _best_by_tl("ecm_eccm", tl, "ecm_type", "eccm")
		if not eccm_id.is_empty():
			_append_comp(design, ctx, eccm_id, "core")

	if bool(targets.get("decoys", false)):
		var decoy_id: String = _best_by_tl("decoy_launchers", tl, "", "")
		if not decoy_id.is_empty():
			_append_comp(design, ctx, decoy_id, "core")

	if bool(targets.get("passive_sensor", false)):
		var ps_id: String = _best_by_tl("sensors", tl, "sensor_type", "passive_em")
		if not ps_id.is_empty():
			_append_comp(design, ctx, ps_id, "core")

	if bool(targets.get("capacitor", false)):
		var cap_id: String = _best_by_tl("capacitor_banks", tl, "", "")
		if not cap_id.is_empty():
			_append_comp(design, ctx, cap_id, "core")


# == Phase 5 – propulsion =====================================================

static func _fill_propulsion(design: Dictionary, ctx: Dictionary, targets: Dictionary) -> void:
	var engine_id: String = ctx["engine_id"] as String
	if engine_id.is_empty():
		return
	var count: int = int(targets.get("extra_engines", 0))
	for _i: int in range(count):
		if _append_comp(design, ctx, engine_id, "stern").is_empty():
			break


# == Phase 6 – logistics ======================================================

static func _place_logistics(design: Dictionary, ctx: Dictionary) -> void:
	var tl: int = int(ctx["tl"])

	if not _has_category(design, "damage_control"):
		var dcs_id: String = _best_by_tl("damage_control", tl, "", "")
		if not dcs_id.is_empty():
			_append_comp(design, ctx, dcs_id, "core")

	if not _has_category(design, "spare_parts_storage"):
		_append_comp(design, ctx, "parts_locker_small", "core")

	if not _has_category(design, "fuel_storage"):
		_append_comp(design, ctx, "fuel_tank_small", "core")

	if not _has_category(design, "shields"):
		var shield_id: String = _best_by_tl("shields", tl, "", "")
		if not shield_id.is_empty():
			_append_comp(design, ctx, shield_id, "core")

	var pod_id: String = _best_by_tl("escape_pods", tl, "", "")
	if not pod_id.is_empty():
		_append_comp(design, ctx, pod_id, "core")

	_reconcile_crew(design, ctx)


# == Crew reconciliation =====================================================
## Adds crew bunks until crew_capacity >= total_crew_req.
## Called after logistics AND after reactor additions (Phase 7b).
static func _reconcile_crew(design: Dictionary, ctx: Dictionary) -> void:
	for _i: int in range(10):
		var stats: Dictionary = ShipStats.compute(design)
		ctx["used_tons"] = float(stats.get("total_tonnage", float(ctx["used_tons"])))
		if int(stats.get("crew_capacity", 0)) >= int(stats.get("total_crew_req", 0)):
			break
		if _append_comp(design, ctx, "crew_bunks_standard", "core").is_empty():
			break


# == Phase 7 – power balance ==================================================

static func _resolve_power(design: Dictionary, ctx: Dictionary) -> void:
	var tl: int = int(ctx["tl"])
	for _i: int in range(6):
		var stats: Dictionary = ShipStats.compute(design)
		ctx["used_tons"] = float(stats.get("total_tonnage", float(ctx["used_tons"])))
		if float(stats.get("power_surplus", 0.0)) >= 0.0:
			break
		var deficit: float = absf(float(stats.get("power_surplus", 0.0)))
		var r_id: String   = _smallest_reactor_for_deficit(deficit, tl)
		if r_id.is_empty() or _append_comp(design, ctx, r_id, "core").is_empty():
			break


# == Phase 8 – armor scheme ===================================================
## Place explicit armor layer counts from targets.
## Auto-picks material by TL unless targets.armor_material specifies one.

static func _place_armor_scheme(design: Dictionary, ctx: Dictionary, targets: Dictionary) -> void:
	var tl: int        = int(ctx["tl"])
	var mat_id: String = targets.get("armor_material", "auto") as String
	if mat_id == "auto" or mat_id.is_empty():
		if tl >= 3:
			mat_id = "armor_neutronium"
		elif tl >= 2:
			mat_id = "armor_thalite"
		else:
			mat_id = "armor_conventional_steel"

	var mat: Dictionary = ComponentLibrary.get_component(mat_id)
	if mat.is_empty():
		mat_id = "armor_conventional_steel"
		mat    = ComponentLibrary.get_component(mat_id)

	var tons_per_layer: float = maxf(float(mat.get("size_tons_per_layer", 2.0)), 0.1)
	var remaining: float      = maxf(float(ctx["available"]) - float(ctx["used_tons"]), 0.0)

	for zone: String in ["bow", "stern", "core"]:
		var layers: int = int(targets.get("armor_" + zone, 0))
		if layers <= 0:
			continue
		# Cap to what fits if the design is already tight.
		var zone_tons: float = float(layers) * tons_per_layer
		if zone_tons > remaining:
			layers = maxi(int(floor(remaining / tons_per_layer)), 0)
		if layers <= 0:
			continue
		(design["armor_zones"] as Dictionary)[zone] = [{ "comp_id": mat_id, "layers": layers }]
		remaining -= float(layers) * tons_per_layer
		ctx["used_tons"] = float(ctx["used_tons"]) + float(layers) * tons_per_layer


# == Phase 9 – fill remaining with armor =====================================
## Any tonnage slack after all systems are placed adds to bow armor first,
## then stern, then core.

static func _fill_remaining_armor(design: Dictionary, ctx: Dictionary, targets: Dictionary) -> void:
	var tl: int = int(ctx["tl"])
	var mat_id: String = targets.get("armor_material", "auto") as String
	if mat_id == "auto" or mat_id.is_empty():
		if tl >= 3:
			mat_id = "armor_neutronium"
		elif tl >= 2:
			mat_id = "armor_thalite"
		else:
			mat_id = "armor_conventional_steel"

	var mat: Dictionary = ComponentLibrary.get_component(mat_id)
	if mat.is_empty():
		mat_id = "armor_conventional_steel"
		mat    = ComponentLibrary.get_component(mat_id)

	var tons_per_layer: float = maxf(float(mat.get("size_tons_per_layer", 2.0)), 0.1)

	var fw: Dictionary    = ctx["fw"] as Dictionary
	var base_tons: float  = float(fw.get("base_structure_tons", 0.0))
	var cap: float        = float(ctx["cap"])
	var stats: Dictionary = ShipStats.compute(design)
	var total: float      = float(stats.get("total_tonnage", base_tons))
	var remaining: float  = maxf(cap - total, 0.0)
	if remaining < 0.5:
		return

	const ZONE_FILL: Array[String]      = ["bow", "stern", "core"]
	const ZONE_FILL_WEIGHTS: Dictionary = { "bow": 0.55, "stern": 0.30, "core": 0.15 }
	for zone: String in ZONE_FILL:
		var zone_tons: float  = remaining * float(ZONE_FILL_WEIGHTS.get(zone, 0.33))
		var extra_layers: int = int(floor(zone_tons / tons_per_layer))
		if extra_layers <= 0:
			continue
		var existing: Array = (design["armor_zones"] as Dictionary).get(zone, []) as Array
		if existing.is_empty():
			(design["armor_zones"] as Dictionary)[zone] = [{ "comp_id": mat_id, "layers": extra_layers }]
		else:
			var top: Dictionary = existing[existing.size() - 1] as Dictionary
			if top.get("comp_id", "") == mat_id:
				top["layers"] = int(top["layers"]) + extra_layers
			else:
				existing.append({ "comp_id": mat_id, "layers": extra_layers })


# == Budget trim ==============================================================

static func _trim_to_budget(design: Dictionary, budget: int) -> void:
	const REMOVABLE_ORDER: Array[String] = [
		"medical", "spare_parts_storage", "fuel_storage", "hangars",
		"ecm_eccm", "weapons_kinetic", "weapons_beam", "weapons_missiles", "ciws",
	]
	var changed: bool = true
	while changed:
		changed = false
		if int(ShipStats.compute(design).get("total_cost_credits", 0)) <= budget:
			return
		for cat: String in REMOVABLE_ORDER:
			if int(ShipStats.compute(design).get("total_cost_credits", 0)) <= budget:
				return
			var comps: Array = design["components"] as Array
			for i: int in range(comps.size() - 1, -1, -1):
				var e: Dictionary = comps[i] as Dictionary
				var c: Dictionary = ComponentLibrary.get_component(e.get("component_id", "") as String)
				if c.get("category", "") == cat:
					comps.remove_at(i)
					changed = true
					break


# == Missile fill =============================================================

static func _fill_missile_weapons(design: Dictionary, ctx: Dictionary, targets: Dictionary, tl: int) -> void:
	var tube: Dictionary = _best_missile_tube(tl)
	if tube.is_empty():
		return
	var tube_id:   String = tube.get("id", "") as String
	var tube_cal:  int    = int(tube.get("tube_size_cm", 9))
	var tube_tons: float  = float(tube.get("size_tons", 4.0))
	if tube_tons <= 0.0:
		return

	if (ctx["missile_fc_iid"] as String).is_empty():
		var mfc_id: String = _best_fc(tl, "missile")
		if mfc_id.is_empty():
			return
		ctx["missile_fc_iid"] = _append_comp(design, ctx, mfc_id, "bow")

	# Ensure a beam FC exists for secondary weapons placed afterward.
	if (ctx["beam_fc_iid"] as String).is_empty():
		var bfc_id: String = _best_fc(tl, "beam")
		if not bfc_id.is_empty():
			ctx["beam_fc_iid"] = _append_comp(design, ctx, bfc_id, "bow")

	var target_count: int = int(targets.get("missile_tubes", 0))
	var placed: int       = 0
	for _i: int in range(target_count):
		if _append_comp(design, ctx, tube_id, "bow").is_empty():
			break
		placed += 1

	if placed == 0:
		return

	var mag_id: String = _best_magazine(tube_cal, tl)
	if not mag_id.is_empty():
		var hull_scale: float = maxf(float(ctx["cap"]) / 480.0, 1.0)
		var mag_count: int    = maxi(1, int(ceil(float(placed) * 0.75 * hull_scale)))
		for _i: int in range(mag_count):
			if _append_comp(design, ctx, mag_id, "core").is_empty():
				break


# == Utility ==================================================================

static func _tl_cap(fw_id: String) -> int:
	match fw_id:
		"fighter", "corvette":  return 1
		"frigate", "destroyer": return 2
		_:                      return 3


static func _pick_default_style(fw_id: String) -> String:
	var shapes: Array = HullShapeLibrary.get_shapes_for_framework(fw_id)
	if shapes.is_empty():
		return ""
	return (shapes[0] as Dictionary).get("id", "") as String


static func _comp_tons(comp_id: String) -> float:
	if comp_id.is_empty():
		return 0.0
	return float(ComponentLibrary.get_component(comp_id).get("size_tons", 0.0))


static func _has_category(design: Dictionary, cat: String) -> bool:
	for c_v: Variant in (design["components"] as Array):
		if ComponentLibrary.get_component(
				(c_v as Dictionary).get("component_id", "")).get("category", "") == cat:
			return true
	return false


## Pick the highest-damage beam weapon at or below tl that fits at least once
## in remaining_tons.  Falls back to the highest-damage weapon regardless of
## fit if nothing is small enough.
static func _select_best_beam(tl: int, remaining_tons: float) -> String:
	var best_id: String     = ""
	var best_dmg: float     = -1.0
	var fallback_id: String = ""
	var fallback_dmg: float = -1.0
	for c_v: Variant in ComponentLibrary.get_category("weapons_beam"):
		var c: Dictionary = c_v as Dictionary
		if int(c.get("tech_level", 1)) > tl:
			continue
		var t: float   = float(c.get("size_tons", 0.0))
		var dmg: float = float(c.get("damage", 0.0))
		if t <= 0.0:
			continue
		if dmg > fallback_dmg:
			fallback_dmg = dmg
			fallback_id  = c.get("id", "") as String
		if t <= remaining_tons and dmg > best_dmg:
			best_dmg = dmg
			best_id  = c.get("id", "") as String
	return best_id if not best_id.is_empty() else fallback_id


## Pick the highest-damage beam weapon strictly lighter than main_id that fits
## at least once in remaining_tons.
static func _select_secondary_beam(main_id: String, tl: int, remaining_tons: float) -> String:
	var main_tons: float    = _comp_tons(main_id)
	var best_id: String     = ""
	var best_dmg: float     = -1.0
	var fallback_id: String = ""
	var fallback_dmg: float = -1.0
	for c_v: Variant in ComponentLibrary.get_category("weapons_beam"):
		var c: Dictionary = c_v as Dictionary
		if int(c.get("tech_level", 1)) > tl:
			continue
		var t: float   = float(c.get("size_tons", 0.0))
		var dmg: float = float(c.get("damage", 0.0))
		if t <= 0.0:
			continue
		if main_tons > 0.0 and t >= main_tons:
			continue
		if dmg > fallback_dmg:
			fallback_dmg = dmg
			fallback_id  = c.get("id", "") as String
		if t <= remaining_tons and dmg > best_dmg:
			best_dmg = dmg
			best_id  = c.get("id", "") as String
	return best_id if not best_id.is_empty() else fallback_id


static func _append_weapon(design: Dictionary, ctx: Dictionary, comp_id: String, zone: String, fc_iid: String) -> String:
	var comp: Dictionary = ComponentLibrary.get_component(comp_id)
	if comp.is_empty():
		push_warning("AutoDesigner: weapon not found -- '%s'" % comp_id)
		return ""
	var t: float = float(comp.get("size_tons", 0.0))
	var avail: float = float(ctx.get("available", ctx["cap"]))
	if float(ctx["used_tons"]) + t > avail:
		return ""
	ctx["uid_n"] = int(ctx["uid_n"]) + 1
	var iid: String = "auto_%d_%d" % [int(ctx["uid_n"]), Time.get_ticks_msec()]
	var mto: Array  = comp.get("mount_type_options", []) as Array
	(design["components"] as Array).append({
		"component_id":    comp_id,
		"instance_id":     iid,
		"zone":            zone,
		"size_multiplier": 1.0,
		"mount_type":      mto[0] if not mto.is_empty() else "",
		"fire_control_id": fc_iid,
	})
	ctx["used_tons"] = float(ctx["used_tons"]) + t
	return iid


static func _append_comp(design: Dictionary, ctx: Dictionary, comp_id: String, zone: String) -> String:
	var comp: Dictionary = ComponentLibrary.get_component(comp_id)
	if comp.is_empty():
		push_warning("AutoDesigner: component not found -- '%s'" % comp_id)
		return ""
	var t: float     = float(comp.get("size_tons", 0.0))
	var avail: float = float(ctx.get("available", ctx["cap"]))
	if float(ctx["used_tons"]) + t > avail:
		return ""
	ctx["uid_n"] = int(ctx["uid_n"]) + 1
	var iid: String = "auto_%d_%d" % [int(ctx["uid_n"]), Time.get_ticks_msec()]
	var mto: Array  = comp.get("mount_type_options", []) as Array
	(design["components"] as Array).append({
		"component_id":    comp_id,
		"instance_id":     iid,
		"zone":            zone,
		"size_multiplier": 1.0,
		"mount_type":      mto[0] if not mto.is_empty() else "",
	})
	ctx["used_tons"] = float(ctx["used_tons"]) + t
	return iid


# == Component search =========================================================

static func _best_by_tl(category: String, tl_cap: int, type_field: String, type_value: String) -> String:
	var best_id: String = ""
	var best_tl: int    = -1
	for c_v: Variant in ComponentLibrary.get_category(category):
		var c: Dictionary = c_v as Dictionary
		var c_tl: int     = int(c.get("tech_level", 1))
		if c_tl > tl_cap:
			continue
		if not type_field.is_empty() and c.get(type_field, "") != type_value:
			continue
		if c_tl > best_tl:
			best_tl = c_tl
			best_id = c.get("id", "") as String
	return best_id


static func _best_fc(tl_cap: int, fc_type: String) -> String:
	return _best_by_tl("fire_controls", tl_cap, "fire_control_type", fc_type)


static func _best_missile_tube(tl_cap: int) -> Dictionary:
	var best: Dictionary = {}
	var best_tl: int     = -1
	for c_v: Variant in ComponentLibrary.get_category("weapons_missiles"):
		var c: Dictionary = c_v as Dictionary
		if not c.has("tube_size_cm"):
			continue
		var c_tl: int = int(c.get("tech_level", 1))
		if c_tl > tl_cap:
			continue
		if c_tl > best_tl:
			best_tl = c_tl
			best    = c
	return best


static func _best_magazine(tube_size_cm: int, tl_cap: int) -> String:
	var key: String     = "capacity_cm%d" % tube_size_cm
	var best_id: String = ""
	var best_cap: int   = 0
	for c_v: Variant in ComponentLibrary.get_category("weapons_missiles"):
		var c: Dictionary = c_v as Dictionary
		if not c.has(key):
			continue
		var c_tl: int = int(c.get("tech_level", 1))
		if c_tl > tl_cap:
			continue
		var cap_val: int = int(c.get(key, 0))
		if cap_val > best_cap:
			best_cap = cap_val
			best_id  = c.get("id", "") as String
	return best_id


static func _smallest_reactor_for_deficit(deficit: float, tl_cap: int) -> String:
	var best_id: String  = ""
	var best_tons: float = INF
	for c_v: Variant in ComponentLibrary.get_category("reactors"):
		var c: Dictionary = c_v as Dictionary
		if int(c.get("tech_level", 1)) > tl_cap:
			continue
		if float(c.get("reactor_output", 0.0)) < deficit:
			continue
		var t: float = float(c.get("size_tons", INF))
		if t < best_tons:
			best_tons = t
			best_id   = c.get("id", "") as String
	if best_id.is_empty():
		best_id = _best_by_tl("reactors", tl_cap, "", "")
	return best_id


# == Post-generation summary ==================================================

static func generate_summary(design: Dictionary) -> String:
	var stats: Dictionary = ShipStats.compute(design)
	var fw: Dictionary    = HullFrameworkLibrary.get_framework(design.get("hull_framework", "") as String)
	var cap: float        = float(fw.get("base_structure_tons", 1000.0)) \
		* float(fw.get("tonnage_cap_multiplier", 4.0))
	var total_tons: float = maxf(float(stats.get("total_tonnage", 1.0)), 1.0)

	var weapon_tons: float = 0.0
	for c_v: Variant in (design["components"] as Array):
		var cc: Dictionary = ComponentLibrary.get_component((c_v as Dictionary).get("component_id", ""))
		if cc.get("category", "") in ["weapons_beam", "weapons_missiles", "weapons_kinetic",
				"weapons_spinal", "weapons_mass_drivers", "weapons_fighter"]:
			weapon_tons += float(cc.get("size_tons", 0.0))

	var armor_tons: float = 0.0
	for z_v: Variant in (design["armor_zones"] as Dictionary).values():
		for a_v: Variant in (z_v as Array):
			var a: Dictionary   = a_v as Dictionary
			var mat: Dictionary = ComponentLibrary.get_component(a.get("comp_id", ""))
			armor_tons += float(mat.get("size_tons_per_layer", 0.0)) * int(a.get("layers", 0))

	var crew_cap: int        = int(stats.get("crew_capacity", 0))
	var crew_req: int        = int(stats.get("total_crew_req", 0))
	var power_surplus: float = float(stats.get("power_surplus", 0.0))
	var cap_used_pct: float  = (total_tons / maxf(cap, 1.0)) * 100.0

	var lines: Array[String] = [
		"[color=#888888]Tonnage  %6.0f / %.0f t  (%.0f%%)[/color]" % [total_tons, cap, cap_used_pct],
		"[color=#888888]Weapons  %5.0f t  (%.0f%%)   Armor  %.0f t  (%.0f%%)[/color]" % [
			weapon_tons, weapon_tons / total_tons * 100.0,
			armor_tons,  armor_tons  / total_tons * 100.0,
		],
		"[color=#888888]Crew margin  %+d   Power surplus  %+.0f MW[/color]" % [
			crew_cap - crew_req, power_surplus
		],
	]

	var msgs: Array  = ShipValidator.validate(design, stats)
	var crits: Array = msgs.filter(
		func(m: Variant) -> bool: return (m as Dictionary).get("level", "") == "CRIT"
	)
	var warns: Array = msgs.filter(
		func(m: Variant) -> bool: return (m as Dictionary).get("level", "") == "WARN"
	)

	if crits.is_empty() and warns.is_empty():
		lines.append("[color=#39FF14] COMBAT READY[/color]")
	if not crits.is_empty():
		lines.append("[color=#FF5555]CRITICAL (%d)[/color]" % crits.size())
		for m: Variant in crits:
			lines.append("  [color=#FF5555] %s[/color]" % (m as Dictionary).get("text", ""))
	if not warns.is_empty():
		lines.append("[color=#FFB86C]WARNINGS (%d)[/color]" % warns.size())
		for m: Variant in warns:
			lines.append("  [color=#FFB86C] %s[/color]" % (m as Dictionary).get("text", ""))
	return "\n".join(lines)
