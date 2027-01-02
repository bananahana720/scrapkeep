extends RefCounted

const JuryRig := preload("res://src/build/jury_rig_synergies.gd")
const PartResource := preload("res://src/build/part_resource.gd")
const Gear := preload("res://src/core/field_tools.gd")
const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Elements := preload("res://src/build/elements.gd")

signal reacted(words: String, at: Vector3)

const LOADOUTS: Array[Array] = [
	[&"magnetized_sawblades", &"arc_welder_dash", &"brine_tap_vent"],
	[&"caustic_bore_auger", &"tremor_pile_driver", &"cryo_slurry_manifold"],
	[&"choir_arc_lance", &"gale_shear_slipstream", &"overclock_capacitor_shunt"],
]
const RECIPES := {
	1: ["Weld line", "Arc spray", [&"caustic_bore_auger", &"arc_welder_dash", &"overclock_capacitor_shunt"]],
	2: ["Deep quench", "Hot bore", [&"caustic_bore_auger", &"tremor_pile_driver", &"thermite_flail_spool"]],
	3: ["Cold lance", "Storm rail", [&"choir_arc_lance", &"arc_welder_dash", &"overclock_capacitor_shunt"]],
}

# How hard the fitted parts hit, park by park; the last number holds for every later park. They carry a pilot who
# holds nothing yet, then step back so that the parts the player picks are what counts.
const STRENGTH: Array[float] = [1.0, 0.5, 0.25]

const PAIR_SECONDS := 2.0
const RESET_SECONDS := 1.5
const RELAY_BOLT := {
	"damage": 24.0, "kind": "arc", "color": Palette.ARC, "source": "item_proc",
	"chain_jumps": 3, "chain_range": 14.0, "chain_falloff": 0.75,
	"knock": EventKinds.IMPACT["proc"]["knock"],
}

var last_reaction := ""
var _world := 1
var _choices := {}
var _ctx
var _rig := JuryRig.new()
var _charged_until := -1.0
var _relay_ready := 0.0
var _first := {}
var _pending := {}
var _vent_ready := 0.0
var _reeled := false


func setup(ctx) -> void:
	_ctx = ctx
	ctx.player.swing_launched.connect(_on_swing)
	ctx.events.run_started.connect(func(_pilot: String): _choices.clear())
	ctx.events.stage_entered.connect(_equip_stage)
	ctx.events.shot_fired.connect(_shot)
	ctx.events.boosted.connect(_dash)
	ctx.events.dashed.connect(_dash)


func _equip_stage(stage: int, _retry: bool) -> void:
	_world = _ctx.stages.world_of(stage)
	# The first park of a world has its plain recipe, the last one the other.
	_choices[_world] = 1 if _ctx.stages.last_of(_world) == stage else 0
	_equip()


func recipes(world := -1) -> Array:
	if world == -1:
		world = _world
	if not RECIPES.has(world):
		return []
	var row: Array = RECIPES[world]
	return [
		{"id": "standard_%d" % world, "name": row[0], "parts": LOADOUTS[world - 1].duplicate()},
		{"id": "custom_%d" % world, "name": row[1], "parts": row[2].duplicate()},
	]


func equipped_parts() -> Array:
	return _rig.equipped_ids()


func strength() -> float:
	return STRENGTH[clampi(_ctx.run.stage, 1, STRENGTH.size()) - 1]


func select_recipe(recipe_id, index := -1) -> bool:
	var options := recipes()
	if recipe_id is String:
		index = options.find_custom(func(option): return option.id == recipe_id)
	elif recipe_id != _world:
		return false
	if index < 0 or index >= options.size():
		return false
	_choices[_world] = index
	_equip()
	return true


# For a tool that measures the pilot alone.
func take_out() -> void:
	_rig.clear()


func _equip() -> void:
	_rig.clear()
	_rig.env_tags.clear()
	last_reaction = ""
	var options := recipes()
	var parts: Array = options[_choices.get(_world, 0)].parts if not options.is_empty() else _plain_parts(_ctx.run.stage)
	for id in parts:
		_rig.equip_by_id(id)


# A world without recipes of its own carries the plain parts of its place in the run, two parks to a set.
static func _plain_parts(stage: int) -> Array:
	return LOADOUTS[clampi((stage - 1) >> 1, 0, LOADOUTS.size() - 1)]


func step(delta: float, speed: float) -> void:
	if _ctx.flow.in_stage():
		_rig.env_tags.step(delta)
		_rig.step(delta, speed, _ctx.player.shown_position())


func jury_chains() -> int:
	return _rig.synergies_log().size()


func _dash(direction: Vector3) -> void:
	if _ctx.flow.in_stage():
		_trigger(PartResource.TRIG_ON_DASH, _ctx.player.shown_position(), direction)


func _shot(_weapon: String, origin: Vector3, to: Vector3) -> void:
	if _ctx.flow.in_stage():
		_trigger(PartResource.TRIG_ON_WEAPON_FIRE, origin, to - origin)


func _trigger(trigger: StringName, origin: Vector3, direction: Vector3) -> void:
	var at := origin + direction.normalized() * 6.0
	var nearby: Array = _ctx.build.enemies_near(at, 18.0, 8)
	var targets := []
	for i in nearby.size():
		targets.append({"id": str(i), "pos": nearby[i].global_position})
	var result := _rig.dispatch(trigger, {
		"origin": origin, "dir": direction, "target_pos": at,
		"ball_speed_mps": _ctx.player.planar_velocity().length(), "targets": targets,
	})
	if not result.reactions.is_empty():
		var reaction: Dictionary = result.reactions[0]
		last_reaction = reaction.name
		reacted.emit(last_reaction, reaction.origin)
	for hit in result.chain_hits:
		var enemy = nearby[int(hit.target_id)]
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			_ctx.build.item_hit(enemy, hit.damage * strength())


