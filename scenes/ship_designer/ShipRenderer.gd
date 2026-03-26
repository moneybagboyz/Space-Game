class_name ShipRenderer
extends Node2D
## ShipRenderer — procedural vector hull renderer.
## Drop this Node2D into HullDiagramView. Call load_ship() to refresh.
## Points in hull_shapes.json are [angle_deg, radius_norm] pairs.

const PX_PER_M: float = 2.0   # designer preview scale; fleet roster uses 0.4

var ship_design: Dictionary = {}
var _zone_tints: Dictionary = {}   # zone_name → 0.0–1.0 health fraction (1.0 = full health)


# ── Public API ────────────────────────────────────────────────────────────────

func load_ship(design: Dictionary) -> void:
	ship_design = design
	_zone_tints = {}
	queue_redraw()


func apply_damage_tint(zone_hp_fractions: Dictionary) -> void:
	_zone_tints = zone_hp_fractions
	queue_redraw()


# ── Geometry helpers ──────────────────────────────────────────────────────────

## Compute physical dimensions from tonnage and hull l/b ratio.
static func compute_dimensions(tonnage: float, l_b_ratio: float = 8.5) -> Dictionary:
	var length_m: float = 4.5 * pow(tonnage, 1.0 / 3.0)
	var beam_m: float   = length_m / l_b_ratio
	return { "length": length_m, "beam": beam_m, "half_length": length_m / 2.0 }


## Convert one [angle_deg, radius_norm] point to screen space.
## angle 0° = bow (+X), 90° = starboard (+Y), 180° = stern (−X).
static func polar_to_screen(angle_deg: float, radius_norm: float,
		half_len: float, beam: float, px_per_m: float) -> Vector2:
	var rad: float = deg_to_rad(angle_deg)
	# X: bow = +, stern = – ; Y: starboard = +, port = –
	return Vector2(
		cos(rad) * radius_norm * half_len * px_per_m,
		sin(rad) * radius_norm * (beam * 0.5) * px_per_m
	)


## Build the full hull polygon from a shape template (starboard + mirrored port).
static func build_hull_poly(template: Dictionary, dims: Dictionary,
		px_per_m: float) -> PackedVector2Array:
	var raw_pts: Array = template.get("points", []) as Array
	var hl: float = dims.half_length
	var bm: float = dims.beam

	# Collect starboard half (angle 0–180)
	var stbd: PackedVector2Array = PackedVector2Array()
	for pt_v: Variant in raw_pts:
		var pt: Array = pt_v as Array
		if pt.size() < 2:
			continue
		var angle: float = float(pt[0])
		var radius: float = float(pt[1])
		if angle <= 180.0:
			stbd.append(polar_to_screen(angle, radius, hl, bm, px_per_m))

	# Mirror for port half (Y negated), reversed to complete the loop
	var result: PackedVector2Array = stbd.duplicate()
	for i: int in range(stbd.size() - 2, 0, -1):
		result.append(Vector2(stbd[i].x, -stbd[i].y))
	return result


## Return summarised turret indicator slots from weapon components.
## Groups by (zone, category) — max MAX_TURRET_SLOTS per zone.
## Each element: { pos: Vector2, count: int, mount_type: String }
const MAX_TURRET_SLOTS: int = 6

static func get_turret_positions(design: Dictionary, dims: Dictionary,
		px_per_m: float) -> Array:
	var comps: Array = design.get("components", []) as Array
	var hl_px: float = dims.half_length * px_per_m
	var beam_px: float = dims.beam * px_per_m

	# First pass — group by (zone, category): { key → {count, mount_type} }
	var groups: Dictionary = {}
	for entry_v: Variant in comps:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var mt: String = str(entry.get("mount_type", ""))
		# Spinals are shown via the centerline; skip them here.
		if mt.is_empty() or mt == "spinal":
			continue
		var comp: Dictionary = ComponentLibrary.get_component(
			entry.get("component_id", "") as String)
		var wcat: String = comp.get("category", "") as String
		if not wcat.begins_with("weapon"):
			continue
		var zone: String = entry.get("zone", "core") as String
		var key: String = zone + "|" + wcat
		if groups.has(key):
			(groups[key] as Dictionary)["count"] = int((groups[key] as Dictionary)["count"]) + 1
		else:
			groups[key] = { "zone": zone, "count": 1, "mount_type": mt }

	# Second pass — assign positions, capped at MAX_TURRET_SLOTS per zone.
	# Slots are arranged vertically, centred on Y=0, clamped inside the hull.
	var zone_slot_idx: Dictionary = {}
	var zone_x: Dictionary = {
		"bow":   hl_px * 0.60,
		"stern": -hl_px * 0.55,
	}
	var y_max: float = beam_px * 0.35
	var slot_step: float = beam_px * 0.28   # spacing between slots

	var result: Array = []
	for key: String in groups.keys():
		var g: Dictionary = groups[key] as Dictionary
		var zone: String = g["zone"] as String
		var slot_idx: int = int(zone_slot_idx.get(zone, 0))
		if slot_idx >= MAX_TURRET_SLOTS:
			continue
		zone_slot_idx[zone] = slot_idx + 1

		var x_pos: float = zone_x.get(zone, -hl_px * 0.10) as float
		# Centre the column: first slot offset = -(n_slots-1)/2 * step (unknown total,
		# so we offset from 0 and clamp — acceptable for ≤6 slots).
		var y_pos: float = (float(slot_idx) - float(mini(groups.size(), MAX_TURRET_SLOTS) - 1) * 0.5) * slot_step
		y_pos = clampf(y_pos, -y_max, y_max)

		result.append({
			"pos":        Vector2(x_pos, y_pos),
			"count":      int(g["count"]),
			"mount_type": g["mount_type"] as String,
		})
	return result


