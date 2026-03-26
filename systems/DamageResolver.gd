class_name DamageResolver
extends RefCounted
## DamageResolver — routes incoming damage through defence layers.
## Layer order: shields → armor (per zone) → penetration effects → zone HP → component destruction
## All methods are static; CombatShip dicts are mutated in-place.
## Armor DR is derived from armor component data (armor_rating / 500.0 per layer).
## Resistances come from each armor component's "resistances" dict.
## Penetrating hits (damage that survives armor) roll to disable a component and
## cause crew casualties even if the zone HP pool is not fully depleted.

# Fraction of damage that spills into adjacent zones when a zone is destroyed.
const SPILLOVER_FRAC: float = 0.30
# Max probability that a penetrating hit disables a component directly.
const PEN_COMP_CHANCE_CAP: float = 0.70
# Crew lost per point of damage that penetrates armor (1 crew per 50 pen dmg).
const CREW_LOSS_PER_PEN: float = 0.02


## Apply raw_damage of damage_type ("energy"|"kinetic"|"missile"|"mine")
## to target (CombatShip dict). Mutates target in-place.
## Returns a summary dict: {"damage_dealt", "zone_hit", "summary"}.
static func apply_damage(target: Dictionary, raw_damage: float,
		damage_type: String = "energy") -> Dictionary:

	var remaining: float = raw_damage
	var summary_parts: Array[String] = []

	# ── 1. Shields ────────────────────────────────────────────────────────────
	var shields: float = float(target.get("shields_hp", 0.0))
	if shields > 0.0:
		var absorbed: float = minf(remaining, shields)
		target["shields_hp"] = shields - absorbed
		remaining -= absorbed
		summary_parts.append("shields −%.0f" % absorbed)
		if remaining <= 0.0:
			return _result(raw_damage - remaining, "shields", summary_parts)

	# ── 2. Pick hit zone (biased toward core for beam, random-ish for others) ─
	var zone: String = _pick_zone(target, damage_type)

	# ── 3. Armor DR (data-driven from armor component stats) ─────────────────
	var pre_armor_remaining: float = remaining   # snapshot before armor reduces it
	var armor_zones: Dictionary = (target.get("design", {}) as Dictionary
		).get("armor_zones", {}) as Dictionary
	var stack: Array = armor_zones.get(zone, []) as Array
	for entry_v: Variant in stack:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var comp_id: String = entry.get("comp_id", "") as String
		var layers: int = int(entry.get("layers", 0))
		if comp_id.is_empty() or layers <= 0:
			continue
		var comp: Dictionary = ComponentLibrary.get_component(comp_id)
		if comp.is_empty():
			continue
		var armor_rating: float = float(comp.get("armor_rating", 20.0))
		var resistances: Dictionary = comp.get("resistances", {}) as Dictionary
		var type_resist: float = float(resistances.get(damage_type, 1.0))
		# armor_rating / 500.0 gives DR fraction per layer
		# e.g. neutronium (80) → 0.16/layer × 5 layers × 1.0 resist = 0.80
		var total_dr: float = (armor_rating / 500.0) * float(layers) * type_resist
		var pen: float = remaining * (1.0 - clampf(total_dr, 0.0, 0.85))
		var abs_armor: float = remaining - pen
		if abs_armor > 0.0:
			summary_parts.append("%s(×%d) −%.0f" % [comp.get("name", comp_id), layers, abs_armor])
		remaining = pen

	# ── 3b. Armor penetration effects ───────────────────────────────────────
	# Damage that survives armor rolls to disable a component directly and
	# causes crew casualties, regardless of whether zone HP reaches zero.
	if remaining > 0.0 and pre_armor_remaining > 0.0:
		var pen_ratio: float = remaining / pre_armor_remaining   # 1.0 = no armor
		var zone_hp_max_map: Dictionary = target.get("zone_hp_max", {}) as Dictionary
		var zone_max: float = maxf(float(zone_hp_max_map.get(zone, 1.0)), 1.0)
		# Chance blends how much of the pre-armor damage punched through with
		# how large the hit is relative to the zone's total structure.
		var comp_hit_chance: float = clampf(
				pen_ratio * 0.4 + (remaining / zone_max) * 0.4,
				0.05, PEN_COMP_CHANCE_CAP)
		if randf() < comp_hit_chance:
			var hit_comp: String = _disable_random_component(target, zone)
			if not hit_comp.is_empty():
				summary_parts.append("%s DISABLED" % hit_comp)
		# Crew casualties from blast/fragmentation inside the hull.
		var crew_loss: float = remaining * CREW_LOSS_PER_PEN
		var crew_cur: float = float(target.get("crew_current", 0.0))
		if crew_loss >= 1.0 and crew_cur > 0.0:
			target["crew_current"] = maxf(crew_cur - crew_loss, 0.0)
			summary_parts.append("crew −%.0f" % crew_loss)

	# ── 4. Zone HP ────────────────────────────────────────────────────────────
	var zone_hp: Dictionary = target.get("zone_hp", {}) as Dictionary
	var current_hp: float   = float(zone_hp.get(zone, 0.0))
	var zone_dmg: float     = minf(remaining, current_hp)
	zone_hp[zone]           = current_hp - zone_dmg
	remaining              -= zone_dmg
	summary_parts.append("%s HP −%.0f" % [zone.to_upper(), zone_dmg])

	# ── 5. Spillover to adjacent zones ────────────────────────────────────────
	if remaining > 0.0:
		var spill: float = remaining * SPILLOVER_FRAC
		var adj: String  = _adjacent_zone(zone)
		var adj_hp: float = float(zone_hp.get(adj, 0.0))
		var adj_dmg: float = minf(spill, adj_hp)
		zone_hp[adj] = adj_hp - adj_dmg
		if adj_dmg > 0.0:
			summary_parts.append("%s(spill) −%.0f" % [adj.to_upper(), adj_dmg])

	# ── 6. Component destruction check ───────────────────────────────────────
	if float(zone_hp.get(zone, 0.0)) <= 0.0:
		_destroy_zone_components(target, zone)
		summary_parts.append("%s BREACHED" % zone.to_upper())

	return _result(raw_damage - remaining, zone, summary_parts)


