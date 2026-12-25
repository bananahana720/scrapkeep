extends RefCounted

# A tool joins the display when its player first meets it: the first use or pick, the first key plate that
# offers it, or the moment it is fitted. Before that it is not there, so a new player never faces
# a row of unknown pictures. Whoever has finished a run knows them all.

const ToolTries := preload("res://src/ui/tool_tries.gd")

const KEY := "tool:"
# So often a tool has to be really used before its key leaves it. Holding the key down is one use.
const LEARNED := 3
const ONE_USE_S := 0.6
# These uses are counted where they happen: a hook that missed taught nothing.
const COUNTED := {"line": "harpoon", "movement": "boost", "ultimate": "ultimate"}
const VERBS := {"harpoon": "line", "boost": "movement", "slam": "smash", "fire": "weapon", "active": "active", "ultimate": "ultimate"}

var _profile
var _veteran := Callable()
var _was := {}
var _new := {}
var _used_tick := {}


func setup(profile, events, veteran: Callable) -> void:
	_profile = profile
	_veteran = veteran
	if events != null and events.has_signal("prompt_shown"):
		events.prompt_shown.connect(func(verb: String):
			if VERBS.has(verb):
				meet(VERBS[verb])
			elif verb.begins_with(ToolTries.KEY):
				meet(verb.get_slice(":", 1)))


func met(slot: String) -> bool:
	return _new.has(slot) or _profile == null or _profile.discovered(KEY + slot) or _veteran.is_valid() and _veteran.call()


func meet(slot: String) -> void:
	if met(slot):
		return
	_new[slot] = true
	_profile.mark_discovered(KEY + slot)


# Its key still has to be taught. The slam's stands by a rule of its own, whenever a press would slam.
func learning(slot: String) -> bool:
	if slot == "smash" or _profile == null or _veteran.is_valid() and _veteran.call():
		return false
	return _profile.uses(COUNTED.get(slot, KEY + slot)) < LEARNED


func _count_use(slot: String) -> void:
	var tick := Engine.get_physics_frames()
	var last := int(_used_tick.get(slot, -1))
	_used_tick[slot] = tick
	if not COUNTED.has(slot) and learning(slot) and (last < 0 or tick - last > ONE_USE_S * Engine.physics_ticks_per_second):
		_profile.add_use(KEY + slot)


# The tools of `slots` this player has met. A use is seen in the slot itself.
func known(slots: Array) -> Array:
	for entry in slots:
		var slot := String(entry.get("slot", entry.id))
		var was: Dictionary = _was.get(slot, {})
		if was.get("state", "") == "ready" and (entry.state in ["cooling", "active"] or int(entry.charges) < int(was.charges)):
			meet(slot)
			_count_use(slot)
		# Whoever picks a tool sees the one that is now in hand. The gun is in hand from the start and says nothing.
		if entry.has("gear_mark") or entry.has("kit_mark") or slot != "weapon" and entry.get("selected", false):
			meet(slot)
		_was[slot] = {"state": entry.state, "charges": entry.charges}
	return slots.filter(func(entry): return met(String(entry.get("slot", entry.id))))
