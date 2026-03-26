class_name StatsReadoutPanel
extends Control
## StatsReadoutPanel — terminal-style live stat display.
## Scene tree expects a single RichTextLabel child named "Output".
## Call update_stats(cached_stats, validation_msgs) after every design change.

const COL_W: int = 18   # left-column label width for padding

@onready var _output: RichTextLabel = $Output

## Refresh the panel from a cached_stats dict + optional validator messages.
func update_stats(stats: Dictionary, validation_msgs: Array = []) -> void:
	_output.clear()
	if stats.is_empty():
		_output.append_text("[color=#39FF14]NO DESIGN LOADED[/color]")
		return

	var lines: Array[String] = []

	# ── Identity ─────────────────────────────────────────────────────────
	var label: String  = stats.get("auto_label", "UNKNOWN") as String
	var name_str: String = stats.get("name", "UNNAMED") as String
	lines.append(_hdr("SHIP: %s  [%s]" % [name_str.to_upper(), label]))
	lines.append(_sep())

	# ── Hull & Mass ───────────────────────────────────────────────────────
	var tonnage: float = float(stats.get("total_tonnage", 0))
	var base_t: float  = float(stats.get("base_tonnage", 0))
	var comp_t: float  = float(stats.get("component_tonnage", 0))
	var armor_t: float = float(stats.get("armor_tonnage", 0))
	lines.append(_row("TOTAL TONNAGE", "%s t" % _fmt_num(tonnage)))
	lines.append(_row("  base hull",   "%s t" % _fmt_num(base_t)))
	lines.append(_row("  components",  "%s t" % _fmt_num(comp_t)))
	lines.append(_row("  armor",       "%s t" % _fmt_num(armor_t)))
	lines.append("")

	# ── Performance ───────────────────────────────────────────────────────
	var speed: float    = float(stats.get("speed_kms", 0))
	var turn: float     = float(stats.get("turn_rate_degs", 0))
	lines.append(_row("SPEED",     "%s km/s" % _fmt_dec(speed, 0)))
	lines.append(_row("TURN RATE", "%s °/s"  % _fmt_dec(turn, 1)))
	lines.append("")

	# ── Power ─────────────────────────────────────────────────────────────
	var surplus: float = float(stats.get("power_surplus", 0))
	var surplus_tag: String = "[SURPLUS]" if surplus >= 0 else "[DEFICIT]"
	var surplus_color: String = "#39FF14" if surplus >= 0 else "#FF2200"
	lines.append(_row("POWER", "%s EP  [color=%s]%s[/color]" % [
		_fmt_num(surplus), surplus_color, surplus_tag]))
	lines.append("")

	# ── Crew ──────────────────────────────────────────────────────────────
	var crew_req: float  = float(stats.get("total_crew_req", 0))
	var crew_cap: float  = float(stats.get("crew_capacity", 0))
	var crew_color: String = "#FF2200" if crew_req > crew_cap else "#39FF14"
	lines.append(_row("CREW", "[color=%s]%s / %s[/color]" % [
		crew_color, _fmt_num(crew_req), _fmt_num(crew_cap)]))
	lines.append("")

	# ── HP per zone ───────────────────────────────────────────────────────
	var zone_hp: Dictionary = stats.get("zone_hp", {}) as Dictionary
	if not zone_hp.is_empty():
		lines.append(_row("ZONE HP", ""))
		var zone_order: Array[String] = ["bow", "core", "stern"]
		for z: String in zone_order:
			if zone_hp.has(z):
				lines.append(_row("  %s" % z.to_upper(), "%s HP" % _fmt_num(float(zone_hp[z]))))
		lines.append("")

	# ── Thermal ───────────────────────────────────────────────────────────
	var thermal: float = float(stats.get("total_thermal", 0))
	var therm_tag: String
	var therm_color: String
	if thermal >= 1000:
		therm_tag = "[EXTREME]"; therm_color = "#FF2200"
	elif thermal >= 500:
		therm_tag = "[HIGH]";    therm_color = "#FFAA00"
	elif thermal <= 200:
		therm_tag = "[LOW]";     therm_color = "#00AAFF"
	else:
		therm_tag = "[MODERATE]"; therm_color = "#39FF14"
	lines.append(_row("THERMAL SIG", "%s  [color=%s]%s[/color]" % [
		_fmt_num(thermal), therm_color, therm_tag]))
	lines.append("")

	# ── Cost ──────────────────────────────────────────────────────────────
	var credits: float      = float(stats.get("total_cost_credits", 0))
	var materials: Dictionary = stats.get("total_cost_materials", {}) as Dictionary
	lines.append(_row("COST", "%s ¢" % _fmt_num(credits)))
	if not materials.is_empty():
		var mat_parts: Array[String] = []
		for m_v: Variant in materials.keys():
			var m: String = m_v as String
			var qty: float = float(materials[m])
			if qty > 0:
				mat_parts.append("%s %s" % [m, _fmt_num(qty)])
		if not mat_parts.is_empty():
			lines.append(_row("  materials", "  ".join(mat_parts)))
	lines.append("")

	# ── Validation messages ───────────────────────────────────────────────
	if not validation_msgs.is_empty():
		lines.append(_sep())
		lines.append(_hdr("VALIDATION"))
		lines.append(_sep())
		for msg_v: Variant in validation_msgs:
			var msg: Dictionary = msg_v as Dictionary
			var level: String = msg.get("level", "INFO") as String
			var text: String  = msg.get("text", "") as String
			var color: String = _level_color(level)
			lines.append("[color=%s][%s][/color] %s" % [color, level, text])

	_output.append_text("\n".join(lines))


# ── Formatting helpers ────────────────────────────────────────────────────────

func _hdr(text: String) -> String:
	return "[color=#39FF14][b]%s[/b][/color]" % text

func _sep() -> String:
	return "[color=#39FF14]%s[/color]" % "─".repeat(40)

func _row(label: String, value: String) -> String:
	var padded: String = label.rpad(COL_W)
	return "[color=#AAFFAA]%s[/color]%s" % [padded, value]

func _fmt_num(v: float) -> String:
	# Thousands separator.
	var s: String = str(int(v))
	var result: String = ""
	var count: int = 0
	for i: int in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			result = "," + result
		result = s[i] + result
		count += 1
	return result

func _fmt_dec(v: float, decimals: int) -> String:
	return "%.*f" % [decimals, v]

func _level_color(level: String) -> String:
	match level:
		"CRIT": return "#FF2200"
		"WARN": return "#FFAA00"
		"OK":   return "#39FF14"
		_:      return "#AAAAAA"

