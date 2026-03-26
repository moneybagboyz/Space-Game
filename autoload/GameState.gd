extends Node
## GameState — autoload singleton.
## Holds globally shared state accessed across scenes.

## The ship design currently being edited in ShipDesigner.
## Schema matches hull_design: {
##   "name": String,
##   "framework_id": String,
##   "hull_shape_id": String,
##   "displacement_tons": float,
##   "zones": Array[Dictionary],   # each zone has "components": Array[{id, instance_id}]
##   "armor_layers": Array[Dictionary],
## }
var active_ship_design: Dictionary = {}

## Sandbox budget in credits for the ship designer.
var sandbox_budget: int = 1_200_000

## Player fleet passed from FleetBuilder to CombatScene when starting a battle.
var pending_player_fleet: Dictionary = {}
