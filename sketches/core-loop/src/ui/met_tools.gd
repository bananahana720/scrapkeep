extends RefCounted

# A tool joins the display when its player first meets it: the first use or pick, the first key plate that
# offers it, or the moment it is fitted. Before that it is not there, so a new player never faces
# a row of unknown pictures. Whoever has finished a run knows them all.

const KEY := "tool:"
const VERBS := {"harpoon": "line", "boost": "movement", "slam": "smash", "fire": "weapon", "active": "active", "ultimate": "ultimate"}

var _profile
var _veteran := Callable()
var _was := {}
var _new := {}


func setup(profile, events, veteran: Callable) -> void:
	_profile = profile
	_veteran = veteran
	if events != null and events.has_signal("prompt_shown"):
		events.prompt_shown.connect(func(verb: String):
			if VERBS.has(verb):
				meet(VERBS[verb]))


func met(slot: String) -> bool:
	return _new.has(slot) or _profile == null or _profile.discovered(KEY + slot) or _veteran.is_valid() and _veteran.call()


func meet(slot: String) -> void:
	if met(slot):
		return
	_new[slot] = true
	_profile.mark_discovered(KEY + slot)


# The tools of `slots` this player has met. A use is seen in the slot itself.
func known(slots: Array) -> Array:
	for entry in slots:
		var slot := String(entry.get("slot", entry.id))
		var was: Dictionary = _was.get(slot, {})
		if was.get("state", "") == "ready" and (entry.state in ["cooling", "active"] or int(entry.charges) < int(was.charges)):
			meet(slot)
		# Whoever picks a tool sees the one that is now in hand. The gun is in hand from the start and says nothing.
		if entry.has("gear_mark") or entry.has("kit_mark") or slot != "weapon" and entry.get("selected", false):
			meet(slot)
		_was[slot] = {"state": entry.state, "charges": entry.charges}
	return slots.filter(func(entry): return met(String(entry.get("slot", entry.id))))
