extends RefCounted

# What the key of a tool does right now, as a picture, and which tool the world asks for. One picture means
# one thing: a ball falling onto a plate is the slam, a ball with fire behind it the boost, nothing else.

const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Icons := preload("res://src/ui/icons.gd")

const SLAM := "slam"
const BRAKE := "brake"
const GO := "boost"
const REEL := "reel"
# So long in the air before Ctrl is called a slam: a ripple in the ground is no jump.
const AIR_S := 0.12

var _air := 0.0


func step(player, delta: float) -> void:
	_air = 0.0 if player.state.grounded else _air + delta


func aloft() -> bool:
	return _air >= AIR_S


# "" where the picture the tool brought along is right.
func picture(entry: Dictionary, hooked: bool) -> String:
	match String(entry.get("slot", "")):
		AbilityState.SMASH:
			return REEL if hooked else SLAM if aloft() else BRAKE
		AbilityState.MOVEMENT:
			# The anchor is the line's. A burst that has no picture of its own is the boost.
			return GO if Icons.glyph_of(entry["icon"]) == "hook" else ""
	return ""


# The key that does what the picture says: a slam and a brake are on one key, the reel on another.
static func key(entry: Dictionary, shown: String) -> String:
	match shown:
		SLAM, BRAKE:
			return Glyphs.of("haul")
		REEL:
			return Glyphs.of("winch")
	return entry["key"]


# The slot that answers what the world asks for now, "" when it asks for nothing this ball can do.
func asked(player, slam_mark: bool) -> String:
	return AbilityState.SMASH if slam_mark and aloft() and not player.slam_key_busy() and player.verb_ready("haul") else ""


# A tool the world asks for shows itself, met or not.
static func with_asked(list: Array, slot: String, game) -> Array:
	if slot == "" or list.any(func(entry: Dictionary) -> bool: return entry.get("slot", "") == slot):
		return list
	for record: Dictionary in game.player.abilities.slots():
		if record.get("slot", "") == slot:
			return list + [AbilitySlots.normalized(record, game.run.class_def)]
	return list