func reset() -> void:
	_charged_until = -1.0
	_relay_ready = 0.0
	_first.clear()
	_pending.clear()
	_vent_ready = 0.0
	_reeled = false


func relay_armed_left() -> float:
	if _ctx == null or _ctx.run == null or _charged_until < 0.0 or not _ctx.flow.in_play() or not Gear.fitted(_ctx.run, Gear.RELAY):
		return 0.0
	return maxf(0.0, _charged_until - float(_ctx.run.stage_time))


func armed_buff_row() -> Dictionary:
	var armed := relay_armed_left()
	if armed <= 0.0:
		return {}
	var row: Dictionary = Gear.ROWS[Gear.RELAY]
	return {
		"id": Gear.RELAY, "icon": row["icon"], "tone": Palette.ARC, "shape": "spark",
		"filament": "chain", "kind": "timer", "duration_s": PAIR_SECONDS, "left_s": armed,
		"frac": clampf(armed / PAIR_SECONDS, 0.0, 1.0), "rail_min_s": 0.25, "label": row["name"],
	}


# The horde can reissue the same node between impacts.
static func _hull(enemy: Node3D) -> Dictionary:
	return {"body": enemy, "epoch": enemy.get("spawn_epoch"), "at": enemy.global_position}


static func _live(hull: Dictionary) -> Node3D:
	if not is_instance_valid(hull.body):
		return null
	var body: Node3D = hull.body
	if not body.is_inside_tree() or body.is_queued_for_deletion() or body.get("spawn_epoch") != hull.epoch:
		return null
	if body.has_method("is_dead") and body.is_dead():
		return null
	return body


func ram(enemy: Node3D) -> void:
	if not Gear.fitted(_ctx.run, Gear.RELAY) or not _ctx.flow.in_play() or not _pending.is_empty():
		return
	var now: float = _ctx.run.stage_time
	if now + 0.000001 < _relay_ready or _ctx.spawner.pending_strike_source() == "disc_punt":
		return
	var hit: Dictionary = _ctx.spawner.pending_strike_result(enemy)
	if hit.get("guarded", false) or (hit.get("contact", false) and float(hit.get("gain", 0.0)) <= 0.0):
		return
	if now > _charged_until + 0.000001:
		_charged_until = now + PAIR_SECONDS
		_first = _hull(enemy)
		_ctx.spawner.effects.spark(_first.at + Vector3.UP * 0.5, Palette.ARC)
		_ctx.events.field_tool.emit(Gear.RELAY, "armed", _first.at)
	elif not is_instance_valid(_first.body) or _first.body != enemy or _first.epoch != enemy.get("spawn_epoch"):
		_pending = _hull(enemy)
		_relay_ready = now + RESET_SECONDS
		_charged_until = -1.0


func discharge() -> void:
	if _pending.is_empty():
		return
	var pair := [_pending, _first]
	_first = {}
	var at: Vector3 = pair[0].at
	var line: Vector3 = at - pair[1].at
	var spawner = _ctx.spawner
	spawner.effects.arc(pair[1].at, at, Palette.ARC)
	var struck := []
	for hull in pair:
		var enemy := _live(hull)
		if enemy != null:
			struck.append(enemy)
			spawner.apply_kit_hit(enemy, RELAY_BOLT.kind, RELAY_BOLT.damage, line,
				{"knock": RELAY_BOLT.knock * 0.5, "part": Gear.RELAY, "source": RELAY_BOLT.source})
			if _pending.is_empty():
				return
		line = -line
	var bolt := RELAY_BOLT.duplicate()
	bolt.chain_jumps -= struck.size()
	bolt.exclude = struck
	spawner.chain_from(null, at, bolt)
	if _pending.is_empty():
		return
	_pending = {}
	_ctx.build.apply_element("arc", at, Gear.RELAY)
	_ctx.events.field_tool.emit(Gear.RELAY, "active", at)


func slam(at: Vector3) -> void:
	if _ctx.flow.in_stage():
		_trigger(PartResource.TRIG_ON_SLAM, at, _ctx.player.planar_velocity())
		if _rig.listens_for(PartResource.TRIG_ON_PROP_RUPTURE):
			_trigger(PartResource.TRIG_ON_PROP_RUPTURE, at, _ctx.player.planar_velocity())
		_rig.attempt_redline_vent(at, _ctx.player.planar_velocity().length())
	if not Gear.fitted(_ctx.run, Gear.BELLOWS) or not _ctx.flow.in_play():
		return
	var now: float = _ctx.run.stage_time
	if now + 0.000001 < _vent_ready:
		return
	_vent_ready = now + float(Elements.resolve("heat", "water").seconds)
	_ctx.build.field.vent_steam(at, Gear.BELLOWS)
	_ctx.events.field_tool.emit(Gear.BELLOWS, "active", at)


func landed() -> void:
	_reeled = false


func _on_swing(at: Vector3) -> void:
	if _reeled or not Gear.fitted(_ctx.run, Gear.REEL) or not _ctx.flow.in_play():
		return
	if _ctx.player.bank_air_jump():
		_reeled = true
		_ctx.events.field_tool.emit(Gear.REEL, "active", at)
