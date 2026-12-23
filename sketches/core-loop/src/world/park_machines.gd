extends RefCounted
# Every machine that can appear in a park, so that loading can prepare them all. Waves, park events, outposts, altars,
# relays, arenas, yards and crews send only what lives there (PackMuster keeps strangers out); the rest are the big
# machines, the Warden's guard and what a boss calls.

const Roster := preload("res://src/combat/roster.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const Director := preload("res://src/world/director.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const WARDEN_GUARDS := {Roster.SWARM: ["swarm_remnant", "lamp_swarm"]}
const BOSS_SENDS := {"brindle": ["lobber"], "waking": ["crew_fitter"]}


static func kinds(row: Dictionary, stages, boss := "") -> Array:
	var world := int(row.get("world", 0))
	var out := Director.kinds_sent(row, stages)
	for kind: String in Roster.ROWS:
		if PackMuster.governs(kind) and PackMuster.lives(kind, world, int(row.stage)) and Roster.built(kind):
			_add(out, kind)
	# A relay, an elite arena and a park event call the world's big machine; another waits at its own site.
	_add(out, ParkDefs.MINIBOSSES.get(world, ""))
	_add(out, RogueDirector.KINDS.get(world, ""))
	# The hammer: elite arenas of every world call it, and it stands in where another cannot be made.
	_add(out, "miniboss")
	for kind: String in WARDEN_GUARDS.get(row.get("warden_family", ""), []) + BOSS_SENDS.get(boss, []):
		_add(out, kind)
	return out


static func _add(out: Array, kind: String) -> void:
	if kind != "" and kind not in out:
		out.append(kind)
