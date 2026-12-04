extends RefCounted

const PhysicsLayers := preload("res://src/core/physics_layers.gd")
const Groups := preload("res://src/core/groups.gd")
const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const PlatedBrute := preload("res://src/combat/plated_brute.gd")
const SourceScan := preload("res://tests/support/source_scan.gd")

const GROUP_CALLS := "(?:add_to_group|is_in_group|get_nodes_in_group|get_first_node_in_group|get_node_count_in_group|remove_from_group|call_group|notify_group|set_group|has_group)"
const GROUP_FLAG_CALLS := "(?:call_group_flags|notify_group_flags|set_group_flags)"
const RAW_GROUP_CALL := "(?m)^[^#\\n]*(?:" + GROUP_CALLS + "\\(\\s*&?\"|" + GROUP_FLAG_CALLS + "\\(\\s*[^,()\\n]+,\\s*&?\")"
const ASSIGN := "\\s*(?::[^=\\n]*)?:?=\\s*"
const GROUP_CONSTANT := SourceScan.DECLARATION + "const\\s+(\\w*GROUP)" + ASSIGN + "&?\"([^\"]+)\""
const RAW_COLLISION_VALUE := "(?m)^[^#\\n]*(?:collision_(?:layer|mask)\\s*(?:[|&^]?=|==|!=|&|\\|)\\s*\\(?\\s*\\d" \
	+ "|(?:collision_(?:layer|mask)" + ASSIGN + "|\\b[A-Z_]*_MASK\\b)[^#\\n]*\\belse\\s+\\(?\\s*\\d+(?![\\d.])" \
	+ "|[gs]et_collision_(?:layer|mask)_value\\(\\s*\\d" \
	+ "|(?<![\\w.])\\d+\\s+if\\b[^#\\n]*\\belse\\b[^#\\n]*\\b[A-Z_]*_MASK\\b)"
const RAW_RAY_MASK := "PhysicsRayQueryParameters3D\\.create\\((?:[^()]|\\((?:[^()]|\\([^()]*\\))*\\))*,[^,()]*(?<![\\w.])\\d[^,()]*\\)"
const RAW_LAYER_CONSTANT := SourceScan.DECLARATION \
	+ "const\\s+\\w*(?:_MASK|LAYER_BIT|BODY_BIT|WORLD_LAYER|BALL_LAYER|ENEMY_LAYER|STAKE_LAYER|CAMERA_LAYER)" + ASSIGN + "[\\d(]"
const SHARED_WORDS := ["enemy", "telegraph", "threat"]
const OLD_GROUPS := "\\b(?:ROOM|MARKS)_GROUP\\b"
const CANDY_PROBE := "has_method\\(\\s*[\"']candy_\\w+[\"']\\s*\\)"


