extends RefCounted

# What the key of a tool does right now, as a picture, and which tool the world asks for. One picture means
# one thing: a ball driven into a block that cracks is the slam, a ball with fire behind it the boost, a claw on a
# line the hook.

const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Icons := preload("res://src/ui/icons.gd")

const SLAM := "slam"
const BRAKE := "brake"
const GO := "boost"
const REEL := "reel"
const HOOK := "hook"
# Drawings that readers named; the others are shapes.
const SIGNS := {SLAM: preload("res://assets/ui/instruments/sign_slam.svg"), HOOK: preload("res://assets/ui/instruments/sign_hook.svg")}

# Whether a press of the slam's key would slam: the row's own answer, which leaves out a hop over a bump.
var _slams := false
var _grounded := true


func step(slams: bool, grounded: bool) -> void:
	_slams = slams
	_grounded = grounded


static func sign_of(shown: String) -> Texture2D:
	return SIGNS[shown] if SIGNS.has(shown) else Icons.shape(shown)


# "" where the picture the tool brought along is right.
func picture(entry: Dictionary, hooked: bool) -> String:
	match String(entry.get("slot", "")):
		AbilityState.SMASH:
			return REEL if hooked else SLAM if _slams else BRAKE
		AbilityState.MOVEMENT:
			# The hook is the line's. A burst that has no picture of its own is the boost.
			return GO if Icons.glyph_of(entry["icon"]) == "hook" else ""
		AbilityState.LINE:
			return HOOK if Icons.glyph_of(entry["icon"]) == "hook" else ""
	return ""


# The key that does what the picture says: a slam and a brake are on one key, the reel on another. In the air
# where no slam is to be had the brake has none.
func key(entry: Dictionary, shown: String) -> String:
	match shown:
		SLAM:
			return Glyphs.of("haul")
		BRAKE:
			return Glyphs.of("haul") if _grounded else ""
		REEL:
			return Glyphs.of("winch")
	return entry["key"]


# The slot that answers what the world asks for now, "" when it asks for nothing this ball can do.
func asked(player, slam_mark: bool) -> String:
	return AbilityState.SMASH if slam_mark and _slams and player.verb_ready("haul") else ""


# A tool the world asks for shows itself, met or not.
static func with_asked(list: Array, slot: String, game) -> Array:
	if slot == "" or list.any(func(entry: Dictionary) -> bool: return entry.get("slot", "") == slot):
		return list
	for record: Dictionary in game.player.abilities.slots():
		if record.get("slot", "") == slot:
			return list + [AbilitySlots.normalized(record, game.run.class_def)]
	return list