# ── Helpers ───────────────────────────────────────────────────────────────────

static func _pick_zone(target: Dictionary, damage_type: String) -> String:
	var zone_hp: Dictionary = target.get("zone_hp", {}) as Dictionary
	var zones: Array = zone_hp.keys()
	if zones.is_empty():
		return "core"
	# Beam / energy: favour core (centre mass).
	if damage_type == "energy" and zone_hp.has("core"):
		return "core"
	# Otherwise random living zone.
	var living: Array = zones.filter(
		func(z: Variant) -> bool: return float(zone_hp[z]) > 0.0)
	if living.is_empty():
		return zones[0] as String
	return living[randi() % living.size()] as String


static func _adjacent_zone(zone: String) -> String:
	match zone:
		"bow":   return "core"
		"stern": return "core"
		_:       return "bow"   # core spills to bow


static func _destroy_zone_components(target: Dictionary, zone: String) -> void:
	var design: Dictionary = target.get("design", {}) as Dictionary
	var comps: Array       = design.get("components", []) as Array
	for entry_v: Variant in comps:
		var entry: Dictionary = entry_v as Dictionary
		if entry.get("zone", "") == zone:
			entry["destroyed"] = true
			entry.erase("disabled")   # destroyed supersedes disabled


## Pick a random non-destroyed, non-disabled component in the zone and mark it
## disabled.  Returns the component name (for log), or "" if none available.
static func _disable_random_component(target: Dictionary, zone: String) -> String:
	var design: Dictionary = target.get("design", {}) as Dictionary
	var comps: Array = design.get("components", []) as Array
	var candidates: Array = []
	for entry_v: Variant in comps:
		var entry: Dictionary = entry_v as Dictionary
		if entry.get("zone", "") == zone \
				and not bool(entry.get("destroyed", false)) \
				and not bool(entry.get("disabled", false)):
			candidates.append(entry)
	if candidates.is_empty():
		return ""
	var hit: Dictionary = candidates[randi() % candidates.size()] as Dictionary
	hit["disabled"] = true
	# Prefer a descriptive name; fall back to comp_id.
	var comp_data: Dictionary = ComponentLibrary.get_component(
			hit.get("comp_id", "") as String)
	return comp_data.get("name", hit.get("comp_id", "component")) as String


static func _result(dealt: float, zone: String, parts: Array) -> Dictionary:
	return {
		"damage_dealt": dealt,
		"zone_hit":     zone,
		"summary":      "  ".join(parts),
	}

