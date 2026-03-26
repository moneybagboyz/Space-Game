class_name CombatSimulator
extends RefCounted
## CombatSimulator — WeGo turn resolution engine.
## One instance lives for the duration of a battle.
## Usage:
##   var sim := CombatSimulator.new()
##   sim.init(player_fleet_dict, enemy_fleet_dict)
##   # Each WeGo turn:
##   sim.submit_orders(orders_array)   # player submits
##   var log := sim.resolve_turn()     # returns Array[String] of log lines
##   var state := sim.get_state()      # current CombatState dict

# ── Order structure ──────────────────────────────────────────────────────────
# {
#   "ship_id":    String,
#   "type":       "move" | "attack" | "evade" | "repair" | "hold",
#   "target_id":  String   (attack only),
#   "move_vec":   Vector2  (move only, km),
# }

# ── CombatState ──────────────────────────────────────────────────────────────
# {
#   "turn":        int,
#   "ships":       Dictionary  ship_id → CombatShip dict (see _make_combat_ship)
#   "log":         Array[String]
#   "finished":    bool,
#   "victor":      String  ("player" | "enemy" | "draw" | "")
# }

var _state: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _missile_mgr: MissileManager = MissileManager.new()


# ── Init ──────────────────────────────────────────────────────────────────────

func init(player_fleet: Dictionary, enemy_fleet: Dictionary) -> void:
	_rng.randomize()
	_missile_mgr = MissileManager.new()
	_state = {
		"turn":     0,
		"ships":    {},
		"log":      [],
		"finished": false,
		"victor":   "",
	}
	_ingest_fleet(player_fleet, "player")
	_ingest_fleet(enemy_fleet,  "enemy")


func _ingest_fleet(fleet: Dictionary, side: String) -> void:
	var slots: Array = fleet.get("ships", []) as Array
	var idx: int = 0
	for slot_v: Variant in slots:
		var slot: Dictionary = slot_v as Dictionary
		var design: Dictionary = ShipSaveLoad.load_design(
			slot.get("design_id", "") as String) as Dictionary
		if design.is_empty():
			continue
		var count: int = int(slot.get("count", 1))
		for i: int in range(count):
			var ship_id: String = "%s_%s_%d" % [side, slot.get("design_id", "ship"), idx]
			(_state["ships"] as Dictionary)[ship_id] = _make_combat_ship(ship_id, design, side)
			idx += 1


func _make_combat_ship(ship_id: String, design: Dictionary, side: String) -> Dictionary:
	var stats: Dictionary = design.get("cached_stats", {}) as Dictionary
	# Build zone HP map.
	var zone_hp: Dictionary = {}
	for z_v: Variant in (stats.get("zone_hp", {}) as Dictionary).keys():
		var z: String = z_v as String
		zone_hp[z] = float((stats.get("zone_hp", {}) as Dictionary)[z])

	return {
		"ship_id":       ship_id,
		"name":          design.get("name", ship_id) as String,
		"side":          side,
		"design":        design,
		"zone_hp":       zone_hp,
		"zone_hp_max":   zone_hp.duplicate(),
		"shields_hp":    float(stats.get("shields_hp", 0.0)),
		"shields_max":   float(stats.get("shields_hp", 0.0)),
		"crew_current":  float(stats.get("total_crew_req", 1.0)),
		"crew_max":      float(stats.get("total_crew_req", 1.0)),
		"power_current": float(stats.get("power_surplus", 0.0)),
		"speed_kms":     float(stats.get("speed_kms", 0.0)),
		"position_km":   Vector2.ZERO,
		"is_evading":    false,
		"is_destroyed":  false,
		"order":         {},
	}


# ── Order submission ──────────────────────────────────────────────────────────

## Set player orders for this turn. AI orders are generated automatically.
func submit_orders(orders: Array) -> void:
	for o_v: Variant in orders:
		var o: Dictionary = o_v as Dictionary
		var sid: String = o.get("ship_id", "") as String
		var ships: Dictionary = _state["ships"] as Dictionary
		if ships.has(sid):
			(ships[sid] as Dictionary)["order"] = o
	_generate_ai_orders()


func _generate_ai_orders() -> void:
	var ships: Dictionary = _state["ships"] as Dictionary
	var ai_orders: Dictionary = AIOrderIssuer.generate_orders(_state, "enemy")
	for sid_v: Variant in ai_orders.keys():
		var sid: String = sid_v as String
		if not ships.has(sid):
			continue
		var ship: Dictionary = ships[sid] as Dictionary
		if bool(ship.get("is_destroyed", false)):
			continue
		ship["order"] = ai_orders[sid] as Dictionary


# ── Resolution ────────────────────────────────────────────────────────────────

