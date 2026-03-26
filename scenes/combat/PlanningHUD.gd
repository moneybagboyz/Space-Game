class_name PlanningHUD
extends Control
## PlanningHUD — WeGo order input UI.
## Shown during the planning phase; hidden while turns resolve.
##
## Expected scene tree:
##   VBoxContainer/
##     TurnLabel          Label       ("TURN 3 — PLANNING")
##     ShipSelector       ItemList    (player ships)
##     OrderButtons/      HBoxContainer
##       MoveBtn          Button
##       AttackBtn        Button
##       EvadeBtn         Button
##       RepairBtn        Button
##       HoldBtn          Button
##     TargetSelector     ItemList    (enemy ships, visible on Attack)
##     MoveInput/         HBoxContainer  (visible on Move)
##       MoveX            SpinBox     (km)
##       MoveY            SpinBox     (km)
##   ConfirmBtn           Button      ("COMMIT ORDERS")

@onready var _turn_label:    Label      = $VBoxContainer/TurnLabel
@onready var _ship_selector: ItemList   = $VBoxContainer/ShipSelector
@onready var _move_btn:      Button     = $VBoxContainer/OrderButtons/MoveBtn
@onready var _attack_btn:    Button     = $VBoxContainer/OrderButtons/AttackBtn
@onready var _evade_btn:     Button     = $VBoxContainer/OrderButtons/EvadeBtn
@onready var _repair_btn:    Button     = $VBoxContainer/OrderButtons/RepairBtn
@onready var _hold_btn:      Button     = $VBoxContainer/OrderButtons/HoldBtn
@onready var _target_sel:    ItemList   = $VBoxContainer/TargetSelector
@onready var _move_input:    HBoxContainer = $VBoxContainer/MoveInput
@onready var _move_x:        SpinBox    = $VBoxContainer/MoveInput/MoveX
@onready var _move_y:        SpinBox    = $VBoxContainer/MoveInput/MoveY
@onready var _confirm_btn:   Button     = $ConfirmBtn

# Callback set by CombatScene: func(orders: Array) -> void
var _submit_callback: Callable = Callable()

# Internal state.
var _state: Dictionary = {}
# ship_id → pending order dict
var _pending_orders: Dictionary = {}
var _selected_ship_id: String = ""
var _current_order_type: String = "hold"


func _ready() -> void:
	_target_sel.visible  = false
	_move_input.visible  = false
	_move_x.min_value    = -50000.0
	_move_x.max_value    =  50000.0
	_move_x.step         = 100.0
	_move_y.min_value    = -50000.0
	_move_y.max_value    =  50000.0
	_move_y.step         = 100.0
	_connect_buttons()


## Called by CombatScene at the start of each planning phase.
func setup(combat_state: Dictionary, submit_callback: Callable) -> void:
	_state           = combat_state
	_submit_callback = submit_callback
	_pending_orders.clear()
	_rebuild_ship_list()
	_rebuild_target_list()
	_turn_label.text = "TURN %d — PLANNING" % int(_state.get("turn", 0))
	set_input_enabled(true)


func set_input_enabled(enabled: bool) -> void:
	_confirm_btn.disabled  = not enabled
	_ship_selector.visible = enabled
	_move_btn.disabled     = not enabled
	_attack_btn.disabled   = not enabled
	_evade_btn.disabled    = not enabled
	_repair_btn.disabled   = not enabled
	_hold_btn.disabled     = not enabled
	if not enabled:
		_turn_label.text = "RESOLVING..."


# ── Rebuild lists ─────────────────────────────────────────────────────────────

func _rebuild_ship_list() -> void:
	_ship_selector.clear()
	var ships: Dictionary = _state.get("ships", {}) as Dictionary
	for sid_v: Variant in ships.keys():
		var sid: String   = sid_v as String
		var ship: Dictionary = ships[sid] as Dictionary
		if ship.get("side", "") != "player":
			continue
		if bool(ship.get("is_destroyed", false)):
			continue
		var hp_frac: float = _hp_fraction(ship)
		var label: String  = "%s  [%.0f%%]" % [
			(ship.get("name", sid) as String).to_upper(), hp_frac * 100.0]
		_ship_selector.add_item(label)
		_ship_selector.set_item_metadata(_ship_selector.item_count - 1, sid)


