class_name CombatScene
extends Node2D
## CombatScene — 2D battle viewport.
## Receives two fleet dicts, instantiates ship sprites, runs WeGo turns.
##
## Expected scene tree:
##   Camera2D                   (auto-pans to action)
##   ShipLayer      Node2D      (all ship nodes parented here)
##   OrderLayer     Node2D      (move/attack arrow overlays)
##   UILayer        CanvasLayer
##     PlanningHUD              PlanningHUD node
##     CombatLogPanel           CombatLogPanel node
##     FleetStatusPanel         FleetStatusPanel node
##     VictoryBanner  Label     (hidden until battle ends)
##
## Scale: PX_PER_KM — 1 pixel = N km.  Ships are drawn at PX_PER_M = 0.4 (roster scale).

const PX_PER_KM:   float = 0.004   # viewport scale  (1000 km → 4 px)
const SHIP_SCALE:  float = 0.4     # ShipRenderer PX_PER_M for combat sprites
const TURN_DELAY:  float = 0.6     # seconds between ships animating their actions

# ── Node refs ─────────────────────────────────────────────────────────────────
@onready var _ship_layer:   Node2D          = $ShipLayer
@onready var _order_layer:  Node2D          = $OrderLayer
@onready var _camera:       Camera2D        = $Camera2D
@onready var _planning_hud: PlanningHUD     = $UILayer/PlanningHUD
@onready var _log_panel:    CombatLogPanel  = $UILayer/CombatLogPanel
@onready var _status_panel: FleetStatusPanel = $UILayer/FleetStatusPanel
@onready var _victory_banner: Label         = $UILayer/VictoryBanner

# ── State ─────────────────────────────────────────────────────────────────────
var _sim: CombatSimulator = null
var _ship_nodes: Dictionary = {}   # ship_id → ShipRenderer node
var _player_orders: Array  = []
var _resolving: bool = false

# ── Real-time mode ────────────────────────────────────────────────────────────
var _realtime_mode: bool   = false   # false = classic WeGo
var _rt_paused:     bool   = false   # only relevant when _realtime_mode = true
var _rt_timer:      float  = 0.0
var _rt_interval:   float  = 4.0    # seconds per auto-turn at 1× speed
var _rt_speed:      float  = 1.0    # speed multiplier

# RT control nodes (built dynamically in start_battle).
var _rt_bar:        Control = null
var _rt_time_label: Label   = null


# ── Init ──────────────────────────────────────────────────────────────────────

func _ready() -> void:
	var player_fleet: Dictionary = GameState.pending_player_fleet
	if player_fleet.is_empty():
		push_warning("CombatScene: no pending_player_fleet — returning to main menu.")
		get_tree().change_scene_to_file("res://scenes/main/MainMenu.tscn")
		return
	var budget: float = float(player_fleet.get("budget", 500000.0)) * 0.9
	var enemy_fleet: Dictionary = AIFleetBuilder.new().build(budget, "normal", player_fleet)
	start_battle(player_fleet, enemy_fleet)


## Initialise battle state and spawn ships.
func start_battle(player_fleet: Dictionary, enemy_fleet: Dictionary) -> void:
	$UILayer.visible = true
	_sim = CombatSimulator.new()
	_sim.init(player_fleet, enemy_fleet)
	_spawn_ships()
	_planning_hud.setup(_sim.get_state(), _on_orders_submitted)
	_status_panel.refresh(_sim.get_state())
	_victory_banner.visible = false
	_log_panel.clear()
	_build_rt_bar()


## Toggle between WeGo and real-time mode at any time.
func set_realtime_mode(enabled: bool) -> void:
	_realtime_mode = enabled
	_rt_paused     = false
	_rt_timer      = _rt_interval
	if _rt_bar != null:
		_rt_bar.visible = enabled
	_planning_hud.set_input_enabled(not enabled or _rt_paused)


func _ready() -> void:
	_victory_banner.visible = false
	$UILayer.visible = false


# ── Ship spawning ─────────────────────────────────────────────────────────────

