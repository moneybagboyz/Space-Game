class_name ShipStats
extends RefCounted
## ShipStats — pure stat derivation from a ship design dict.
## All functions are static. No scene/node dependencies.

# ── Auto-label table ──────────────────────────────────────────────────────────
static func auto_label_from_tonnage(tonnage: float) -> String:
	if tonnage < 100.0:        return "Fighter"
	elif tonnage < 500.0:      return "Corvette"
	elif tonnage < 2000.0:     return "Frigate"
	elif tonnage < 8000.0:     return "Destroyer"
	elif tonnage < 20000.0:    return "Cruiser"
	elif tonnage < 50000.0:    return "Battlecruiser"
	elif tonnage < 100000.0:   return "Battleship"
	else:                      return "Dreadnought"


# ── Armor tonnage helper ──────────────────────────────────────────────────────
## Returns total armor tonnage for all zones in the design.
static func armor_tonnage(design: Dictionary) -> float:
	var total: float = 0.0
	var armor_zones: Dictionary = design.get("armor_zones", {}) as Dictionary
	for zone_name: String in armor_zones.keys():
		var stack: Array = armor_zones[zone_name] as Array
		for entry: Variant in stack:
			if not (entry is Dictionary):
				continue
			var e: Dictionary = entry as Dictionary
			var mat_id: String = e.get("comp_id", e.get("material", "")) as String
			var layers: int = int(e.get("layers", 0))
			var mat: Dictionary = ComponentLibrary.get_component(mat_id)
			if mat.is_empty():
				continue
			total += mat.get("size_tons_per_layer", 1.0) * float(layers)
	return total


