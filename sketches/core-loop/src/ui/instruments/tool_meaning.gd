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
const ROCKET := "rocket"
const SIGNS := {ROCKET: preload("res://assets/ui/instruments/sign_rocket.svg"), SLAM: preload("res://assets/ui/instruments/sign_slam.svg"), HOOK: preload("res://assets/ui/instruments/sign_hook.svg"),
		REEL: preload("res://assets/ui/instruments/sign_reel.svg")}

# Found gear whose own picture is too fine for a tube.
const PLAIN := {"active_scrap_rockets": ROCKET}

# Whether a press of the slam's key would slam: the row's own answer, which leaves out a hop over a bump.
var _slams := false
# False once the ball has left the ground for longer than a bump takes.
var _grounded := true
# The verb the pilot moves by: the hook or the burst.
var _moves_by := "boost"


func step(slams: bool, grounded: bool, moves_by: String) -> void:
	_slams = slams
	_grounded = grounded
	_moves_by = moves_by


static func sign_of(shown: String) -> Texture2D:
	return SIGNS[shown] if SIGNS.has(shown) else Icons.shape(shown)


# The picture of what a tool is, whatever its key would do just now.
static func sign_for(entry: Dictionary, moves_by: String) -> Texture2D:
	var meaning := new()
	meaning.step(true, false, moves_by)
	var shown := meaning.picture(entry, false)
	return AbilitySlots.sign_of(entry) if shown == "" else sign_of(shown)


# "" where the picture the tool brought along is right.
func picture(entry: Dictionary, hooked: bool) -> String:
	var plain: String = PLAIN.get(entry.get("id", ""), "")
	if plain != "":
		return plain
	match String(entry.get("slot", "")):
		AbilityState.SMASH:
			# A slam on its way down is still the slam.
			var falling: bool = not _grounded and entry["state"] == "active"
			return REEL if hooked else SLAM if _slams or falling else BRAKE
		AbilityState.MOVEMENT:
			return HOOK if _moves_by == "harpoon" else GO
		AbilityState.LINE:
			# One hook in a row: the one the pilot moves by, else a line that is a hook itself.
			return HOOK if _moves_by != "harpoon" and Icons.glyph_of(entry["icon"]) == "hook" else ""
	return ""


# The key that does what the picture says: a slam and a brake are on one key, the reel on another. In the air
# where no slam is to be had the brake has none.
func key(entry: Dictionary, shown: String) -> String:
	if entry.get("slot", "") == AbilityState.MOVEMENT:
		return Glyphs.of(_moves_by)
	match shown:
		SLAM:
			return Glyphs.of("haul")
		BRAKE:
			return Glyphs.of("haul") if _grounded else ""
		REEL:
			return Glyphs.of("winch")
	return entry["key"]


# Whether the key under the picture would do it now, for the pictures that the row of tools does not know.
func works(shown: String, player) -> bool:
	return player.verb_ready("winch") if shown == REEL else _grounded and player.verb_ready("haul")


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