func run(t) -> void:
	_word_room_guard(t)
	t.eq("PhysicsLayers.NONE", PhysicsLayers.NONE, 0)
	t.eq("PhysicsLayers.WORLD_LAYER", PhysicsLayers.WORLD_LAYER, 1)
	t.eq("PhysicsLayers.BALL_LAYER", PhysicsLayers.BALL_LAYER, 2)
	t.eq("PhysicsLayers.ENEMY_LAYER", PhysicsLayers.ENEMY_LAYER, 3)
	t.eq("PhysicsLayers.CAMERA_LAYER", PhysicsLayers.CAMERA_LAYER, 4)
	t.eq("PhysicsLayers.STAKE_LAYER", PhysicsLayers.STAKE_LAYER, 8)
	t.eq("PhysicsLayers.WORLD_MASK", PhysicsLayers.WORLD_MASK, 1)
	t.eq("PhysicsLayers.BALL_MASK", PhysicsLayers.BALL_MASK, 2)
	t.eq("PhysicsLayers.ENEMY_MASK", PhysicsLayers.ENEMY_MASK, 4)
	t.eq("PhysicsLayers.CAMERA_MASK", PhysicsLayers.CAMERA_MASK, 8)
	t.eq("PhysicsLayers.STAKE_MASK", PhysicsLayers.STAKE_MASK, 128)
	t.eq("PhysicsLayers.WORLD_AND_ENEMIES_MASK", PhysicsLayers.WORLD_AND_ENEMIES_MASK, 5)

	t.eq("Augments.WORLD_MASK aliases PhysicsLayers", Augments.WORLD_MASK, PhysicsLayers.WORLD_MASK)
	t.eq("Augments.ENEMY_MASK aliases PhysicsLayers", Augments.ENEMY_MASK, PhysicsLayers.ENEMY_MASK)
	t.eq("Augments.STAKE_MASK aliases PhysicsLayers", Augments.STAKE_MASK, PhysicsLayers.STAKE_MASK)
	t.eq("Hitscan.WORLD aliases PhysicsLayers", Hitscan.WORLD, PhysicsLayers.WORLD_MASK)
	t.eq("Hitscan.WORLD_AND_ENEMIES aliases PhysicsLayers", Hitscan.WORLD_AND_ENEMIES, PhysicsLayers.WORLD_AND_ENEMIES_MASK)

	t.eq("Groups.ENEMY", Groups.ENEMY, "enemy")
	t.eq("Groups.ENEMY_SHOT", Groups.ENEMY_SHOT, "enemy_shot")
	t.eq("Groups.WORLD_TELEGRAPHS", Groups.WORLD_TELEGRAPHS, "world_telegraphs")
	t.eq("Groups.THREAT", Groups.THREAT, "threat")
	t.eq("Groups.TELEGRAPH", Groups.TELEGRAPH, "telegraph")
	t.eq("Groups.ALLY_ZONE", Groups.ALLY_ZONE, "ally_zone")
	t.eq("Groups.SLUICE_VALVE_BITE", Groups.SLUICE_VALVE_BITE, "sluice_valve_bite")
	t.eq("Groups.WORD_KEEP_CLEAR", Groups.WORD_KEEP_CLEAR, "word_keep_clear")
	t.eq("Groups.SPEECH_KEEP_CLEAR", Groups.SPEECH_KEEP_CLEAR, "speech_keep_clear")
	t.eq("Groups.FLOURISH_AVOID", Groups.FLOURISH_AVOID, "flourish_avoid")
	t.eq("Enemy.GROUP aliases Groups.ENEMY", Enemy.GROUP, Groups.ENEMY)
	t.eq("Threat.GROUP aliases Groups.THREAT", Threat.GROUP, Groups.THREAT)
	t.near("Tuning.GRAVITY", Tuning.GRAVITY, 26.0)
	t.near("Enemy.GRAVITY aliases Tuning.GRAVITY", Enemy.GRAVITY, Tuning.GRAVITY)
	t.near("PlatedBrute.FlungPlate.HURL_GRAVITY preserves 24.0", PlatedBrute.FlungPlate.HURL_GRAVITY, 24.0)

	var layer_dup_pattern := "(?m)^\\s*const\\s+(WORLD_LAYER|BALL_LAYER|WORLD_MASK)\\b"
	t.eq("no duplicate WORLD_LAYER/BALL_LAYER/WORLD_MASK in src/world",
		SourceScan.matching(t, ["res://src/world"], layer_dup_pattern), [])
	t.eq("no duplicate WORLD_LAYER/BALL_LAYER/WORLD_MASK in src/combat",
		SourceScan.matching(t, ["res://src/combat"], layer_dup_pattern), [])
	t.eq("only src/world/model_kit.gd defines func _slot_material(",
		SourceScan.matching(t, ["res://src/world"], "func _slot_material\\("), ["res://src/world/model_kit.gd"])

	t.check("src/world/find_kit.gd is removed", not FileAccess.file_exists("res://src/world/find_kit.gd"))
	t.eq("no find_kit.gd references in src/world", SourceScan.matching(t, ["res://src/world"], "find_kit\\.gd"), [])

	var brute_src := SourceScan.text(t, "res://src/combat/plated_brute.gd")
	t.check("plated_brute.gd declares HURL_GRAVITY := 24.0",
		not SourceScan.search(t, brute_src, "(?m)^\\s*const\\s+HURL_GRAVITY\\s*:=\\s*24\\.0\\b").is_empty())
	t.check("plated_brute.gd no longer declares local GRAVITY",
		SourceScan.search(t, brute_src, "(?m)^\\s*const\\s+GRAVITY\\b").is_empty())

	_gravity(t)
	_raw_groups_and_layers(t)