# ── Draw ──────────────────────────────────────────────────────────────────────

func _draw() -> void:
	if ship_design.is_empty():
		_draw_empty_placeholder()
		return

	var style_id: String = ship_design.get("hull_style", "cruiser_classic") as String
	var cached: Dictionary = ship_design.get("cached_stats", {}) as Dictionary
	var tonnage: float     = float(cached.get("total_tonnage", 1000.0))
	var thermal: float     = float(cached.get("total_thermal", 0.0))

	var template: Dictionary = HullShapeLibrary.get_shape(style_id)
	if template.is_empty():
		_draw_empty_placeholder()
		return

	var l_b: float        = float(template.get("l_b_ratio", 8.5))
	var dims: Dictionary  = compute_dimensions(tonnage, l_b)
	var hull: PackedVector2Array = build_hull_poly(template, dims, PX_PER_M)

	if hull.size() < 3:
		_draw_empty_placeholder()
		return

	# ── Hull fill with zone damage tinting ────────────────────────────────
	var core_frac:  float = float(_zone_tints.get("core",  1.0))
	var hull_color: Color = Color("#1A2A1A").lerp(Color("#4A0A0A"), 1.0 - core_frac)
	draw_colored_polygon(hull, hull_color)

	# ── Zone damage arc overlays (bow / stern) ────────────────────────────
	var bow_frac:   float = float(_zone_tints.get("bow",   1.0))
	var stern_frac: float = float(_zone_tints.get("stern", 1.0))
	if bow_frac < 1.0:
		var bow_color: Color = Color(1.0, 0.3, 0.0, (1.0 - bow_frac) * 0.5)
		draw_arc(Vector2(dims.half_length * PX_PER_M * 0.6, 0.0),
				 dims.beam * PX_PER_M * 0.4, deg_to_rad(-60.0), deg_to_rad(60.0), 12, bow_color, 3.0)
	if stern_frac < 1.0:
		var stern_color: Color = Color(1.0, 0.3, 0.0, (1.0 - stern_frac) * 0.5)
		draw_arc(Vector2(-dims.half_length * PX_PER_M * 0.6, 0.0),
				 dims.beam * PX_PER_M * 0.4, deg_to_rad(120.0), deg_to_rad(240.0), 12, stern_color, 3.0)

	# ── Hull outline ──────────────────────────────────────────────────────
	var outline_pts: PackedVector2Array = hull.duplicate()
	outline_pts.append(hull[0])
	draw_polyline(outline_pts, Color("#39FF14"), 1.5)

	# ── Turret indicators (grouped by zone + weapon category) ───────────
	var turret_r: float = dims.beam * PX_PER_M * 0.10
	for slot_v: Variant in get_turret_positions(ship_design, dims, PX_PER_M):
		var slot: Dictionary = slot_v as Dictionary
		var pos: Vector2 = slot["pos"] as Vector2
		var count: int = int(slot["count"])
		var is_fixed: bool = (slot["mount_type"] as String) == "fixed"
		var arc_color: Color = Color("#FF8800") if is_fixed else Color("#00FFFF")
		draw_circle(pos, turret_r, Color("#002200"))
		draw_arc(pos, turret_r, 0.0, TAU, 16, arc_color, 1.0)
		if count > 1:
			var label: String = "%d×" % count
			draw_string(ThemeDB.fallback_font, pos + Vector2(-turret_r * 0.9, turret_r * 0.4),
					label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#39FF14"))

	# ── Thermal halo at stern ─────────────────────────────────────────────
	if thermal > 0.0:
		var halo_r: float    = dims.beam * PX_PER_M * clampf(thermal / 3000.0, 0.08, 1.2)
		var stern_pos: Vector2 = Vector2(-dims.half_length * PX_PER_M * 0.95, 0.0)
		draw_arc(stern_pos, halo_r, deg_to_rad(120.0), deg_to_rad(240.0),
				 16, Color(1.0, 0.4, 0.0, 0.35), halo_r * 0.5)

	# ── Spinal weapon centerline ──────────────────────────────────────────
	var comps: Array = ship_design.get("components", []) as Array
	var has_spinal: bool = comps.any(
		func(c: Variant) -> bool: return (c as Dictionary).get("mount_type", "") == "spinal")
	if has_spinal:
		draw_line(Vector2(dims.half_length * PX_PER_M, 0.0),
				  Vector2(0.0, 0.0), Color("#00FFFF"), 1.5)


func _draw_empty_placeholder() -> void:
	draw_rect(Rect2(-40.0, -15.0, 80.0, 30.0), Color("#0A1A0A"), true)
	draw_rect(Rect2(-40.0, -15.0, 80.0, 30.0), Color("#39FF14"), false, 1.0)