## Resolve one full WeGo turn. Returns the log lines for this turn.
func resolve_turn() -> Array:
	if bool(_state.get("finished", false)):
		return []

	var turn: int = int(_state.get("turn", 0)) + 1
	_state["turn"] = turn
	var turn_log: Array[String] = []
	turn_log.append("═══ TURN %d ═══" % turn)

	var ships: Dictionary = _state["ships"] as Dictionary

	# Phase 1 — Movement.
	for sid_v: Variant in ships.keys():
		var sid: String = sid_v as String
		var ship: Dictionary = ships[sid] as Dictionary
		if bool(ship.get("is_destroyed", false)):
			continue
		var order: Dictionary = ship.get("order", {}) as Dictionary
		ship["is_evading"] = order.get("type", "") == "evade"
		if order.get("type", "") == "move":
			var mv: Vector2 = order.get("move_vec", Vector2.ZERO) as Vector2
			var max_dist: float = float(ship.get("speed_kms", 0.0))
			if mv.length() > max_dist:
				mv = mv.normalized() * max_dist
			ship["position_km"] = (ship.get("position_km", Vector2.ZERO) as Vector2) + mv

	# Phase 2 — Weapons fire (all weapon categories).
	for sid_v: Variant in ships.keys():
		var sid: String = sid_v as String
		var ship: Dictionary = ships[sid] as Dictionary
		if bool(ship.get("is_destroyed", false)):
			continue
		var order: Dictionary = ship.get("order", {}) as Dictionary
		if order.get("type", "") != "attack":
			continue
		var target_id: String = order.get("target_id", "") as String
		if not ships.has(target_id):
			continue
		var target: Dictionary = ships[target_id] as Dictionary
		if bool(target.get("is_destroyed", false)):
			continue

		var fire_log: Array = _fire_weapons(ship, target)
		turn_log.append_array(fire_log)

	# Phase 2b — Advance missiles in flight.
	var msl_log: Array = _missile_mgr.step_missiles(ships)
	turn_log.append_array(msl_log)

	# Phase 3 — Repair ticks (if order == "repair").
	for sid_v: Variant in ships.keys():
		var sid: String = sid_v as String
		var ship: Dictionary = ships[sid] as Dictionary
		if bool(ship.get("is_destroyed", false)):
			continue
		if (ship.get("order", {}) as Dictionary).get("type", "") == "repair":
			_tick_repair(ship)

	# Phase 4 — Destruction checks.
	for sid_v: Variant in ships.keys():
		var ship: Dictionary = (ships[sid_v as String]) as Dictionary
		if bool(ship.get("is_destroyed", false)):
			continue
		if _total_hp(ship) <= 0.0:
			ship["is_destroyed"] = true
			turn_log.append("  !! %s DESTROYED !!" % (ship.get("name", "?") as String).to_upper())

	# Clear orders.
	for sid_v: Variant in ships.keys():
		(ships[sid_v as String] as Dictionary)["order"] = {}

	# Victory check.
	_check_victory(turn_log)

	var log_arr: Array = _state.get("log", []) as Array
	log_arr.append_array(turn_log)
	return turn_log


# ── Weapons fire ──────────────────────────────────────────────────────────────

func _fire_weapons(attacker: Dictionary, target: Dictionary) -> Array:
	var fire_log: Array[String] = []
	var design: Dictionary  = attacker.get("design", {}) as Dictionary
	var comps: Array        = design.get("components", []) as Array

	var range_km: float = ((attacker.get("position_km", Vector2.ZERO) as Vector2)
		.distance_to(target.get("position_km", Vector2.ZERO) as Vector2))

	var a_name: String = (attacker.get("name", "?") as String).to_upper()
	var t_name: String = (target.get("name", "?") as String).to_upper()

	for entry_v: Variant in comps:
		var entry: Dictionary = entry_v as Dictionary
		if bool(entry.get("destroyed", false)) or bool(entry.get("disabled", false)):
			continue   # destroyed/disabled components don't fire
		var comp: Dictionary = ComponentLibrary.get_component(
			entry.get("component_id", "") as String) as Dictionary
		var cat: String   = comp.get("category", "") as String
		var wtype: String = comp.get("weapon_type", "") as String

		if not cat.begins_with("weapon"):
			continue

		var w_range: float = float(comp.get("range_km", 100000.0))
		if range_km > w_range:
			fire_log.append("  %s → %s: OUT OF RANGE (%.0fkm / max %.0fkm)" % [
				a_name, t_name, range_km, w_range])
			continue

		# ── Missile weapons — spawn in-flight, resolve later ──────────────
		if cat == "weapons_missiles":
			var msl_barrels: int = int(comp.get("barrel_count", 1))
			for _i: int in range(msl_barrels):
				_missile_mgr.spawn(comp, attacker, target)
			fire_log.append("  %s launches %d %s" % [a_name, msl_barrels, wtype.to_upper()])
			continue

		# ── Kinetic + energy — resolve immediately ────────────────────────
		var hit_chance: float = HitCalculator.calc_hit_chance(attacker, target, comp, range_km)
		var roll: float       = _rng.randf()
		if roll > hit_chance:
			fire_log.append("  %s fires %s → MISS (%.0f%%)" % [
				a_name, wtype.to_upper(), hit_chance * 100.0])
			continue

		var barrels: int    = int(comp.get("barrel_count", 1))
		var base_dmg: float = float(comp.get("damage_per_shot", 10.0)) * barrels
		var dmg_type: String = "kinetic" if cat == "weapons_kinetic" else "energy"
		var dmg_result: Dictionary = DamageResolver.apply_damage(target, base_dmg, dmg_type)
		fire_log.append("  %s fires %s → HIT %s  %s" % [
			a_name, wtype.to_upper(), t_name,
			dmg_result.get("summary", "") as String])

		# Crew casualties on zone breach.
		if (dmg_result.get("summary", "") as String).contains("BREACHED"):
			_apply_crew_casualty(target, fire_log)
	return fire_log