func _gravity(t) -> void:
	t.near("Tuning.ENGINE_GRAVITY", Tuning.ENGINE_GRAVITY, 9.8)
	t.near("Tuning.ENGINE_GRAVITY is the engine's default gravity", Tuning.ENGINE_GRAVITY,
		float(ProjectSettings.get_setting("physics/3d/default_gravity", -1.0)))

	var owner := SourceScan.DECLARATION + "const\\s+GRAVITY\\b"
	t.eq("fixture control: a GRAVITY constant is found, static, typed or plain",
		SourceScan.search(t, "const GRAVITY := 26.0\n\tstatic const GRAVITY := 9.8\nconst TAG_GRAVITY := 22.0\n"
			+ "const GRAVITY: float = 1.0\nconst GRAVITY = 1.0\n", owner).size(), 4)
	t.eq("only tuning.gd owns GRAVITY, and enemy.gd aliases it",
		SourceScan.matching(t, ["res://src"], owner), ["res://src/combat/enemy.gd", "res://src/movement/tuning.gd"])

	var world := SourceScan.DECLARATION + "const\\s+\\w*GRAVITY" + ASSIGN + "26\\.0\\b|(?m)^[^#\\n]*\\bgravity" + ASSIGN + "26\\.0\\b"
	t.eq("fixture control: the world's gravity written as 26.0 is found, typed or not",
		SourceScan.search(t, "const FLY_GRAVITY := 26.0\nvar gravity := 26.0\n\tgravity = 26.0\nconst GRAVITY := Tuning.GRAVITY\n"
			+ "const ARC_GRAVITY: float = 26.0\nvar gravity: float = 26.0\n", world).size(), 5)
	t.eq("only tuning.gd writes the world's gravity as a number",
		SourceScan.matching(t, ["res://src"], world), ["res://src/movement/tuning.gd"])

	var engine := SourceScan.DECLARATION + "const\\s+(\\w*GRAVITY)" + ASSIGN + "9\\.8\\b"
	t.eq("fixture control: a 9.8 gravity constant is captured, typed or not",
		SourceScan.search(t, "const SWAY_GRAVITY := 9.8\nconst GRAVITY := 9.81\nconst DROP_GRAVITY: float = 9.8\n", engine).map(
			func(hit: RegExMatch) -> String: return hit.get_string(1)),
		["SWAY_GRAVITY", "DROP_GRAVITY"])
	var named := {}
	var rows := SourceScan.captures(t, ["res://src"], engine)
	for path in rows:
		for row in rows[path]:
			named[path.get_file() + " " + row[1]] = true
	var names: Array = named.keys()
	names.sort()
	t.eq("each 9.8 gravity constant is the engine's or is named for the one effect it tunes", names,
		["lamp_swarm.gd LAMP_FLING_GRAVITY", "player_fx.gd CASING_GRAVITY", "tuning.gd ENGINE_GRAVITY", "work_machines.gd SWAY_GRAVITY"])

	var bare := "(?m)^(?!\\s*(?:static\\s+)?const\\s)[^#\\n]*(?<![\\w.])9\\.8(?![\\d.])"
	t.eq("fixture control: a bare 9.8 is found and a constant or 9.81 is not",
		SourceScan.search(t, "\tv += Vector3.DOWN * 9.8 * delta\nconst SWAY_GRAVITY := 9.8\n\tg = 9.81\n# 9.8\n", bare).size(), 1)
	t.eq("only world_fx_specs.gd's effect rows write 9.8 outside a named constant",
		SourceScan.matching(t, ["res://src"], bare), ["res://src/presentation/world_fx/world_fx_specs.gd"])


