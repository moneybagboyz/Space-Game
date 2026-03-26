class_name MissileManager
extends RefCounted
## MissileManager — tracks all missiles in flight for one battle.
## Owned by CombatSimulator. Call step_missiles() once per turn resolution.
## Missiles travel at their speed_kms per turn; CIWS intercept is resolved
## before impact; surviving missiles detonate via DamageResolver.
##
## Missile dict structure:
## {
##   "missile_id":  String,
##   "owner_id":    String,   # firing ship_id
##   "target_id":  String,
##   "position_km": Vector2,
##   "speed_kms":   float,    # km per turn
##   "damage":      float,
##   "agility":     float,    # 0.0–1.0 — harder to intercept
##   "ecm_mod":     float,    # electronic countermeasure strength 0.0–1.0
##   "turns_left":  int,      # turns until self-destruct
## }

const MAX_TURNS: int = 8    # missiles self-destruct after this many turns

var _missiles: Array = []    # Array[Dictionary]
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


# ── Public API ────────────────────────────────────────────────────────────────

## Spawn a new missile from a weapon component entry.
## comp_dict: the weapon component dict (from ComponentLibrary).
## owner_ship / target_ship: CombatShip dicts (positions read from them).
func spawn(comp_dict: Dictionary, owner_ship: Dictionary, target_ship: Dictionary) -> void:
	var mid: String = "msl_%d_%d" % [
		Time.get_ticks_msec(), randi() % 9999]

	# Derive stats from component; fall back to sensible defaults.
	var damage: float  = float(comp_dict.get("damage_per_shot", 45.0))
	var agility: float = float(comp_dict.get("agility", 0.7))
	var ecm: float     = float(comp_dict.get("ecm_mod", 0.0))
	var range_km: float = float(comp_dict.get("range_km", 500000.0))
	# Speed: derive from range / (MAX_TURNS * 0.6) so missiles arrive in ~60% of max turns.
	var speed: float   = range_km / (MAX_TURNS * 0.6)

	_missiles.append({
		"missile_id":  mid,
		"owner_id":    owner_ship.get("ship_id", "") as String,
		"target_id":   target_ship.get("ship_id", "") as String,
		"position_km": (owner_ship.get("position_km", Vector2.ZERO) as Vector2),
		"speed_kms":   speed,
		"damage":      damage,
		"agility":     agility,
		"ecm_mod":     ecm,
		"turns_left":  MAX_TURNS,
	})


## Advance all missiles one turn.
## ships: the full ships dict from CombatSimulator._state.
## Returns Array[String] of log lines from this step.
func step_missiles(ships: Dictionary) -> Array:
	var missile_log: Array[String] = []
	var survived: Array    = []

	for msl_v: Variant in _missiles:
		var msl: Dictionary = msl_v as Dictionary
		msl["turns_left"] = int(msl["turns_left"]) - 1

		# Target still alive?
		var tid: String = msl.get("target_id", "") as String
		if not ships.has(tid) or bool((ships[tid] as Dictionary).get("is_destroyed", false)):
			missile_log.append("  [MSL %s] target gone — self-destruct" % _short_id(msl))
			continue

		var target: Dictionary = ships[tid] as Dictionary
		var t_pos: Vector2     = target.get("position_km", Vector2.ZERO) as Vector2
		var m_pos: Vector2     = msl.get("position_km", Vector2.ZERO) as Vector2
		var dist: float        = m_pos.distance_to(t_pos)
		var speed: float       = float(msl.get("speed_kms", 50000.0))

		# Move toward target.
		if dist > 0.0:
			var dir: Vector2 = (t_pos - m_pos).normalized()
			var move: float  = minf(speed, dist)
			msl["position_km"] = m_pos + dir * move
			dist -= move

		# Impact check.
		if dist <= speed * 0.1:
			# CIWS intercept roll before impact.
			if _ciws_intercept(msl, target):
				missile_log.append("  [MSL %s] INTERCEPTED by CIWS" % _short_id(msl))
				continue

			# Detonate.
			var dmg_result: Dictionary = DamageResolver.apply_damage(
				target, float(msl.get("damage", 45.0)), "missile")
			missile_log.append("  [MSL %s] IMPACT on %s  %s" % [
				_short_id(msl),
				(target.get("name", "?") as String).to_upper(),
				dmg_result.get("summary", "") as String])
			continue

		# Self-destruct timer.
		if int(msl.get("turns_left", 0)) <= 0:
			missile_log.append("  [MSL %s] self-destruct (no intercept)" % _short_id(msl))
			continue

		survived.append(msl)

	_missiles = survived
	return missile_log


## Returns a shallow copy of the in-flight missiles list (for CombatScene rendering).
func get_missiles() -> Array:
	return _missiles.duplicate()


## True if any missiles are still in flight.
func has_active_missiles() -> bool:
	return not _missiles.is_empty()


# ── CIWS intercept ────────────────────────────────────────────────────────────

## Returns true if the target's CIWS shoots down this missile.
func _ciws_intercept(msl: Dictionary, target: Dictionary) -> bool:
	var t_stats: Dictionary = (target.get("design", {}) as Dictionary
		).get("cached_stats", {}) as Dictionary

	# Requires CIWS component (has_ciws flag in cached_stats).
	if not bool(t_stats.get("has_ciws_or_pd", false)):
		return false

	# Base intercept chance modulated by missile agility and ECM.
	var base_intercept: float = 0.55
	var agility_pen: float    = float(msl.get("agility", 0.7)) * 0.4
	var ecm_pen: float        = float(msl.get("ecm_mod", 0.0)) * 0.35
	# Crew efficiency of target affects CIWS performance.
	var crew_cur: float = float(target.get("crew_current", 1.0))
	var crew_max: float = maxf(float(target.get("crew_max", 1.0)), 1.0)
	var crew_eff: float = clampf(crew_cur / crew_max, 0.2, 1.0)

	var chance: float = clampf(
		(base_intercept - agility_pen - ecm_pen) * crew_eff, 0.05, 0.90)
	return _rng.randf() < chance


# ── Utility ───────────────────────────────────────────────────────────────────

static func _short_id(msl: Dictionary) -> String:
	var mid: String = msl.get("missile_id", "?") as String
	return mid.right(6)
