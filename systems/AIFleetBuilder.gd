class_name AIFleetBuilder
extends RefCounted
## AIFleetBuilder — generates an enemy fleet to a credit budget.
## Usage:
##   var ai := AIFleetBuilder.new()
##   var fleet := ai.build(budget_credits, difficulty, player_fleet)
## Returns a Dictionary matching FleetBuilder's _fleet structure so it can be
## loaded with FleetBuilder.load_fleet() or used directly in combat.

# ── Difficulty presets ────────────────────────────────────────────────────────
# Controls how close the AI spends to its budget and how it weights roles.
const DIFFICULTY: Dictionary = {
	"easy":   {"spend_frac": 0.70, "escort_ratio": 0.20, "carrier_ratio": 0.00},
	"normal": {"spend_frac": 0.85, "escort_ratio": 0.30, "carrier_ratio": 0.10},
	"hard":   {"spend_frac": 0.95, "escort_ratio": 0.35, "carrier_ratio": 0.15},
	"elite":  {"spend_frac": 1.00, "escort_ratio": 0.40, "carrier_ratio": 0.20},
}

# Role assignment thresholds by auto_label tonnage bracket.
# Ships below ESCORT_TONNAGE are assigned "screen"; above CAPITAL_TONNAGE = "capital".
const ESCORT_TONNAGE:  float = 2000.0
const CAPITAL_TONNAGE: float = 50000.0


# ── Public ────────────────────────────────────────────────────────────────────

## Build a fleet dict.
## budget_credits : total credits available.
## difficulty     : "easy" | "normal" | "hard" | "elite"
## player_fleet   : optional Array of expanded ship dicts (from FleetBuilder.get_expanded_ships())
##                  used to soft-counter the player's composition.
## Returns a fleet dict or {} on failure (no saved designs found).
func build(budget_credits: float, difficulty: String = "normal",
		player_fleet: Dictionary = {}) -> Dictionary:

	var preset: Dictionary = (DIFFICULTY.get(difficulty, DIFFICULTY["normal"]) as Dictionary)
	var spend_cap: float   = budget_credits * float(preset["spend_frac"])

	# Load all available saved designs sorted cheapest-first.
	var roster: Array = _load_roster()
	if roster.is_empty():
		push_warning("AIFleetBuilder.build: no saved ship designs found")
		return {}

	# Expand player fleet ships for counter-weight analysis.
	var player_ships: Array = _expand_fleet_ships(player_fleet)

	# Analyse player fleet to pick counter-weights.
	var player_has_missiles: bool  = _player_has_trait(player_ships, "has_missile_weapons")
	var _player_has_carriers: bool = _player_has_trait(player_ships, "has_hangar")
	var player_avg_tonnage: float  = _player_avg_tonnage(player_ships)

	# Budget allocation by role.
	var escort_budget: float  = spend_cap * float(preset["escort_ratio"])
	var carrier_budget: float = spend_cap * float(preset["carrier_ratio"])
	var line_budget: float    = spend_cap - escort_budget - carrier_budget

	var ships: Array = []
	var spent: float = 0.0

	# Fill line ships first (biggest bang for buck).
	var line_candidates: Array = _filter_by_role(roster, "line", player_avg_tonnage)
	spent += _fill_slots(ships, line_candidates, line_budget, "line")

	# Fill escort / screen ships.
	var escort_candidates: Array = _filter_by_role(roster, "screen", 0.0)
	spent += _fill_slots(ships, escort_candidates, escort_budget, "screen")

	# Fill carriers if budget allows.
	if carrier_budget > 0.0:
		var carrier_candidates: Array = _filter_by_role(roster, "carrier", 0.0)
		spent += _fill_slots(ships, carrier_candidates, carrier_budget, "carrier")

	# If player has strong CIWS / point-defence, bias toward kinetic.
	# (Just role-tag adjustment — combat resolver reads roles.)
	if player_has_missiles:
		_bias_roles(ships, roster, "anti_missile")

	var fleet_id: String = "ai_fleet_%d" % Time.get_ticks_msec()
	return {
		"fleet_id":    fleet_id,
		"name":        "Enemy Fleet [%s]" % difficulty.to_upper(),
		"budget":      budget_credits,
		"ships":       ships,
		"cached_cost": spent,
	}


# ── Private helpers ───────────────────────────────────────────────────────────

## Expand fleet dict ships into [{design, count, role}] with full design dicts loaded.
func _expand_fleet_ships(fleet: Dictionary) -> Array:
	var result: Array = []
	for entry_v: Variant in (fleet.get("ships", []) as Array):
		var entry: Dictionary = entry_v as Dictionary
		var design: Dictionary = ShipSaveLoad.load_design(entry.get("design_id", "") as String)
		if design.is_empty():
			continue
		result.append({
			"design": design,
			"count":  entry.get("count", 1),
			"role":   entry.get("role", "line"),
		})
	return result