func _raw_groups_and_layers(t) -> void:
	var planted := "\tadd_to_group(\"enemy\")\n\tfor e in get_tree().get_nodes_in_group(&\"telegraph\"):\n" \
		+ "\tget_tree().call_group_flags(0, \"threat\", \"stop\")\n"
	t.eq("fixture control: a raw group string at each kind of group call is found",
		SourceScan.search(t, planted, RAW_GROUP_CALL).size(), 3)
	var named := "\tadd_to_group(Groups.ENEMY)\n\tget_tree().call_group(Groups.THREAT, \"stop\")\n# add_to_group(\"enemy\")\n"
	t.eq("fixture control: a named group, a method name and a comment are not raw groups",
		SourceScan.search(t, named, RAW_GROUP_CALL).size(), 0)
	t.eq("no script under src passes a raw string to a group call",
		SourceScan.matching(t, ["res://src"], RAW_GROUP_CALL), [])
	t.check("scan control: src scripts name groups through Groups",
		SourceScan.matching(t, ["res://src"], "get_nodes_in_group\\(Groups\\.ENEMY\\)").size() >= 20)

	var values: Array = (Groups as Script).get_script_constant_map().values()
	t.eq("Groups holds eleven group names", values.size(), 11)
	for value in values:
		if String(value) in SHARED_WORDS:
			continue
		t.eq("only groups.gd writes the group name \"%s\"" % value,
			SourceScan.matching(t, ["res://src"], "&?\"" + String(value) + "\""), ["res://src/core/groups.gd"])

	var own := "const WIDGET_GROUP := \"widget\"\n\tstatic const SPARE_GROUP := &\"spare\"\nconst PLAIN := \"plain\"\n" \
		+ "const TYPED_GROUP: StringName = &\"typed\"\n"
	t.eq("fixture control: a file's own *GROUP constant is captured, static, typed or not",
		SourceScan.search(t, own, GROUP_CONSTANT).map(func(hit: RegExMatch) -> String: return hit.get_string(2)), ["widget", "spare", "typed"])
	var declared := SourceScan.captures(t, ["res://src"], GROUP_CONSTANT)
	var seen := {}
	for path in declared:
		for row in declared[path]:
			seen[row[2]] = seen.get(row[2], []) + [path]
	t.check("scan control: src scripts declare their own *GROUP constants", seen.size() >= 15, "%d" % seen.size())
	var twice := seen.keys().filter(func(v: String) -> bool: return seen[v].size() > 1 or v in values)
	t.eq("no two *GROUP constants hold the same group name, in one script or two, and none holds a Groups value", twice, [])

	var raw_layers := "\tbody.collision_layer = 1\n\tbody.collision_mask = 0\n\tquery.collision_mask = 1 | 4\n" \
		+ "\tif ram.collision_layer == 0:\n\tset_collision_layer_value(3, true)\n\tprobe.set_collision_mask_value(1, true)\n" \
		+ "\tif body.get_collision_layer_value(2):\n\tcollision_layer = Augments.STAKE_MASK if open else 0\n" \
		+ "\tvar mask := WORLD_MASK | (ENEMY_MASK if vault else 0)\n" \
		+ "\tvar layer := 0 if covering else PhysicsLayers.CAMERA_MASK\n"
	t.eq("fixture control: each raw collision number is found, after else and before if too",
		SourceScan.search(t, raw_layers, RAW_COLLISION_VALUE).size(), 10)
	var named_layers := "\tbody.collision_layer = PhysicsLayers.WORLD_MASK\n\tset_collision_mask_value(PhysicsLayers.ENEMY_LAYER, true)\n" \
		+ "\tif (body.collision_layer & layer_mask) == 0:\n# body.collision_mask = 0\n" \
		+ "\tcollision_layer = Augments.STAKE_MASK if open else PhysicsLayers.NONE\n\tvar gap := 1.0 if wide else 0.0\n" \
		+ "\tvar mask: int = mark.get(\"mask\", 0) if fresh else 0\n\tgain = DROP_GAIN * MODE_MASK[mode] if drop else 0.0\n" \
		+ "\tvar layer := PhysicsLayers.NONE if covering else PhysicsLayers.CAMERA_MASK\n"
	t.eq("fixture control: named collision values and a comment are not raw",
		SourceScan.search(t, named_layers, RAW_COLLISION_VALUE).size(), 0)
	t.eq("no script under src writes a collision layer or mask as a number",
		SourceScan.matching(t, ["res://src"], RAW_COLLISION_VALUE), [])

	var rays := "create(a, b + Vector3(0.0, f(x), 1.0), 1)\ncreate(a,\n\tb, 5)\ncreate(a, b, PhysicsLayers.WORLD_MASK)\n" \
		+ "create(a, b, 1 | 4)\ncreate(a, b, PhysicsLayers.WORLD_MASK | 4)\n"
	t.eq("fixture control: a raw ray mask is found, in an expression and across nested calls and lines",
		SourceScan.search(t, rays.replace("create(", "PhysicsRayQueryParameters3D.create("), RAW_RAY_MASK).size(), 4)
	t.eq("no script under src gives a ray a number for its mask",
		SourceScan.matching(t, ["res://src"], RAW_RAY_MASK), [])

	var layer_consts := "const WORLD_LAYER := 1\n\tconst PAD_BODY_MASK := 7\nstatic const CAMERA_BODY_BIT := 8\n" \
		+ "const WORLD_MASK := 1 << (WORLD_LAYER - 1)\nconst COVER_MASK := PhysicsLayers.WORLD_MASK\nconst CARD_LAYER := 40\n" \
		+ "const PROBE_MASK: int = 4\n"
	t.eq("fixture control: a physics layer constant written as a number is found, typed or not",
		SourceScan.search(t, layer_consts, RAW_LAYER_CONSTANT).size(), 5)
	t.eq("only physics_layers.gd writes a physics layer or mask constant as a number",
		SourceScan.matching(t, ["res://src"], RAW_LAYER_CONSTANT), ["res://src/core/physics_layers.gd"])


func _word_room_guard(t) -> void:
	for name in ["ROOM", "MARKS"]:
		t.check("guard: a planted %s_GROUP line is caught" % name, not SourceScan.search(t, "\tadd_to_group(PlayerFx.%s_GROUP)\n" % name, OLD_GROUPS).is_empty())
	t.check("guard: a planted probe of the machine's candy count is caught", not SourceScan.search(t, "\tif other.has_method(\"candy_words\"):\n", CANDY_PROBE).is_empty())
	t.check("guard: the handed-in room and the Groups name pass", SourceScan.search(t, "\tadd_to_group(Groups.FOE_MARKS)\n\tif machine_candy.is_valid():\n", OLD_GROUPS + "|" + CANDY_PROBE).is_empty())
	t.eq("guard: the same scan of src finds the room's owner", SourceScan.matching(t, ["res://src"], SourceScan.DECLARATION + "func\\s+candy_room\\b"), ["res://src/presentation/player_fx.gd"])
	t.eq("guard: no script under src names the old room or marks group", SourceScan.matching(t, ["res://src"], OLD_GROUPS), [])
	t.eq("guard: no script under src probes the machine's candy count by name", SourceScan.matching(t, ["res://src"], CANDY_PROBE), [])
