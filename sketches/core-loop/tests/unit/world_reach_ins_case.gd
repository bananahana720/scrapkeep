extends RefCounted

const EventGround := preload("res://src/world/events/event_ground.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const Placement := preload("res://src/world/park/park_placement.gd")
const Gorge := preload("res://src/world/map_gorge.gd")
const SourceScan := preload("res://tests/support/source_scan.gd")
const GUARDED := ["world/events/event_ground.gd", "world/park/park_map.gd", "world/park/park_schema.gd", "world/park/park_recipes.gd", "world/park/park_placement.gd",
	"world/activity_view.gd", "world/event_director.gd", "world/park/park_terrain.gd", "presentation/park_sites.gd"]
const PRELOAD_ALIAS := "const\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:?=\\s*preload\\(\"res://src/([a-z0-9_/]+\\.gd)\"\\)"
const STRING_REACH := "\\.(?:get|get_indexed)\\(\\s*(?:NodePath\\(\\s*)?[&^]?[\"']_[a-z](?=[\\w:]*[\"']\\s*\\))|\\.(?:set|set_indexed|call|callv|call_deferred|set_deferred|has_method)\\(\\s*(?:NodePath\\(\\s*)?[&^]?[\"']_[a-z]|Callable\\((?!\\s*self\\s*,)\\s*[^,()]+,\\s*[&^]?[\"']_[a-z]|[\"']_[a-z]\\w*[\"']\\s+(?:not\\s+)?in\\s+(?!self(?![\\w.]))[A-Za-z_]"
const HOST_REACH := "host\\._[a-z]|\\._sync_dressing\\b"
const SITES_REACH := "sites\\._[a-z]"


func run(t) -> void:
	t.eq("EventGround.rectangle returns four corners",
		EventGround.rectangle(Vector2(-1.0, -2.0), Vector2(3.0, 4.0)),
		[Vector2(-1.0, -2.0), Vector2(3.0, -2.0), Vector2(3.0, 4.0), Vector2(-1.0, 4.0)])
	t.eq("ParkMap.v2 converts a 2-element array", ParkMap.v2([3.0, -4.0]), Vector2(3.0, -4.0))
	t.near("ParkMap.yaw_dir(90) x", ParkMap.yaw_dir(90.0).x, 1.0, 0.0001)
	t.near("ParkMap.yaw_dir(90) y", ParkMap.yaw_dir(90.0).y, 0.0, 0.0001)
	t.check("ParkSchema.is_vec accepts matching numeric array", ParkSchema.is_vec([1, 2.5], 2))
	t.check("ParkSchema.is_vec rejects wrong length", not ParkSchema.is_vec([1], 2))
	t.eq("ParkSchema.lead_floor for flood_fill",
		ParkSchema.lead_floor({"family": "natural", "kind": "flood_fill", "effect": {}}),
		ParkSchema.LEAD_GROUND_S)
	t.check("Placement.within checks rarities", Placement.within(["common"], Placement.PAY_ONLINE))
	t.check("Placement.within rejects disallowed rarity", not Placement.within(["rare"], Placement.PAY_ONLINE))
	t.eq("Placement.pay reads rarities", Placement.pay({"rarities": ["rare"]}), {"rarities": ["rare"], "named": ""})

	var gorge := Gorge.new()
	var start: Vector3 = gorge.marble_path[0]
	t.check("Gorge.in_marble_chute is true on marble_path start", gorge.in_marble_chute(start.x, start.z))
	t.check("Gorge.in_marble_chute is false far off marble_path", not gorge.in_marble_chute(190.0, 190.0))

	var src: Array[String] = ["res://src"]
	t.eq("no terrain._ reach-ins in src/",
		SourceScan.matching(t, src, "terrain\\._[a-z]"), [])
	t.eq("fixture control: the alias pattern reads a function-local const",
		SourceScan.search(t, "\tconst Foo = preload(\"res://src/world/park/park_map.gd\")\n", SourceScan.DECLARATION + PRELOAD_ALIAS).map(func(m: RegExMatch) -> String: return m.get_string(1)), ["Foo"])
	t.eq("fixture control: the alias pattern reads a load outside src/world",
		SourceScan.search(t, "const Sites := preload(\"res://src/presentation/park_sites.gd\")\n", SourceScan.DECLARATION + PRELOAD_ALIAS).map(func(m: RegExMatch) -> String: return m.get_string(2)), ["presentation/park_sites.gd"])
	var aliases := {}
	var declared := SourceScan.captures(t, src, SourceScan.DECLARATION + PRELOAD_ALIAS)
	for path in declared:
		for row in declared[path]:
			if path != "res://src/" + row[2]:
				aliases.get_or_add(row[2], {})[row[1]] = true
	for module in GUARDED:
		var names: Array = aliases.get(module, {}).keys()
		names.sort()
		t.check("src/ preloads %s under an alias" % module, not names.is_empty(), "no alias found")
		t.eq("no %s reach-ins in src/ through %s" % [module, names],
			SourceScan.matching(t, src, "(?<![A-Za-z0-9_])(?:%s|(?:pre)?load\\(\"res://src/%s\"\\))\\._[a-z]" % ["|".join(names), module.replace(".", "\\.")]), [])
	var reaches := {}
	var reached := SourceScan.captures(t, src, STRING_REACH)
	for path in reached:
		reaches[path] = reached[path].size()
	t.eq("only these src/ files reach a private member by string name, this many times each", reaches, {
		"res://src/combat/combat.gd": 1,
		"res://src/combat/consumable_runtime.gd": 1,
		"res://src/combat/counter.gd": 1,
		"res://src/combat/dispatcher.gd": 2,
		"res://src/combat/flail.gd": 3,
		"res://src/combat/foreman.gd": 1,
		"res://src/combat/grapple_mutations.gd": 1,
		"res://src/combat/kest_kit.gd": 2,
		"res://src/combat/prop_crew.gd": 1,
		"res://src/combat/rivet_kit.gd": 1,
		"res://src/combat/roster_dig.gd": 1,
		"res://src/combat/warden_swarm.gd": 1,
		"res://src/presentation/bake_warm.gd": 1,
	})
	t.eq("fixture control: the string-reach pattern finds a planted get, set, Callable on another object, in, not in, get_indexed, set_indexed, single-quoted call and single-quoted get, and passes a tween, a dictionary has, a Callable on self, an in on a list and a dictionary get with a default",
		SourceScan.search(t, "\tvar nodes = module.get(\"_part_nodes\")\n\tdrop.set(&\"_cartridge_node\", model)\n\ttween.tween_property(self, \"_pop\", 1.0, 0.2)\n\tif row.has(\"_meta\"):\n"
			+ "\tvar hit := Callable(fleet.combat, \"_on_player_hit\")\n\tif \"_rest\" in ally:\n\tif \"_rest\" not in ally:\n\tvar p = node.get_indexed(\"_pose:origin\")\n"
			+ "\tnode.set_indexed(^\"_pose:origin\", v)\n\tnode.call('_tear')\n\tvar r = node.get('_rest')\n"
			+ "\tvar own := Callable(self, \"_hit_ball\")\n\tif \"_x\" in [\"_x\"]:\n\tif layout.get(\"_closure_key\", []) != key:\n", STRING_REACH).map(func(m: RegExMatch) -> String: return m.get_string()),
		[".get(\"_p", ".set(&\"_c", "Callable(fleet.combat, \"_o", "\"_rest\" in a", "\"_rest\" not in a", ".get_indexed(\"_p", ".set_indexed(^\"_p", ".call('_t", ".get('_r"])
	t.eq("fixture control: the string-reach pattern finds a NodePath get, a NodePath set and an in on self.combat, and passes a spaced Callable on self and an in on self",
		SourceScan.search(t, "\tvar own := Callable( self, \"_hit_ball\")\n\tif \"_x\" in self:\n\tvar q = node.get(NodePath(\"_pose\"))\n\tnode.set(NodePath(\"_pose\"), v)\n\tif \"_y\" in self.combat:\n", STRING_REACH).map(func(m: RegExMatch) -> String: return m.get_string()),
		[".get(NodePath(\"_p", ".set(NodePath(\"_p", "\"_y\" in s"])
	t.eq("no host._ or ._sync_dressing reach-ins in src/",
		SourceScan.matching(t, src, HOST_REACH), [])
	t.eq("fixture control: the host-reach pattern finds a planted host._ and ._sync_dressing and passes the public names",
		SourceScan.search(t, "\thost._frame()\n\tref.get_ref()._sync_dressing()\n\thost.frame()\n\thost.sync_dressing()\n", HOST_REACH).map(func(m: RegExMatch) -> String: return m.get_string()),
		["host._f", "._sync_dressing"])
	t.eq("no screens._press reach-ins in src/",
		SourceScan.matching(t, src, "screens\\._press\\b"), [])
	t.eq("only map_gorge.gd names _polyline_channel in src/",
		SourceScan.matching(t, src, "_polyline_channel"), ["res://src/world/map_gorge.gd"])
	t.eq("no sites._ reach-ins in src/",
		SourceScan.matching(t, src, SITES_REACH), [])
	t.eq("fixture control: the sites-reach pattern finds a planted sites._cells and sites._keep and passes sites.rows_near and sites.keepouts",
		SourceScan.search(t, "\tvar near = sites._cells.get(k, [])\n\tc.sites._keep = rows\n\tvar ok = sites.rows_near(p)\n\tvar k = sites.keepouts\n", SITES_REACH).map(func(m: RegExMatch) -> String: return m.get_string()),
		["sites._c", "sites._k"])
	t.eq("no director._park_families reach-ins in src/",
		SourceScan.matching(t, src, "director\\._park_families"), [])
	t.eq("only sim_clock.gd declares threaded_in_bot_runs",
		SourceScan.matching(t, ["res://src", "res://tools", "res://tests"], "(?m)^\\s*(?:static\\s+)?var\\s+threaded_in_bot_runs\\b"),
		["res://src/core/sim_clock.gd"])
