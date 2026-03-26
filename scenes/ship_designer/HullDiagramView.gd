class_name HullDiagramView
extends Control
## HullDiagramView — container for ShipRenderer.
## Add a ShipRenderer child named "Renderer" in the scene tree.
## Call update_design() whenever the active design changes.
## Emits zone_clicked(zone_name) when the user clicks a hull zone.

signal zone_clicked(zone_name: String)

@onready var renderer: ShipRenderer = $Renderer

## Call with the current working design dict to refresh the visual.
func update_design(design: Dictionary) -> void:
	renderer.load_ship(design)

## Call from combat to show per-zone damage. zone_hp_fractions = {zone: 0.0–1.0}
func apply_damage(zone_hp_fractions: Dictionary) -> void:
	renderer.apply_damage_tint(zone_hp_fractions)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	await get_tree().process_frame
	renderer.position = size * 0.5


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and renderer != null:
		renderer.position = size * 0.5


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return

	# Map click position to hull zone based on X normalised to half-length.
	var design: Dictionary = renderer.ship_design
	if design.is_empty():
		return

	var cached: Dictionary = design.get("cached_stats", {}) as Dictionary
	var tonnage: float = float(cached.get("total_tonnage", 1000.0))
	var template: Dictionary = HullShapeLibrary.get_shape(
		design.get("hull_style", "cruiser_classic") as String)
	var l_b: float = float(template.get("l_b_ratio", 8.5))
	var dims: Dictionary = ShipRenderer.compute_dimensions(tonnage, l_b)
	var hl_px: float = dims.half_length * ShipRenderer.PX_PER_M

	# Click position relative to renderer origin (renderer is centred in this control).
	var local_pos: Vector2 = mb.position - (size * 0.5)
	var x_norm: float = local_pos.x / hl_px   # −1 = stern tip, +1 = bow tip
	var y_norm: float = local_pos.y / (dims.beam * 0.5 * ShipRenderer.PX_PER_M)

	var zone: String = _pos_to_zone(x_norm, y_norm)
	if not zone.is_empty():
		zone_clicked.emit(zone)


## Map a normalised hull position to a zone name.
static func _pos_to_zone(x_norm: float, _y_norm: float) -> String:
	if x_norm > 0.35:
		return "bow"
	if x_norm < -0.35:
		return "stern"
	return "core"
