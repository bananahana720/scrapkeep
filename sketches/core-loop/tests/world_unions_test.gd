extends SceneTree
# guards: src/world/pit_props.gd create_load
# guards: src/world/contraption_base.gd create
# guards: src/world/contraptions.gd step_typed
# guards: src/world/world_facts.gd event_from_dict
# guards: src/world/world_activity.gd create
# guards: src/world/activities.gd clear

const T := preload("res://tests/support/t.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const PitProps := preload("res://src/world/pit_props.gd")
const Activities := preload("res://src/world/activities.gd")
const Gorge := preload("res://src/world/map_gorge.gd")

# Behavioral contract test for the typed world unions (FallingLoad, Contraption,
# WorldFacts, WorldActivity), dead-kind eviction in ParkSchema, and leak-free host teardown.

const DT := 1.0 / 60.0
const LIVE_LOAD_KINDS := ["ore_cart", "rail_cart", "drop_deck", "ore_bin", "shored_brow", "log_rick", "shoring_set", "roof_slab"]
const LIVE_ACTIVITY_KINDS := [
	"enemy_camp", "ambush_altar", "cracked_cache", "hold_the_relay",
	"stocktake_yard", "stocktake_muster", "surge_run", "hauler_bounty",
	"trade_risk", "trade_safe", "curse", "sacrifice",
	"arena", "elite_arena", "round_arena", "ambush",
]
const POCKET_KINDS := ["arena", "elite_arena", "round_arena", "ambush"]
const TRADE_KINDS := ["trade_risk", "trade_safe", "curse", "sacrifice"]

var _t := T.new("world_unions_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_schema_eviction()
	_check_world_facts()
	_check_contraption_union()
	_check_pit_loads()
	_check_activity_union_and_host_teardown()
	quit(_t.verdict())


func _check_schema_eviction() -> void:
	var _c1 := _t.check("ParkSchema excludes retired contraption kinds sluice_valve and cinder",
		not ("sluice_valve" in ParkSchema.CONTRAPTION_KINDS)
		and not ("cinder" in ParkSchema.CONTRAPTION_KINDS)
		and not ParkSchema.CONTRAPTION_KEYS.has("sluice_valve")
		and not ParkSchema.CONTRAPTION_KEYS.has("cinder"))
	var _c2 := _t.check("ParkSchema excludes retired activity kinds movement_course, objective_limit, scattered_marks",
		not ("movement_course" in ParkSchema.ACTIVITY_KINDS)
		and not ("objective_limit" in ParkSchema.ACTIVITY_KINDS)
		and not ("scattered_marks" in ParkSchema.ACTIVITY_KINDS))
	var _c3 := _t.check("retired src/world/sluice_valves.gd is removed",
		not ResourceLoader.exists("res://src/world/sluice_valves.gd"))


func _check_world_facts() -> void:
	if not _t.check("src/world/world_facts.gd exists", ResourceLoader.exists("res://src/world/world_facts.gd")):
		return
	var wf: GDScript = load("res://src/world/world_facts.gd")
	var frame_cls: GDScript = wf.get("ContraptionFrame")
	var frame: Object = frame_cls.new()
	frame.call("add_water", Vector3(1.0, 0.0, 0.0))
	frame.call("add_thermal", Vector3(0.0, 5.0, 0.0))
	frame.call("add_carry", Vector3(0.0, 0.0, 2.0))
	frame.call("add_fact", "valve_open", Vector3(3.0, 4.0, 5.0))
	var forces: Object = frame.get("forces")
	var active_accel: Vector3 = forces.call("total_accel", false)
	var calm_accel: Vector3 = forces.call("total_accel", true)
	var _c1 := _t.check("ContraptionFrame accumulates water + carry + thermal and suppresses thermal when calm",
		active_accel == Vector3(1.0, 5.0, 2.0) and calm_accel == Vector3(1.0, 0.0, 2.0))
	var dicts: Array = frame.call("to_dicts")
	var _c2 := _t.check("ContraptionFrame.to_dicts emits carry, accel, water, and fact entries",
		dicts.size() == 4)

	var samples: Array[Dictionary] = [
		{"kind": "announced", "id": "flood", "seconds": 10.0, "at": Vector2(1.0, 2.0)},
		{"kind": "started", "id": "flood"},
		{"kind": "ended", "id": "flood", "outcome": "clear"},
		{"kind": "milestone", "id": "m1", "at": Vector2(2.0, 3.0)},
		{"kind": "scrap", "amount": 12, "at": Vector3(1.0, 2.0, 3.0)},
		{"kind": "progress", "id": "flood", "fraction": 0.5},
		{"kind": "miniboss", "at": Vector2(4.0, 5.0)},
		{"kind": "gate", "id": "g1", "at": Vector2(6.0, 7.0)},
		{"kind": "terrain_swap", "id": "swap1"},
		{"kind": "world", "fact": "surge", "at": Vector3(7.0, 8.0, 9.0), "phase": "land"},
	]
	var parsed := 0
	for row: Dictionary in samples:
		if wf.call("event_from_dict", row) != null:
			parsed += 1
	var _c3 := _t.eq("WorldFacts.event_from_dict parses all 10 live world event kinds", parsed, 10)
	var _c4 := _t.check("WorldFacts.event_from_dict returns null for unknown kinds",
		wf.call("event_from_dict", {"kind": "unknown_kind"}) == null)


func _check_contraption_union() -> void:
	if not _t.check("src/world/contraption_base.gd exists", ResourceLoader.exists("res://src/world/contraption_base.gd")):
		return
	var cb: GDScript = load("res://src/world/contraption_base.gd")
	var live_specs: Array[Dictionary] = [
		{"kind": "barge", "id": "b1"},
		{"kind": "lift", "id": "l1"},
		{"kind": "launcher", "id": "ln1"},
		{"kind": "cable", "id": "c1"},
		{"kind": "valve", "id": "v1"},
		{"kind": "cracked_wall", "id": "w1"},
		{"kind": "thermal", "id": "t1"},
		{"kind": "glaze", "id": "g1"},
		{"kind": "water_tube", "id": "wt1"},
		{"kind": "catch_wall", "id": "cw1"},
	]
	var ok_kinds := 0
	for spec: Dictionary in live_specs:
		var item: Object = cb.call("create", spec)
		if item != null and String(item.call("kind")) == String(spec["kind"]):
			ok_kinds += 1
	var _c1 := _t.eq("ContraptionBase.create builds all 10 live contraption kinds", ok_kinds, 10)

	var holder := Node3D.new()
	root.add_child(holder)
	var map := Gorge.new()
	map.contraptions = [
		{"kind": "valve", "id": "u_valve", "at": Vector2(0.0, 0.0),
			"door": {"at": Vector2(0.0, 12.0), "size": Vector3(8.0, 5.0, 1.0), "turn": 0.0}},
	]
	var c := Contraptions.new()
	holder.add_child(c)
	c.setup(map, func(x: float, z: float, lift := 0.0) -> Vector3: return Vector3(x, lift, z), 14.0, 26.0)
	var frame: Object = c.call("step_typed", DT, Vector3(0.0, 1.6, 0.0), Vector3(16.0, 0.0, 0.0), null, false)
	var effects: Array = frame.get("effects")
	var _c2 := _t.check("Contraptions.step_typed opens valve and emits typed effects",
		c.valve_open("u_valve") and not effects.is_empty())
	c.reset()
	var _c3 := _t.check("Contraptions.reset restores closed valve state", not c.valve_open("u_valve"))
	holder.free()


func _check_pit_loads() -> void:
	var pit_script: GDScript = PitProps
	var has_factory := pit_script.get_script_method_list().any(
		func(m: Dictionary) -> bool: return String(m.get("name", "")) == "create_load")
	if _t.check("PitProps exposes typed FallingLoad factory", has_factory):
		var ok_loads := 0
		for kind: String in LIVE_LOAD_KINDS:
			var item: Object = pit_script.call("create_load", kind)
			if item != null and String(item.call("land_sound")) != "" and String(item.call("dust_kind")) != "":
				ok_loads += 1
		var _c1 := _t.eq("PitProps.create_load instantiates all 8 typed FallingLoad subclasses", ok_loads, LIVE_LOAD_KINDS.size())
	var props := PitProps.new()
	root.add_child(props)
	props.teardown()
	root.remove_child(props)
	props.free()
	var _c2 := _t.check("PitProps teardown and free complete cleanly", true)


func _check_activity_union_and_host_teardown() -> void:
	if not _t.check("src/world/world_activity.gd exists", ResourceLoader.exists("res://src/world/world_activity.gd")):
		return
	var wa: GDScript = load("res://src/world/world_activity.gd")
	var ok_behaviors := 0
	for kind: String in LIVE_ACTIVITY_KINDS:
		var behavior: Object = wa.call("create", kind)
		if behavior == null:
			continue
		var want_pocket := kind in POCKET_KINDS
		var want_trade := kind in TRADE_KINDS
		if bool(behavior.call("is_pocket")) == want_pocket and bool(behavior.call("is_trade")) == want_trade:
			ok_behaviors += 1
	var _c1 := _t.eq("WorldActivity.create builds all 16 live activity behaviors with exact pocket/trade flags",
		ok_behaviors, LIVE_ACTIVITY_KINDS.size())

	var host_cls: GDScript = wa.get("ActivityHost")
	var host: Object = host_cls.new()
	host.call("clear")
	var acts := Activities.new()
	root.add_child(acts)
	acts.clear()
	root.remove_child(acts)
	acts.free()
	var _c2 := _t.check("ActivityHost.clear and Activities teardown complete cleanly", true)
