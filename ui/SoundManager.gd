extends Node

## SoundManager — autoload singleton for all game SFX.
##
## Registration in project.godot  (add to [autoload] section):
##   SoundManager="*res://ui/SoundManager.gd"
##
## Usage anywhere:
##   SoundManager.play("ui_click")
##   SoundManager.play("weapon_energy")
##   SoundManager.set_sfx_volume_db(-6.0)

# ── Sound catalogue ────────────────────────────────────────────────────────────
# Values are res:// paths.  Swap in real .wav/.ogg files before shipping.
# Until audio assets exist the system degrades gracefully (no error spam).
const SFX: Dictionary = {
	# UI / terminal
	"ui_click":          "res://assets/audio/ui_click.wav",
	"ui_confirm":        "res://assets/audio/ui_confirm.wav",
	"ui_cancel":         "res://assets/audio/ui_cancel.wav",
	"ui_beep":           "res://assets/audio/ui_beep.wav",
	"ui_error":          "res://assets/audio/ui_error.wav",
	"ui_type":           "res://assets/audio/ui_type.wav",

	# Ship designer
	"comp_place":        "res://assets/audio/comp_place.wav",
	"comp_remove":       "res://assets/audio/comp_remove.wav",
	"design_save":       "res://assets/audio/design_save.wav",

	# Fleet builder
	"fleet_save":        "res://assets/audio/fleet_save.wav",
	"fleet_load":        "res://assets/audio/fleet_load.wav",

	# Combat — weapons
	"weapon_energy":     "res://assets/audio/weapon_energy.wav",
	"weapon_kinetic":    "res://assets/audio/weapon_kinetic.wav",
	"weapon_missile":    "res://assets/audio/weapon_missile.wav",
	"missile_impact":    "res://assets/audio/missile_impact.wav",
	"weapon_miss":       "res://assets/audio/weapon_miss.wav",

	# Combat — events
	"shield_hit":        "res://assets/audio/shield_hit.wav",
	"armor_hit":         "res://assets/audio/armor_hit.wav",
	"hull_breach":       "res://assets/audio/hull_breach.wav",
	"ship_destroyed":    "res://assets/audio/ship_destroyed.wav",

	# Combat — state
	"turn_resolve":      "res://assets/audio/turn_resolve.wav",
	"battle_victory":    "res://assets/audio/battle_victory.wav",
	"battle_defeat":     "res://assets/audio/battle_defeat.wav",
}

# Polyphony pool size — how many sounds can overlap.
const POOL_SIZE: int = 6

var _pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _sfx_enabled: bool = true


func _ready() -> void:
	# Build the player pool.
	for i: int in range(POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = "SFX"          # expects an "SFX" audio bus; falls back to Master
		add_child(p)
		_pool.append(p)
	_ensure_sfx_bus()


## Play a named sound.  Silent no-op if the file doesn't exist yet.
func play(sound_name: String, volume_db: float = 0.0) -> void:
	if not _sfx_enabled:
		return
	var path: String = SFX.get(sound_name, "") as String
	if path.is_empty():
		push_warning("SoundManager: unknown sound '%s'" % sound_name)
		return
	if not ResourceLoader.exists(path):
		return   # asset not yet present — silent degradation

	var stream: AudioStream = ResourceLoader.load(path, "AudioStream") as AudioStream
	if stream == null:
		return

	var player: AudioStreamPlayer = _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % POOL_SIZE
	if player.playing:
		player.stop()
	player.stream     = stream
	player.volume_db  = volume_db
	player.play()


## Play a sound only if nothing from the same name is already playing.
## Useful for looping-style single-instance sounds like engine hum.
func play_exclusive(sound_name: String, volume_db: float = 0.0) -> void:
	for p: AudioStreamPlayer in _pool:
		if p.playing and p.stream != null:
			return   # something is playing; skip
	play(sound_name, volume_db)


## Stop all currently playing sounds.
func stop_all() -> void:
	for p: AudioStreamPlayer in _pool:
		p.stop()


func set_sfx_enabled(enabled: bool) -> void:
	_sfx_enabled = enabled
	if not enabled:
		stop_all()


func set_sfx_volume_db(db: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index("SFX")
	if bus_idx >= 0:
		AudioServer.set_bus_volume_db(bus_idx, db)


# ── Internal ──────────────────────────────────────────────────────────────────

func _ensure_sfx_bus() -> void:
	# Add an "SFX" bus routed to Master if it isn't already configured.
	if AudioServer.get_bus_index("SFX") >= 0:
		return
	var idx: int = AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, "SFX")
	AudioServer.set_bus_send(idx, "Master")