## Roll for crew casualties when a zone is breached.
func _apply_crew_casualty(ship: Dictionary, lines: Array) -> void:
	var crew: float    = float(ship.get("crew_current", 0.0))
	if crew <= 0.0:
		return
	# Lose 3–12% of current crew on a breach.
	var loss_frac: float = 0.03 + _rng.randf() * 0.09
	var loss: float      = maxf(1.0, crew * loss_frac)
	ship["crew_current"] = maxf(0.0, crew - loss)
	lines.append("    %s crew casualties: %.0f lost (%.0f remaining)" % [
		(ship.get("name", "?") as String).to_upper(), loss,
		float(ship["crew_current"])])


# ── Repair tick ───────────────────────────────────────────────────────────────

func _tick_repair(ship: Dictionary) -> void:
	# Restore 2% of max HP per zone per repair turn (requires DCS component).
	var design: Dictionary = ship.get("design", {}) as Dictionary
	var stats: Dictionary  = design.get("cached_stats", {}) as Dictionary
	if not bool(stats.get("has_dcs", false)):
		return
	var zone_hp: Dictionary     = ship.get("zone_hp", {}) as Dictionary
	var zone_hp_max: Dictionary = ship.get("zone_hp_max", {}) as Dictionary
	for z_v: Variant in zone_hp.keys():
		var z: String = z_v as String
		var current: float = float(zone_hp[z])
		var maximum: float = float(zone_hp_max.get(z, current))
		zone_hp[z] = minf(current + maximum * 0.02, maximum)


# ── Helpers ───────────────────────────────────────────────────────────────────

func _total_hp(ship: Dictionary) -> float:
	var total: float = 0.0
	for v: Variant in (ship.get("zone_hp", {}) as Dictionary).values():
		total += float(v)
	return total


func _living_side(side: String) -> Array:
	var result: Array = []
	for sid_v: Variant in (_state.get("ships", {}) as Dictionary).keys():
		var sid: String = sid_v as String
		var ship: Dictionary = (_state["ships"] as Dictionary)[sid] as Dictionary
		if ship.get("side", "") == side and not bool(ship.get("is_destroyed", false)):
			result.append(sid)
	return result


func _nearest_ship(from_ship: Dictionary, candidate_ids: Array) -> String:
	var best_id: String = ""
	var best_dist: float = INF
	var from_pos: Vector2 = from_ship.get("position_km", Vector2.ZERO) as Vector2
	for cid_v: Variant in candidate_ids:
		var cid: String = cid_v as String
		var c: Dictionary = (_state["ships"] as Dictionary)[cid] as Dictionary
		var dist: float = from_pos.distance_to(c.get("position_km", Vector2.ZERO) as Vector2)
		if dist < best_dist:
			best_dist = dist
			best_id   = cid
	return best_id


func _check_victory(turn_log: Array) -> void:
	var p_alive: int = _living_side("player").size()
	var e_alive: int = _living_side("enemy").size()
	if p_alive == 0 and e_alive == 0:
		_state["finished"] = true
		_state["victor"]   = "draw"
		turn_log.append("═══ BATTLE ENDS — MUTUAL DESTRUCTION ═══")
	elif p_alive == 0:
		_state["finished"] = true
		_state["victor"]   = "enemy"
		turn_log.append("═══ BATTLE ENDS — ENEMY VICTORIOUS ═══")
	elif e_alive == 0:
		_state["finished"] = true
		_state["victor"]   = "player"
		turn_log.append("═══ BATTLE ENDS — PLAYER VICTORIOUS ═══")


## Returns a read-only snapshot of the current combat state.
func get_state() -> Dictionary:
	return _state.duplicate(true)
