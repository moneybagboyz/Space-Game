class_name AIOrderIssuer
extends RefCounted

## Generates orders for all ships on one side each turn.
##
## Usage:
##   var orders = AIOrderIssuer.generate_orders(state, "enemy")
##   simulator.submit_orders("enemy", orders)
##
## Returns a Dictionary: { ship_id → order_dict }
## where order_dict matches CombatSimulator's expected format:
##   { "type": "attack",  "target_id": "<id>" }
##   { "type": "evade" }
##   { "type": "repair" }
##   { "type": "hold" }


const RETREAT_HP_FRAC  := 0.30   # retreat below this total-HP fraction
const FOCUS_FIRE       := true   # all ships pile onto the weakest target


## Entry point.  `state` is the dict exposed by CombatSimulator.get_state().
static func generate_orders(state: Dictionary, side: String) -> Dictionary:
	var ships: Dictionary  = state.get("ships", {}) as Dictionary
	var orders: Dictionary = {}

	var friendlies: Array  = _ships_on_side(ships, side)
	var enemies: Array     = _ships_on_side(ships, _other_side(side))

	# Nothing to shoot — hold everything.
	if enemies.is_empty():
		for ship_v: Variant in friendlies:
			var ship: Dictionary = ship_v as Dictionary
			orders[ship.get("ship_id", "")] = {"type": "hold"}
		return orders

	# Choose a primary target (lowest HP fraction among living enemies).
	var primary: Dictionary = _weakest(enemies)

	for ship_v: Variant in friendlies:
		var ship: Dictionary = ship_v as Dictionary
		var sid: String      = ship.get("ship_id", "") as String

		# ── Retreat: HP very low ──────────────────────────────────────────
		if _hp_frac(ship) < RETREAT_HP_FRAC:
			orders[sid] = {"type": "evade"}
			continue

		# ── Repair: significant hull damage and DCS fitted ─────────────────
		if _should_repair(ship):
			orders[sid] = {"type": "repair"}
			continue

		# ── Attack: fire on primary target ────────────────────────────────
		orders[sid] = {"type": "attack", "target_id": primary.get("ship_id", "") as String}

	return orders


# ── Helpers ───────────────────────────────────────────────────────────────────

static func _ships_on_side(ships: Dictionary, side: String) -> Array:
	var out: Array = []
	for v: Variant in ships.values():
		var s: Dictionary = v as Dictionary
		if s.get("side", "") == side and not bool(s.get("is_destroyed", false)):
			out.append(s)
	return out


static func _other_side(side: String) -> String:
	return "player" if side == "enemy" else "enemy"


static func _weakest(ships: Array) -> Dictionary:
	var best: Dictionary    = ships[0] as Dictionary
	var best_frac: float    = _hp_frac(best)
	for i: int in range(1, ships.size()):
		var s: Dictionary = ships[i] as Dictionary
		var f: float      = _hp_frac(s)
		if f < best_frac:
			best      = s
			best_frac = f
	return best


static func _hp_frac(ship: Dictionary) -> float:
	var zone_hp:     Dictionary = ship.get("zone_hp", {})     as Dictionary
	var zone_hp_max: Dictionary = ship.get("zone_hp_max", {}) as Dictionary
	var total: float = 0.0
	var max_v: float = 0.0
	for k: Variant in zone_hp.keys():
		total += float(zone_hp[k])
		max_v += float(zone_hp_max.get(k, 1.0))
	return (total / max_v) if max_v > 0.0 else 0.0


## Repair if: has DCS component AND hull HP is below 60% in any zone.
static func _should_repair(ship: Dictionary) -> bool:
	var stats: Dictionary = (ship.get("design", {}) as Dictionary).get("cached_stats", {}) as Dictionary
	if not bool(stats.get("has_dcs", false)):
		return false
	var zone_hp:     Dictionary = ship.get("zone_hp", {})     as Dictionary
	var zone_hp_max: Dictionary = ship.get("zone_hp_max", {}) as Dictionary
	for k: Variant in zone_hp.keys():
		var frac: float = float(zone_hp[k]) / maxf(1.0, float(zone_hp_max.get(k, 1.0)))
		if frac < 0.60:
			return true
	return false