# ── Component stats aggregation ───────────────────────────────────────────────
## Returns a dict keyed by stat name with summed values across all installed
## components. Each component entry in design["components"] has:
##   component_id, count, size_multiplier (1.0 default), zone, mount_type,
##   facing_offset, fire_control_id, instance_id
static func aggregate_components(design: Dictionary) -> Dictionary:
	var agg := {
		"engine_power":       0.0,
		"fuel_consumption":   0.0,
		"thermal_engines":    0.0,
		"thermal_reactors":   0.0,
		"power_generated":    0.0,
		"power_draw":         0.0,
		"crew_capacity":      0,
		"crew_req":           0,
		"size_tons":          0.0,
		"cost_credits":       0,
		"cost_materials":     { "thalite": 0, "neutronium": 0, "electronics": 0, "fissiles": 0, "composites": 0 },
		"has_engine":         false,
		"has_reactor":        false,
		"has_bridge":         false,
		"has_cic":            false,
		"engine_zones":       [],
		"reactor_zones":      [],
		"fc_ids":             [],
		"fc_count":           0,
		"has_active_sensor":  false,
		"has_dcs":            false,
		"has_spare_parts":    false,
		"has_ciws_or_pd":     false,
		"shields_hp":         0.0,
		"has_shields":        false,
		"has_escape_pods":    false,
		"has_mine_layer":     false,
		"has_mine_storage":   false,
		"has_boarding_pods":  false,
		"has_marines":        false,
		"magazine_calibers":  [],
		"tube_calibers":      [],
		"has_torpedo_tube":   false,
		"has_torpedo_mag":    false,
		"has_missile_tube":   false,
		"has_missile_mag":    false,
		"unlinked_weapons":   0,
		"weapon_entries":     [],
		"fc_instances":       {},
		"has_spinal":         false,
		"peak_weapon_draw":   0.0,
	}

	var comps: Array = design.get("components", []) as Array
	for entry: Variant in comps:
		if not (entry is Dictionary):
			continue
		var e: Dictionary = entry as Dictionary
		var comp_id: String = e.get("component_id", "") as String
		if comp_id.is_empty():
			continue
		var comp: Dictionary = ComponentLibrary.get_component(comp_id)
		if comp.is_empty():
			continue

		var count: int = int(e.get("count", 1))
		var size_mult: float = float(e.get("size_multiplier", 1.0))
		var zone: String = e.get("zone", "core") as String
		var cat: String = comp.get("category", "") as String
		var eid: Variant = e.get("instance_id", null)

		# ── Tonnage contribution ──────────────────────────────────────────
		# Spinal weapons use size_fraction × total_tonnage — handled later
		if not comp.has("size_fraction"):
			var base_tons: float = comp.get("size_tons", 0.0) * size_mult
			agg["size_tons"] = float(agg["size_tons"]) + base_tons * count

		# ── Credits ──────────────────────────────────────────────────────
		agg["cost_credits"] = int(agg["cost_credits"]) + int(comp.get("cost_credits", 0)) * count

		# ── Materials ────────────────────────────────────────────────────
		var comp_mat: Dictionary = comp.get("cost_materials", {}) as Dictionary
		var agg_mat: Dictionary = agg["cost_materials"] as Dictionary
		for k: String in agg_mat.keys():
			agg_mat[k] = int(agg_mat[k]) + int(comp_mat.get(k, 0)) * count

		# ── Crew ─────────────────────────────────────────────────────────
		agg["crew_req"] = int(agg["crew_req"]) + int(comp.get("crew_req", 0)) * count
		if cat == "crew_quarters":
			agg["crew_capacity"] = int(agg["crew_capacity"]) + int(comp.get("crew_capacity", 0)) * count

		# ── Power ─────────────────────────────────────────────────────────
		var pd: float = comp.get("power_draw", 0.0) * count
		agg["power_draw"] = float(agg["power_draw"]) + pd

		if cat == "reactors":
			agg["has_reactor"] = true
			agg["power_generated"] = float(agg["power_generated"]) + float(comp.get("reactor_output", 0.0)) * count
			agg["thermal_reactors"] = float(agg["thermal_reactors"]) + float(comp.get("thermal_signature", 0.0)) * count
			var rz: Array = agg["reactor_zones"] as Array
			if not rz.has(zone):
				rz.append(zone)

		# ── Engines ────────────────────────────────────────────────────────
		elif cat == "engines":
			agg["has_engine"] = true
			agg["engine_power"] = float(agg["engine_power"]) + float(comp.get("engine_power", 0.0)) * count
			agg["fuel_consumption"] = float(agg["fuel_consumption"]) + float(comp.get("fuel_consumption", 0.0)) * count
			agg["thermal_engines"] = float(agg["thermal_engines"]) + float(comp.get("thermal_signature", 0.0)) * count
			var ez: Array = agg["engine_zones"] as Array
			if not ez.has(zone):
				ez.append(zone)

		# ── Bridge / CIC ──────────────────────────────────────────────────
		elif cat == "bridge_cic":
			var comp_type: String = comp.get("component_type", "") as String
			if comp_type == "bridge":
				agg["has_bridge"] = true
			elif comp_type == "cic":
				agg["has_cic"] = true

		# ── Fire controls ─────────────────────────────────────────────────
		elif cat == "fire_controls":
			agg["fc_count"] = int(agg["fc_count"]) + count
			if eid != null:
				(agg["fc_instances"] as Dictionary)[str(eid)] = comp

		# ── Sensors ───────────────────────────────────────────────────────
		elif cat == "sensors":
			if comp.get("sensor_type", "") in ["active", "active_fighter_hunter"]:
				agg["has_active_sensor"] = true

		# ── DCS / spare parts ─────────────────────────────────────────────
		elif cat == "damage_control":
			agg["has_dcs"] = true
		elif cat == "spare_parts_storage":
			agg["has_spare_parts"] = true

		# ── PD ────────────────────────────────────────────────────────────
		elif cat in ["ciws", "laser_pd"]:
			agg["has_ciws_or_pd"] = true

		# ── Shields ───────────────────────────────────────────────────────
		elif cat == "shields":
			agg["has_shields"] = true
			agg["shields_hp"] = float(agg["shields_hp"]) + float(comp.get("shield_hp", 0.0)) * count
		# ── Escape pods ───────────────────────────────────────────────────
		elif cat == "escape_pods":
			agg["has_escape_pods"] = true

		# ── Mines ─────────────────────────────────────────────────────────
		elif cat == "mine_layers":
			agg["has_mine_layer"] = true
		elif cat == "mine_storage":
			agg["has_mine_storage"] = true

		# ── Boarding ──────────────────────────────────────────────────────
		elif cat == "boarding_pod_bays":
			agg["has_boarding_pods"] = true
		elif cat == "marines":
			agg["has_marines"] = true

		# ── Missiles / torpedoes ──────────────────────────────────────────
		elif cat in ["weapons_missiles"]:
			var wt: String = comp.get("weapon_type", "") as String
			match wt:
				"launch_tube":
					agg["has_missile_tube"] = true
					var cal: int = int(comp.get("tube_size_cm", 0))
					if not (agg["tube_calibers"] as Array).has(cal):
						(agg["tube_calibers"] as Array).append(cal)
				"torpedo_tube":
					agg["has_torpedo_tube"] = true
				"launch_magazine":
					agg["has_missile_mag"] = true
				"torpedo_mag":
					agg["has_torpedo_mag"] = true

		# ── Kinetic magazines ─────────────────────────────────────────────
		elif cat == "kinetic_magazines":
			var cal: int = int(comp.get("caliber_mm", 0))
			if not (agg["magazine_calibers"] as Array).has(cal):
				(agg["magazine_calibers"] as Array).append(cal)

		# ── Weapons ───────────────────────────────────────────────────────
		var wcat: String = comp.get("category", "") as String
		if wcat in ["weapons_beam", "weapons_kinetic", "weapons_spinal", "weapons_fighter",
					"weapons_mass_drivers", "weapons_missiles"]:
			# Track spinal
			if e.get("mount_type", "") == "spinal" or comp.has("size_fraction"):
				agg["has_spinal"] = true
			# Track unlinked weapons (weapons_beam / weapons_kinetic / weapons_spinal need FC)
			if wcat in ["weapons_beam", "weapons_kinetic", "weapons_spinal"]:
				var fc_id: Variant = e.get("fire_control_id", null)
				if fc_id == null or str(fc_id).is_empty():
					agg["unlinked_weapons"] = int(agg["unlinked_weapons"]) + 1
			# Peak weapon power draw
			var w_pd: float = float(comp.get("power_draw", 0.0)) * count
			agg["peak_weapon_draw"] = maxf(float(agg["peak_weapon_draw"]), w_pd)
			# Store weapon entry reference
			(agg["weapon_entries"] as Array).append(e)

	return agg