func _rebuild_target_list() -> void:
	_target_sel.clear()
	var ships: Dictionary = _state.get("ships", {}) as Dictionary
	for sid_v: Variant in ships.keys():
		var sid: String   = sid_v as String
		var ship: Dictionary = ships[sid] as Dictionary
		if ship.get("side", "") != "enemy":
			continue
		if bool(ship.get("is_destroyed", false)):
			continue
		var hp_frac: float = _hp_fraction(ship)
		var label: String  = "%s  [%.0f%%]" % [
			(ship.get("name", sid) as String).to_upper(), hp_frac * 100.0]
		_target_sel.add_item(label)
		_target_sel.set_item_metadata(_target_sel.item_count - 1, sid)


# ── Button wiring ─────────────────────────────────────────────────────────────

func _connect_buttons() -> void:
	_ship_selector.item_selected.connect(_on_ship_selected)
	_move_btn.pressed.connect(func() -> void:   _set_order_type("move"))
	_attack_btn.pressed.connect(func() -> void: _set_order_type("attack"))
	_evade_btn.pressed.connect(func() -> void:  _set_order_type("evade"))
	_repair_btn.pressed.connect(func() -> void: _set_order_type("repair"))
	_hold_btn.pressed.connect(func() -> void:   _set_order_type("hold"))
	_target_sel.item_selected.connect(_on_target_selected)
	_confirm_btn.pressed.connect(_on_confirm)


func _on_ship_selected(index: int) -> void:
	_selected_ship_id = _ship_selector.get_item_metadata(index) as String
	_set_order_type("hold")


func _set_order_type(otype: String) -> void:
	_current_order_type = otype
	_target_sel.visible = otype == "attack"
	_move_input.visible = otype == "move"
	# Store immediately for non-targeted orders.
	if otype != "attack" and otype != "move" and not _selected_ship_id.is_empty():
		_pending_orders[_selected_ship_id] = {
			"ship_id": _selected_ship_id, "type": otype}


func _on_target_selected(index: int) -> void:
	if _selected_ship_id.is_empty():
		return
	var target_id: String = _target_sel.get_item_metadata(index) as String
	_pending_orders[_selected_ship_id] = {
		"ship_id": _selected_ship_id, "type": "attack", "target_id": target_id}


func _on_confirm() -> void:
	# Flush move orders from spinboxes.
	if _current_order_type == "move" and not _selected_ship_id.is_empty():
		_pending_orders[_selected_ship_id] = {
			"ship_id":  _selected_ship_id,
			"type":     "move",
			"move_vec": Vector2(_move_x.value, _move_y.value),
		}
	# Default unordered ships to hold.
	var ships: Dictionary = _state.get("ships", {}) as Dictionary
	for sid_v: Variant in ships.keys():
		var sid: String = sid_v as String
		if (ships[sid] as Dictionary).get("side", "") == "player" \
				and not bool((ships[sid] as Dictionary).get("is_destroyed", false)) \
				and not _pending_orders.has(sid):
			_pending_orders[sid] = {"ship_id": sid, "type": "hold"}
	var orders: Array = []
	for o_v: Variant in _pending_orders.values():
		orders.append(o_v)
	if _submit_callback.is_valid():
		_submit_callback.call(orders)


## Return current staged orders (with hold defaults) WITHOUT calling the callback.
## Used by real-time mode to auto-submit at the end of each interval.
func collect_current_orders() -> Array:
	var ships: Dictionary = _state.get("ships", {}) as Dictionary
	for sid_v: Variant in ships.keys():
		var sid: String = sid_v as String
		if (ships[sid] as Dictionary).get("side", "") == "player" \
				and not bool((ships[sid] as Dictionary).get("is_destroyed", false)) \
				and not _pending_orders.has(sid):
			_pending_orders[sid] = {"ship_id": sid, "type": "hold"}
	var orders: Array = []
	for o_v: Variant in _pending_orders.values():
		orders.append(o_v)
	_pending_orders.clear()
	return orders


# ── Utility ───────────────────────────────────────────────────────────────────

static func _hp_fraction(ship: Dictionary) -> float:
	var zone_hp: Dictionary     = ship.get("zone_hp", {}) as Dictionary
	var zone_hp_max: Dictionary = ship.get("zone_hp_max", {}) as Dictionary
	var total: float = 0.0; var mx: float = 0.0
	for z_v: Variant in zone_hp.keys():
		var z: String = z_v as String
		total += float(zone_hp[z])
		mx    += float(zone_hp_max.get(z, 0.0))
	return total / maxf(mx, 1.0)

