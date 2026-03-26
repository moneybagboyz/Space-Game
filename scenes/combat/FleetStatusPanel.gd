class_name FleetStatusPanel
extends Control
## FleetStatusPanel — live HP / crew / power bars per ship.
## Scene tree expects a ScrollContainer/VBoxContainer named "ShipList".
## Each ship gets a dynamically created row.

@onready var _ship_list: VBoxContainer = $ScrollContainer/ShipList


## Rebuild all rows from the current combat state dict.
func refresh(state: Dictionary) -> void:
	for ch: Node in _ship_list.get_children():
		ch.queue_free()

	var ships: Dictionary = state.get("ships", {}) as Dictionary
	# Show player ships first, then enemy.
	var ordered: Array = []
	for sid_v: Variant in ships.keys():
		var sid: String = sid_v as String
		if (ships[sid] as Dictionary).get("side", "") == "player":
			ordered.push_front(sid)
		else:
			ordered.push_back(sid)

	for sid_v: Variant in ordered:
		var sid: String     = sid_v as String
		var ship: Dictionary = ships[sid] as Dictionary
		_ship_list.add_child(_make_row(ship))


# ── Row builder ───────────────────────────────────────────────────────────────

func _make_row(ship: Dictionary) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	var is_destroyed: bool  = bool(ship.get("is_destroyed", false))
	var side: String        = ship.get("side", "player") as String

	# Name label.
	var name_lbl: Label = Label.new()
	var name_str: String  = (ship.get("name", "?") as String).to_upper()
	name_lbl.text = ("%s  [LOST]" % name_str) if is_destroyed else name_str
	name_lbl.modulate = Color(0.5, 0.5, 0.5) if is_destroyed \
					  else (Color("#39FF14") if side == "player" else Color("#FF4444"))
	vbox.add_child(name_lbl)

	if not is_destroyed:
		# HP bar composite (sum of zones).
		vbox.add_child(_make_bar("HP",
			_sum_hp(ship.get("zone_hp", {}) as Dictionary),
			_sum_hp(ship.get("zone_hp_max", {}) as Dictionary),
			Color("#39FF14"), Color("#FF2200")))

		# Shields bar (if ship has shields).
		var sh_max: float = float(ship.get("shields_max", 0.0))
		if sh_max > 0.0:
			vbox.add_child(_make_bar("SH",
				float(ship.get("shields_hp", 0.0)), sh_max,
				Color("#00AAFF"), Color("#004466")))

		# Crew bar.
		vbox.add_child(_make_bar("CR",
			float(ship.get("crew_current", 0.0)),
			float(ship.get("crew_max", 1.0)),
			Color("#FFAA00"), Color("#442200")))

	# Separator.
	var sep: HSeparator = HSeparator.new()
	sep.modulate = Color(0.2, 0.2, 0.2)
	vbox.add_child(sep)
	return vbox


func _make_bar(prefix: String, current: float, maximum: float,
		fg: Color, bg: Color) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()

	var lbl: Label = Label.new()
	lbl.text = prefix
	lbl.custom_minimum_size = Vector2(24, 0)
	lbl.modulate = fg
	row.add_child(lbl)

	var bar: ProgressBar = ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = maxf(maximum, 1.0)
	bar.value     = current
	bar.custom_minimum_size = Vector2(120, 12)
	bar.show_percentage = false
	# Style the fill and background via StyleBoxFlat.
	var fill_style: StyleBoxFlat = StyleBoxFlat.new()
	fill_style.bg_color = fg
	bar.add_theme_stylebox_override("fill", fill_style)
	var bg_style: StyleBoxFlat = StyleBoxFlat.new()
	bg_style.bg_color = bg
	bar.add_theme_stylebox_override("background", bg_style)
	row.add_child(bar)

	var val_lbl: Label = Label.new()
	val_lbl.text = "%.0f/%.0f" % [current, maximum]
	val_lbl.modulate = fg
	row.add_child(val_lbl)
	return row


static func _sum_hp(zone_hp: Dictionary) -> float:
	var total: float = 0.0
	for v: Variant in zone_hp.values():
		total += float(v)
	return total

