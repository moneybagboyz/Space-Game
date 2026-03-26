class_name ShipValidator
extends RefCounted
## ShipValidator — validates a ship design against all GDD rules.
## Returns an Array of validation message dicts: { "level": "CRIT"|"WARN"|"OK"|"INFO", "text": String }

static func validate(design: Dictionary, stats: Dictionary) -> Array:
	var msgs: Array = []
	var agg: Dictionary = stats.get("_agg", {}) as Dictionary

	# ── CRITICAL errors (prevents save) ──────────────────────────────────────
	if not bool(agg.get("has_engine", false)):
		msgs.append({ "level": "CRIT", "text": "No engine installed" })

	if not bool(agg.get("has_bridge", false)):
		msgs.append({ "level": "CRIT", "text": "No bridge / command center installed" })

	var power_surplus: float = float(stats.get("power_surplus", 0.0))
	if power_surplus < 0.0:
		msgs.append({ "level": "CRIT", "text": "Power generation (%.0f) < power draw (%.0f) — deficit %.0f EP" % [
			float(stats.get("power_generated", 0.0)),
			float(stats.get("power_draw", 0.0)),
			-power_surplus
		]})

	var unlinked: int = int(agg.get("unlinked_weapons", 0))
	if unlinked > 0:
		msgs.append({ "level": "CRIT", "text": "%d weapon(s) have no fire control linkage" % unlinked })

	# Missiles need tubes AND magazines
	if bool(agg.get("has_missile_tube", false)) and not bool(agg.get("has_missile_mag", false)):
		msgs.append({ "level": "CRIT", "text": "Missile launch tubes installed but no magazine" })
	if bool(agg.get("has_missile_mag", false)) and not bool(agg.get("has_missile_tube", false)):
		msgs.append({ "level": "CRIT", "text": "Missile magazine installed but no launch tubes" })

	# Torpedoes need torpedo tubes AND torpedo magazine
	if bool(agg.get("has_torpedo_tube", false)) and not bool(agg.get("has_torpedo_mag", false)):
		msgs.append({ "level": "CRIT", "text": "Torpedo tubes installed but no torpedo magazine" })
	if bool(agg.get("has_torpedo_mag", false)) and not bool(agg.get("has_torpedo_tube", false)):
		msgs.append({ "level": "CRIT", "text": "Torpedo magazine installed but no torpedo tubes" })

	# Kinetic weapons need matching-caliber magazines
	# (checked per weapon entry — simplified: check any kinetic weapon has at least one magazine)
	var comps: Array = design.get("components", []) as Array
	var has_kinetic_weapon: bool = false
	for entry_v: Variant in comps:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var comp: Dictionary = ComponentLibrary.get_component(entry.get("component_id", "") as String)
		if comp.get("category", "") == "weapons_kinetic":
			has_kinetic_weapon = true
			var cal: int = int(comp.get("caliber_mm", 0))
			if not (agg.get("magazine_calibers", []) as Array).has(cal):
				msgs.append({ "level": "CRIT", "text": "Kinetic weapon '%s' — no %dmm magazine installed" % [
					comp.get("name", comp.get("id", "?")), cal
				]})

	# Mine layer with no mine storage
	if bool(agg.get("has_mine_layer", false)) and not bool(agg.get("has_mine_storage", false)):
		msgs.append({ "level": "CRIT", "text": "Mine layer installed but no mine storage bay" })

	# ── WARNINGS (can save, problem noted) ───────────────────────────────────

	# Crew
	var crew_req: int = int(stats.get("total_crew_req", 0))
	var crew_cap: int = int(stats.get("crew_capacity", 0))
	if crew_cap < crew_req:
		msgs.append({ "level": "WARN", "text": "Crew capacity (%d) below requirement (%d) — missing %d crew berths" % [
			crew_cap, crew_req, crew_req - crew_cap
		]})

	if not bool(agg.get("has_active_sensor", false)):
		msgs.append({ "level": "WARN", "text": "No active sensors — targeting data severely degraded" })

	if not bool(agg.get("has_dcs", false)):
		msgs.append({ "level": "WARN", "text": "No damage control engineering bays" })

	if bool(agg.get("has_dcs", false)) and not bool(agg.get("has_spare_parts", false)):
		msgs.append({ "level": "WARN", "text": "Engineering bays installed but no spare parts storage" })

	if bool(agg.get("has_marines", false)) and not bool(agg.get("has_boarding_pods", false)):
		msgs.append({ "level": "WARN", "text": "Marine quarters installed but no boarding pod bays" })

	var peak_draw: float = float(agg.get("peak_weapon_draw", 0.0))
	var power_gen: float = float(stats.get("power_generated", 0.0))
	if peak_draw > power_gen:
		msgs.append({ "level": "WARN", "text": "Peak weapon power draw (%.0f EP) exceeds reactor output (%.0f EP) — consider capacitor banks" % [
			peak_draw, power_gen
		]})

	if bool(agg.get("has_spinal", false)):
		msgs.append({ "level": "WARN", "text": "Spinal weapon installed — no meaningful off-axis firepower; bow must face target to fire" })

	if bool(agg.get("has_mine_storage", false)):
		msgs.append({ "level": "WARN", "text": "Mine storage present — magazine destruction = catastrophic internal detonation" })

	# ── REDUNDANCY warnings ──────────────────────────────────────────────────
	var fc_count: int = int(agg.get("fc_count", 0))
	if fc_count <= 1 and has_kinetic_weapon:
		msgs.append({ "level": "WARN", "text": "Single fire control — all weapons offline if FC destroyed" })
	elif fc_count >= 2:
		msgs.append({ "level": "OK", "text": "Dual fire control zones — targeting redundancy confirmed" })

	var reactor_zones: Array = agg.get("reactor_zones", []) as Array
	if reactor_zones.size() <= 1 and bool(agg.get("has_reactor", false)):
		msgs.append({ "level": "WARN", "text": "Single reactor — complete power loss if reactor destroyed" })
	elif reactor_zones.size() >= 2:
		msgs.append({ "level": "OK", "text": "Dual reactor zones — power redundancy confirmed" })

	var engine_zones: Array = agg.get("engine_zones", []) as Array
	if engine_zones.size() <= 1 and bool(agg.get("has_engine", false)):
		msgs.append({ "level": "WARN", "text": "All engines in one zone — propulsion lost if that zone is destroyed" })
	elif engine_zones.size() >= 2:
		msgs.append({ "level": "OK", "text": "Split engine zones — propulsion redundancy confirmed" })

	if not bool(agg.get("has_cic", false)):
		msgs.append({ "level": "WARN", "text": "No CIC installed — bridge destruction = full command collapse" })
	else:
		msgs.append({ "level": "OK", "text": "CIC installed — bridge destruction degraded, not fatal" })

	# ── THERMAL / SIGNATURE ──────────────────────────────────────────────────
	var thermal: float = float(stats.get("total_thermal", 0.0))
	if thermal > 1000.0:
		msgs.append({ "level": "WARN", "text": "Thermal signature EXTREME (%.0f) — detectable at >1,000 mkm passive" % thermal })
	elif thermal < 200.0 and thermal > 0.0:
		msgs.append({ "level": "INFO", "text": "Thermal signature LOW (%.0f) — suitable for stealth doctrine" % thermal })

	# ── CREW SURVIVAL ────────────────────────────────────────────────────────
	if not bool(agg.get("has_escape_pods", false)):
		msgs.append({ "level": "INFO", "text": "No escape pods — crew lost if ship destroyed" })

	# ── ALL CLEAR ────────────────────────────────────────────────────────────
	var has_crit: bool = msgs.any(func(m: Variant) -> bool: return (m as Dictionary).get("level") == "CRIT")
	if not has_crit:
		msgs.append({ "level": "OK", "text": "All critical systems nominal — design ready to save" })

	return msgs


## Returns true if the design has any CRIT-level errors.
static func has_critical(validation_msgs: Array) -> bool:
	for m: Variant in validation_msgs:
		if (m as Dictionary).get("level", "") == "CRIT":
			return true
	return false
