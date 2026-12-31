extends SceneTree
# Loading prepares every machine that can appear in a park; one it does not know freezes the picture when it first
# opens for the ball. Each source is read from its own table here and must be in the list.
# PLANT --plant=missing -> [park 1, activities: all prepared]: the hammer is taken off the list

const T := preload("res://tests/support/t.gd")
const ParkMachines := preload("res://src/world/park_machines.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Roster := preload("res://src/combat/roster.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const Dispatcher := preload("res://src/combat/dispatcher.gd")
const Director := preload("res://src/world/director.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")
const Activities := preload("res://src/world/activities.gd")
const AmbushAltar := preload("res://src/world/ambush_altar.gd")
const SurvivalCount := preload("res://src/world/survival_count.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const Terrain := preload("res://src/world/terrain.gd")

var _t := T.new("park_machines_test")


func _initialize() -> void:
	var terrain := Terrain.new(ParkDefs)
	for row: Dictionary in ParkDefs.DEFS:
		var world := int(row.world)
		var stage := int(row.stage)
		var listed := ParkMachines.kinds(row, ParkDefs)
		if T.plant_active("--plant=missing"):
			listed.erase("miniboss")
		var park: Dictionary = terrain.map_for(stage).park
		var lock: Dictionary = LockRows.row(row.map).lock
		var sources := {
			"waves": Director.kinds_sent(row, ParkDefs),
			"park events": park.event_rows.map(func(event): return event.effect.get("miniboss", "")),
			"relay": [Activities.miniboss_kind_for_world(world)] + _cast(Activities.RULES.hold_the_relay.pack, world, stage),
			"elite arena": _cast(Activities.RULES.elite_arena.pack, world, stage),
			"altar": _cast(AmbushAltar.PACK, world, stage),
			"yard locks": _cast(lock.waves.reduce(func(all, wave): return all + wave, []) + [lock.get("sentry", {}).get("kind", ""), lock.overtime.elite], world, stage),
			"rising threat": Roster.THREAT_REINFORCEMENTS.get(row.get("ancient", ""), []),
			"stocktake": SurvivalCount.new(world).pack(5),
			"site machine": [RogueDirector.KINDS[world]],
		}
		sources["activities"] = []
		for rule: Dictionary in Activities.RULES.values():
			sources.activities += _cast(rule.get("pack", []) + [rule.get("kind", "")], world, stage)
		if "dispatcher" in listed:
			sources["dispatcher"] = Dispatcher.ESCALATION.map(func(drop): return drop.kind)
		sources["placed in the park"] = _named(park)
		for source: String in sources:
			var missing: Array = sources[source].filter(func(kind): return kind != "" and kind not in listed)
			_t.check("park %d, %s: all prepared" % [stage, source], missing.is_empty(), str(missing))
		var lost := listed.filter(func(kind): return BakeWarm.kit_of(kind) == null)
		_t.check("park %d: loading can build each of its %d machines" % [stage, listed.size()], lost.is_empty(), str(lost))
	quit(_t.verdict())


func _cast(kinds: Array, world: int, stage: int) -> Array:
	return kinds.filter(func(kind): return kind != "").map(func(kind): return PackMuster.stand_in(kind, world, stage))


# Every machine a park's own file puts somewhere: homes, perches, hung machines.
func _named(value: Variant) -> Array:
	var out := []
	if value is Dictionary:
		for key in value:
			if key in ["enemy", "kind"] and value[key] is String and Roster.has(value[key]):
				out.append(value[key])
			out += _named(value[key])
	elif value is Array:
		for each in value:
			out += _named(each)
	return out