func _spawn_ships() -> void:
	# Clear old nodes.
	for ch: Node in _ship_layer.get_children():
		ch.queue_free()
	_ship_nodes.clear()

	var state: Dictionary = _sim.get_state()
	var ships: Dictionary = state.get("ships", {}) as Dictionary

	# Place player ships on left, enemy on right, evenly spaced vertically.
	var player_ids: Array = []
	var enemy_ids: Array  = []
	for sid_v: Variant in ships.keys():
		var sid: String = sid_v as String
		var ship: Dictionary = ships[sid] as Dictionary
		if ship.get("side", "") == "player":
			player_ids.append(sid)
		else:
			enemy_ids.append(sid)

	_place_side(player_ids, ships, -600.0)   # left of centre (px)
	_place_side(enemy_ids,  ships,  600.0)   # right of centre (px)


func _place_side(ids: Array, ships: Dictionary, x_px: float) -> void:
	var n: int = ids.size()
	for i: int in range(n):
		var sid: String    = ids[i] as String
		var ship: Dictionary = ships[sid] as Dictionary
		var y_px: float    = (float(i) - float(n - 1) * 0.5) * 120.0

		var renderer: ShipRenderer = ShipRenderer.new()
		renderer.position = Vector2(x_px, y_px)
		renderer.scale    = Vector2.ONE * (SHIP_SCALE / ShipRenderer.PX_PER_M)
		_ship_layer.add_child(renderer)
		renderer.load_ship(ship.get("design", {}) as Dictionary)

		# Flip enemy ships to face left.
		if (ship.get("side", "") == "enemy"):
			renderer.scale.x *= -1.0

		_ship_nodes[sid] = renderer

		# Sync position into simulator state (pixels → km).
		var state: Dictionary = _sim.get_state()
		((state.get("ships", {}) as Dictionary).get(sid, {}) as Dictionary)[
			"position_km"] = Vector2(x_px / PX_PER_KM, y_px / PX_PER_KM)


# ── Order flow ────────────────────────────────────────────────────────────────

func _on_orders_submitted(orders: Array) -> void:
	if _resolving:
		return
	_player_orders = orders
	_clear_order_arrows()
	_resolve_turn()


func _clear_order_arrows() -> void:
	for ch: Node in _order_layer.get_children():
		ch.queue_free()


# ── Turn resolution ───────────────────────────────────────────────────────────

func _resolve_turn() -> void:
	_resolving = true
	_planning_hud.set_input_enabled(false)

	_sim.submit_orders(_player_orders)
	var log_lines: Array = _sim.resolve_turn()
	var new_state: Dictionary = _sim.get_state()

	# Animate ship positions then update visuals.
	await _animate_ships(new_state)

	# Update damage tinting.
	_update_ship_visuals(new_state)

	# Feed panels.
	_log_panel.append_lines(log_lines)
	_status_panel.refresh(new_state)

	# Check battle end.
	if bool(new_state.get("finished", false)):
		_show_victory(new_state.get("victor", "") as String)
		_resolving = false
		return

	_resolving = false
	_planning_hud.setup(new_state, _on_orders_submitted)
	_planning_hud.set_input_enabled(true)


func _animate_ships(state: Dictionary) -> void:
	var ships: Dictionary = state.get("ships", {}) as Dictionary
	var tween: Tween = create_tween().set_parallel(true)

	for sid_v: Variant in ships.keys():
		var sid: String = sid_v as String
		var ship: Dictionary = ships[sid] as Dictionary
		if not _ship_nodes.has(sid):
			continue
		var renderer: ShipRenderer = _ship_nodes[sid] as ShipRenderer
		var km_pos: Vector2 = ship.get("position_km", Vector2.ZERO) as Vector2
		var px_pos: Vector2 = km_pos * PX_PER_KM
		tween.tween_property(renderer, "position", px_pos, TURN_DELAY)

		# Grey out destroyed ships.
		if bool(ship.get("is_destroyed", false)):
			tween.tween_property(renderer, "modulate",
				Color(0.3, 0.3, 0.3, 0.5), TURN_DELAY * 0.5)

	await tween.finished