# ── Main compute function ─────────────────────────────────────────────────────
## Compute all ship stats from a design dict. Returns a cached_stats dict.
static func compute(design: Dictionary) -> Dictionary:
	var fw_id: String = design.get("hull_framework", "standard") as String
	var fw: Dictionary = HullFrameworkLibrary.get_framework(fw_id)

	var agg: Dictionary = aggregate_components(design)
	var at: float = armor_tonnage(design)

	# Base structure + components + armor
	var comp_tons: float = float(agg["size_tons"])
	var base_tons: float = float(fw.get("base_structure_tons", 200.0))
	var total_tonnage: float = base_tons + comp_tons + at

	# Spinal weapon fractional tonnage (unresolved loop — iterate once more)
	var comps: Array = design.get("components", []) as Array
	for entry_v: Variant in comps:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var comp_id: String = entry.get("component_id", "") as String
		var comp: Dictionary = ComponentLibrary.get_component(comp_id)
		if comp.has("size_fraction"):
			var frac: float = float(comp.get("size_fraction", 0.0))
			total_tonnage += total_tonnage * frac  # iterative estimate (good enough)

	# Speed
	var engine_thrust: float = float(agg["engine_power"])
	var speed_kms: float = 0.0
	if total_tonnage > 0.0:
		speed_kms = engine_thrust / total_tonnage

	# Turn rate
	var turn_rate_base: float = float(fw.get("turn_rate_base", 90.0))
	var turn_rate_degs: float = turn_rate_base / sqrt(total_tonnage / 1000.0) if total_tonnage > 0.0 else 0.0

	# Power
	var power_generated: float = float(agg["power_generated"])
	var power_draw: float = float(agg["power_draw"])
	var power_surplus: float = power_generated - power_draw

	# Thermal
	var total_thermal: float = float(agg["thermal_engines"]) + float(agg["thermal_reactors"])

	# Zone HP
	var structural_fractions: Dictionary = fw.get("structural_fraction", {}) as Dictionary
	var hp_per_ton: float = float(fw.get("hp_per_ton", 6.0))
	var zone_hp: Dictionary = {}
	for z: String in structural_fractions.keys():
		zone_hp[z] = float(structural_fractions[z]) * total_tonnage * hp_per_ton

	# Auto-label — derived from the framework role name, not tonnage
	var auto_label: String = fw.get("name", auto_label_from_tonnage(total_tonnage))

	# Total costs
	var total_credits: int = int(fw.get("base_cost", 0)) + int(agg["cost_credits"])
	var total_materials: Dictionary = agg["cost_materials"] as Dictionary

	return {
		"total_tonnage":        total_tonnage,
		"auto_label":           auto_label,
		"speed_kms":            speed_kms,
		"turn_rate_degs":       turn_rate_degs,
		"power_surplus":        power_surplus,
		"power_generated":      power_generated,
		"power_draw":           power_draw,
		"total_crew_req":       int(agg["crew_req"]),
		"crew_capacity":        int(agg["crew_capacity"]),
		"total_thermal":        total_thermal,
		"total_cost_credits":   total_credits,
		"total_cost_materials": total_materials,
		"zone_hp":              zone_hp,
		"armor_tonnage":        at,
		"shields_hp":           float(agg["shields_hp"]),
		"fc_count":             int(agg["fc_count"]),
		"has_dcs":              bool(agg["has_dcs"]),
		"has_ciws_or_pd":       bool(agg["has_ciws_or_pd"]),
		# Aggregated flags (for validator)
		"_agg":                 agg,
	}
