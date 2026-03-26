class_name HitCalculator
extends RefCounted
## HitCalculator — static hit probability formula.
## Formula factors:
##   base_accuracy  : fire control skill (0.0–1.0)
##   range_falloff  : 1 - (range / max_range)^2  (squared falloff)
##   evasion_penalty: 0.35 if target is evading, else 0.0
##   ew_modifier    : attacker EW strength − defender ECM strength (clamped ±0.20)
##   crew_efficiency: crew_current / crew_max  (below 0.5 → accuracy degrades)
##
## Final = clamp(base × falloff × crew_eff − evasion + ew_mod, 0.05, 0.95)

const BASE_ACCURACY: float = 0.75   # base hit chance at point-blank with FC
const MIN_CHANCE:    float = 0.05
const MAX_CHANCE:    float = 0.95
const EVASION_PENALTY: float = 0.35


## Returns hit probability [0.05 – 0.95].
## attacker / target are CombatShip dicts from CombatSimulator.
## weapon_comp is the component dict for the firing weapon.
## range_km is current distance between ships.
static func calc_hit_chance(attacker: Dictionary, target: Dictionary,
		weapon_comp: Dictionary, range_km: float) -> float:

	# ── Fire control base ────────────────────────────────────────────────────
	var a_stats: Dictionary = (attacker.get("design", {}) as Dictionary
		).get("cached_stats", {}) as Dictionary
	var fc_count: int = int(a_stats.get("fc_count", 0))
	var base: float   = BASE_ACCURACY if fc_count > 0 else BASE_ACCURACY * 0.55

	# ── Range falloff ────────────────────────────────────────────────────────
	var max_range: float = float(weapon_comp.get("range_km", 100000.0))
	var range_frac: float = clampf(range_km / max(max_range, 1.0), 0.0, 1.0)
	var falloff: float = 1.0 - (range_frac * range_frac)   # quadratic

	# ── Crew efficiency ──────────────────────────────────────────────────────
	var crew_cur: float = float(attacker.get("crew_current", 1.0))
	var crew_max: float = maxf(float(attacker.get("crew_max", 1.0)), 1.0)
	var crew_eff: float = clampf(crew_cur / crew_max, 0.1, 1.0)
	# Smooth penalty below 50% crew.
	if crew_eff < 0.5:
		crew_eff = 0.5 * (crew_eff / 0.5)   # linear collapse to 0 at 0% crew

	# ── Evasion ──────────────────────────────────────────────────────────────
	var evasion: float = EVASION_PENALTY if bool(target.get("is_evading", false)) else 0.0

	# ── Electronic warfare modifier ──────────────────────────────────────────
	var t_stats: Dictionary = (target.get("design", {}) as Dictionary
		).get("cached_stats", {}) as Dictionary
	var ew_str: float  = float(a_stats.get("ew_strength", 0.0))
	var ecm_str: float = float(t_stats.get("ecm_strength", 0.0))
	var ew_mod: float  = clampf((ew_str - ecm_str) / 100.0, -0.20, 0.20)

	# ── Thermal signature bonus (large/hot ships easier to hit) ──────────────
	var t_thermal: float = float(t_stats.get("total_thermal", 0.0))
	var thermal_bonus: float = clampf((t_thermal - 300.0) / 3000.0, 0.0, 0.15)

	var chance: float = base * falloff * crew_eff - evasion + ew_mod + thermal_bonus
	return clampf(chance, MIN_CHANCE, MAX_CHANCE)