## Load all saved player designs as roster entries {design, cost, label}.
func _load_roster() -> Array:
	var summaries: Array = ShipSaveLoad.list_designs()
	var result: Array = []
	for s_v: Variant in summaries:
		var s: Dictionary = s_v as Dictionary
		var design: Dictionary = ShipSaveLoad.load_design(s.get("design_id", "") as String)
		if design.is_empty():
			continue
		var stats: Dictionary = design.get("cached_stats", {}) as Dictionary
		result.append({
			"design_id": s.get("design_id", "") as String,
			"cost":      float(stats.get("total_cost_credits", 0.0)),
			"tonnage":   float(stats.get("total_tonnage", 0.0)),
			"label":     stats.get("auto_label", "unknown") as String,
		})
	# Sort cheapest first so we can pack in as many ships as possible.
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["cost"]) < float(b["cost"]))
	return result


## Filter roster to designs appropriate for a given role.
func _filter_by_role(roster: Array, role: String, ref_tonnage: float) -> Array:
	match role:
		"screen":
			return roster.filter(
				func(e: Dictionary) -> bool: return float(e["tonnage"]) < ESCORT_TONNAGE)
		"carrier":
			return roster.filter(
				func(e: Dictionary) -> bool: return float(e["tonnage"]) >= CAPITAL_TONNAGE)
		"line":
			# Prefer ships near the player's average tonnage (±50%) for a fair fight.
			if ref_tonnage > 0.0:
				var lo: float = ref_tonnage * 0.5
				var hi: float = ref_tonnage * 1.5
				var filtered: Array = roster.filter(
					func(e: Dictionary) -> bool:
						var t: float = float(e["tonnage"])
						return t >= lo and t <= hi)
				if not filtered.is_empty():
					return filtered
			# Fall back to any mid-range design.
			return roster.filter(
				func(e: Dictionary) -> bool:
					var t: float = float(e["tonnage"])
					return t >= ESCORT_TONNAGE and t < CAPITAL_TONNAGE)
		_:
			return roster.duplicate()


## Greedily fill ship slots from candidates within a sub-budget.
## Returns credits actually spent.
func _fill_slots(ships: Array, candidates: Array, sub_budget: float, role: String) -> float:
	if candidates.is_empty() or sub_budget <= 0.0:
		return 0.0

	var spent: float = 0.0
	var idx: int = 0
	# Round-robin through candidates to get variety.
	var max_iter: int = 40   # safety cap
	var iter: int = 0

	while spent < sub_budget and iter < max_iter:
		var entry: Dictionary = candidates[idx % candidates.size()] as Dictionary
		var cost: float = float(entry["cost"])
		if cost <= 0.0 or spent + cost > sub_budget:
			idx += 1
			iter += 1
			continue

		# Check if already in ships list — increment count.
		var did_add: bool = false
		var design_id: String = entry["design_id"] as String
		for slot_v: Variant in ships:
			var slot: Dictionary = slot_v as Dictionary
			if slot.get("design_id", "") == design_id:
				slot["count"] = int(slot["count"]) + 1
				did_add = true
				break
		if not did_add:
			ships.append({"design_id": design_id, "count": 1, "role": role})

		spent += cost
		idx   += 1
		iter  += 1

	return spent


## Attempt to add an anti-missile screen role if player has lots of missiles.
func _bias_roles(ships: Array, roster: Array, bias_role: String) -> void:
	# Find cheapest escort-class design and add one more if not already present.
	var escorts: Array = _filter_by_role(roster, "screen", 0.0)
	if escorts.is_empty():
		return
	var cheapest: Dictionary = escorts[0] as Dictionary
	var design_id: String = cheapest["design_id"] as String
	for slot_v: Variant in ships:
		var slot: Dictionary = slot_v as Dictionary
		if slot.get("design_id", "") == design_id:
			slot["role"] = bias_role
			return
	ships.append({"design_id": design_id, "count": 1, "role": bias_role})


func _player_has_trait(player_fleet: Array, trait_key: String) -> bool:
	for entry_v: Variant in player_fleet:
		var entry: Dictionary = entry_v as Dictionary
		var stats: Dictionary = (entry.get("design", {}) as Dictionary).get("cached_stats", {}) as Dictionary
		if bool(stats.get(trait_key, false)):
			return true
	return false


func _player_avg_tonnage(player_fleet: Array) -> float:
	if player_fleet.is_empty():
		return 0.0
	var total: float = 0.0
	var count: int = 0
	for entry_v: Variant in player_fleet:
		var entry: Dictionary = entry_v as Dictionary
		var stats: Dictionary = (entry.get("design", {}) as Dictionary).get("cached_stats", {}) as Dictionary
		total += float(stats.get("total_tonnage", 0.0)) * int(entry.get("count", 1))
		count += int(entry.get("count", 1))
	return total / max(count, 1)