func _update_ship_visuals(state: Dictionary) -> void:
	var ships: Dictionary = state.get("ships", {}) as Dictionary
	for sid_v: Variant in ships.keys():
		var sid: String = sid_v as String
		var ship: Dictionary = ships[sid] as Dictionary
		if not _ship_nodes.has(sid):
			continue
		var renderer: ShipRenderer = _ship_nodes[sid] as ShipRenderer

		# Build zone HP fractions for damage tinting.
		var zone_hp: Dictionary     = ship.get("zone_hp", {}) as Dictionary
		var zone_hp_max: Dictionary = ship.get("zone_hp_max", {}) as Dictionary
		var fracs: Dictionary = {}
		for z_v: Variant in zone_hp.keys():
			var z: String = z_v as String
			var mx: float = float(zone_hp_max.get(z, 1.0))
			fracs[z] = float(zone_hp[z]) / maxf(mx, 1.0)
		renderer.apply_damage_tint(fracs)


# ── Victory ───────────────────────────────────────────────────────────────────

func _show_victory(victor: String) -> void:
	_planning_hud.visible   = false
	_victory_banner.visible = false   # superseded by VictoryScreen

	var vs: Control = load("res://scenes/combat/VictoryScreen.gd").new()
	$UILayer.add_child(vs)
	vs.present(victor, _sim.get_state())
	vs.dismissed.connect(func(_v: String) -> void:
		$UILayer.visible = false
		get_tree().change_scene_to_file("res://scenes/main/MainMenu.tscn")
	)


# ── Camera ────────────────────────────────────────────────────────────────────

func _process(delta: float) -> void:
	# Real-time auto-turn countdown.
	if _realtime_mode and not _rt_paused and not _resolving:
		var state: Dictionary = _sim.get_state()
		if not bool(state.get("finished", false)):
			_rt_timer -= delta * _rt_speed
			_update_rt_label()
			if _rt_timer <= 0.0:
				_rt_timer = _rt_interval
				# Collect whatever orders the player has staged; default rest to Hold.
				var orders: Array = _planning_hud.collect_current_orders()
				_player_orders    = orders
				_resolve_turn()

	if _ship_nodes.is_empty():
		return
	# Pan camera to average position of all living ships.
	var sum: Vector2 = Vector2.ZERO
	var count: int   = 0
	for node_v: Variant in _ship_nodes.values():
		var n: ShipRenderer = node_v as ShipRenderer
		if n.modulate.a > 0.4:   # skip destroyed (faded)
			sum   += n.position
			count += 1
	if count > 0:
		_camera.position = _camera.position.lerp(sum / float(count), 0.05)


# ── Real-time controls ────────────────────────────────────────────────────────

## Builds a small toolbar at the top-right for RT mode controls.
## Hidden until set_realtime_mode(true) is called.
func _build_rt_bar() -> void:
	_rt_bar = HBoxContainer.new()
	_rt_bar.anchor_left   = 0.6
	_rt_bar.anchor_right  = 1.0
	_rt_bar.anchor_top    = 0.0
	_rt_bar.anchor_bottom = 0.0
	_rt_bar.offset_bottom = 36.0
	_rt_bar.visible       = false
	$UILayer.add_child(_rt_bar)

	# Countdown label.
	_rt_time_label = Label.new()
	_rt_time_label.text = "NEXT TURN: 4.0s"
	_rt_time_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
	_rt_bar.add_child(_rt_time_label)

	# Pause / resume button.
	var pause_btn: Button = Button.new()
	pause_btn.text  = "  ⏸ PAUSE  "
	pause_btn.flat  = true
	pause_btn.pressed.connect(func() -> void:
		_rt_paused = not _rt_paused
		pause_btn.text = "  ▶ RESUME  " if _rt_paused else "  ⏸ PAUSE  "
		_planning_hud.set_input_enabled(_rt_paused)
	)
	_rt_bar.add_child(pause_btn)

	# Speed buttons.
	for spd: float in [1.0, 2.0, 4.0]:
		var lbl: String = "×%.0f" % spd
		var btn: Button = Button.new()
		btn.text = lbl
		btn.flat = true
		btn.pressed.connect(func() -> void:
			_rt_speed = spd
		)
		_rt_bar.add_child(btn)

	# WeGo toggle.
	var wego_btn: Button = Button.new()
	wego_btn.text = "  ⇄ WeGo  "
	wego_btn.flat = true
	wego_btn.pressed.connect(func() -> void:
		set_realtime_mode(false)
		_planning_hud.set_input_enabled(true)
	)
	_rt_bar.add_child(wego_btn)


func _update_rt_label() -> void:
	if _rt_time_label == null:
		return
	_rt_time_label.text = "NEXT TURN: %.1fs" % maxf(0.0, _rt_timer)
