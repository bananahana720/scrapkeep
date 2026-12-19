extends RefCounted

const Util := preload("res://tools/alpha_gate/probe_util.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Roster := preload("res://src/combat/roster.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const Companion := preload("res://src/core/companion.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const VictoryLap := preload("res://src/world/victory_lap.gd")
const Activities := preload("res://src/world/activities.gd")

const PARK_STAGE_SPACES := [
	{"space": "park_dam", "stage": 1, "world": 1},
	{"space": "park_flume", "stage": 2, "world": 1},
	{"space": "park_pit", "stage": 3, "world": 2},
	{"space": "park_sinkhole", "stage": 4, "world": 2},
	{"space": "park_islands", "stage": 5, "world": 3},
	{"space": "park_crown", "stage": 6, "world": 3},
]

const BOSS_SPACES := [
	{"space": "park_slag_bowl", "stage": 2, "boss_id": "brindle", "world": 1},
	{"space": "waking_arena", "stage": 4, "boss_id": "waking", "world": 2},
	{"space": "mind_arena", "stage": 6, "boss_id": "mind", "world": 3},
]

const WARDEN_SPECS := [
	{"id": "warden_s1_reactor", "stage": 1, "family": Roster.REACTOR, "variant": ""},
	{"id": "warden_s2_meltdown", "stage": 2, "family": Roster.REACTOR, "variant": "meltdown"},
	{"id": "warden_s3_swarm", "stage": 3, "family": Roster.SWARM, "variant": ""},
	{"id": "warden_s4_brood", "stage": 4, "family": Roster.SWARM, "variant": "brood"},
	{"id": "warden_s5_mind", "stage": 5, "family": Roster.MIND, "variant": ""},
	{"id": "warden_s6_choir", "stage": 6, "family": Roster.MIND, "variant": "choir"},
]

const FLOAT_TOLERANCE_M := 0.35
const RAY_DROP_M := 40.0
const RIG_GAP_SMALL_M := 0.16
const RIG_GAP_LARGE_M := 0.28
const EMPTY_RECIPE_ALLOWLIST := {}
const AIRBORNE_NAME_TOKENS := [
	"sky_island", "floating_island", "landmark_sky_island", "airmail", "skyline",
	"bird", "cloud", "windsock", "pennant", "laundry", "washline", "wire", "cable",
	"beam", "lantern", "ambient", "kite", "balloon", "seagull", "midge", "speck",
	"sun", "backdrop", "horizon", "dust", "mist", "foam", "plume", "steam",
	"water", "river", "channel", "surface", "liner_", "grapple", "zip",
]


static func run(tree: SceneTree, plant := "") -> Dictionary:
	var primitives: Array = []
	var greybox_rows: Array = []
	var empty_recipes: Array = []
	var floating_props: Array = []
	var detached_pieces: Array = []
	var cross_world_leaks: Array = []
	var sites_issues: Array = []
	var world_fx_issues: Array = []
	var spaces_checked: Array = []
	var actors_checked := {
		"pilots": 0,
		"enemies": 0,
		"wardens": 0,
		"bosses": 0,
		"actives": 0,
		"companion_configs": 0,
	}

	_audit_park_data(greybox_rows, empty_recipes, cross_world_leaks, sites_issues, world_fx_issues, plant)

	var game := await Util.boot_default_game(tree)
	await _probe_camp(tree, game, plant, primitives, floating_props, spaces_checked)
	await Util.enter_play(tree, game, 0)
	await _probe_park_and_boss_spaces(
		tree, game, plant,
		primitives, greybox_rows, floating_props, detached_pieces, cross_world_leaks,
		spaces_checked, actors_checked
	)
	await _probe_victory_lap(tree, game, primitives, floating_props, spaces_checked)
	await _probe_actor_rigs(
		tree, game, plant,
		primitives, detached_pieces, actors_checked
	)

	game.free()
	await tree.process_frame

	return {
		"spaces_checked": spaces_checked,
		"actors_checked": actors_checked,
		"primitive_fallbacks": primitives,
		"greybox_rows": greybox_rows,
		"empty_recipes": empty_recipes,
		"floating_props": floating_props,
		"detached_rig_pieces": detached_pieces,
		"cross_world_leaks": cross_world_leaks,
		"sites_issues": sites_issues,
		"world_fx_issues": world_fx_issues,
		"plant": plant,
	}


static func _audit_park_data(
	greybox_rows: Array,
	empty_recipes: Array,
	cross_world_leaks: Array,
	sites_issues: Array,
	world_fx_issues: Array,
	plant: String
) -> void:
	for entry in PARK_STAGE_SPACES:
		var map_id := String(entry["space"])
		var world_num := int(entry["world"])
		var stage_num := int(entry["stage"])
		var park_path := "res://src/world/park/%s.json" % map_id
		if ResourceLoader.exists(park_path) or FileAccess.file_exists(park_path):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(park_path))
			if parsed is Dictionary:
				_scan_recipe_doc(map_id, parsed, greybox_rows, empty_recipes)
		var props_path := "res://src/world/park/props/%s.json" % map_id
		if FileAccess.file_exists(props_path):
			var parsed_props = JSON.parse_string(FileAccess.get_file_as_string(props_path))
			if parsed_props is Dictionary:
				_scan_recipe_doc(map_id + "/props", parsed_props, greybox_rows, empty_recipes)
		var stage_def := ParkDefs.of(stage_num)
		if world_num >= 2:
			for pack in stage_def.get("packs", []):
				if not (pack is Dictionary):
					continue
				for kind in pack.get("kinds", []):
					var k := String(kind)
					if int(Roster.row(k).get("world", 0)) == 1:
						cross_world_leaks.append({
							"space": map_id,
							"world": world_num,
							"leak_kind": "w1_enemy_in_pack_def",
							"detail": "pack %s includes W1-only enemy %s" % [String(pack.get("id", "?")), k],
							"enemy": k,
						})
		_audit_sites_and_fx(map_id, world_num, sites_issues, world_fx_issues)
	if Util.plant_has(plant, "spatial_greybox_row"):
		greybox_rows.append({
			"map": "park_dam",
			"group": "planted",
			"row_id": "planted_greybox_row",
			"element": "bowl",
			"recipe": "greybox:bowl",
			"plain_slope": false,
			"planted": true,
		})
	if Util.plant_has(plant, "spatial_w1_leak"):
		cross_world_leaks.append({
			"space": "park_pit",
			"world": 2,
			"leak_kind": "w1_enemy_in_pack_def",
			"detail": "planted W1 enemy hooker in W2 park_pit",
			"enemy": "hooker",
			"planted": true,
		})


static func _scan_recipe_doc(map_id: String, doc: Variant, greybox_rows: Array, empty_recipes: Array, group := "") -> void:
	if doc is Array:
		for item in doc:
			_scan_recipe_doc(map_id, item, greybox_rows, empty_recipes, group)
		return
	if not (doc is Dictionary):
		return
	var d: Dictionary = doc
	if d.has("recipe") and d["recipe"] is String:
		var recipe := String(d["recipe"])
		var row_id := String(d.get("id", "?"))
		var element := String(d.get("element", ""))
		if recipe.begins_with(ParkRecipes.GREYBOX):
			var plain_slope := element in ["bank", "drop", "ground", "sky_island"] and String(d.get("stamp", "")) != "" and d.get("y") == null
			greybox_rows.append({
				"map": map_id,
				"group": group,
				"row_id": row_id,
				"element": element,
				"recipe": recipe,
				"plain_slope": plain_slope,
			})
		elif recipe == "":
			var allowlisted := element == "ground" or ParkMap.plain_slope(d) or EMPTY_RECIPE_ALLOWLIST.has(row_id)
			if not allowlisted:
				empty_recipes.append({
					"map": map_id,
					"group": group,
					"row_id": row_id,
					"element": element,
					"recipe": "",
				})
	for key in d:
		var val = d[key]
		if val is Dictionary or val is Array:
			var next_group := String(key) if String(key).ends_with("_rows") else group
			_scan_recipe_doc(map_id, val, greybox_rows, empty_recipes, next_group)


static func _audit_sites_and_fx(map_id: String, world_num: int, sites_issues: Array, world_fx_issues: Array) -> void:
	var sites_path := "res://assets/park/%s/sites.json" % map_id
	if not FileAccess.file_exists(sites_path):
		sites_issues.append({"map": map_id, "issue": "missing_sites_json", "detail": sites_path})
	else:
		var raw := FileAccess.get_file_as_string(sites_path)
		if raw.contains("Q-P25"):
			sites_issues.append({
				"map": map_id,
				"issue": "unresolved_q_p25_placeholder",
				"detail": "sites.json contains unresolved Q-P25 miniboss placeholder",
			})
	var fx_path := "res://assets/park/%s/world_fx.json" % map_id
	if not FileAccess.file_exists(fx_path):
		world_fx_issues.append({"map": map_id, "world": world_num, "issue": "missing_world_fx_json", "detail": fx_path})
	else:
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(fx_path))
		if not (parsed is Dictionary):
			world_fx_issues.append({"map": map_id, "world": world_num, "issue": "invalid_world_fx_json", "detail": fx_path})
		else:
			var places = parsed.get("places", [])
			if not (places is Array) or (places as Array).is_empty():
				world_fx_issues.append({
					"map": map_id,
					"world": world_num,
					"issue": "empty_places_array",
					"detail": "world_fx.json places array is empty (no landmark or site FX)",
				})
			else:
				var has_landmark := false
				for p in places:
					if p is Dictionary and (p.has("landmark") or String(p.get("set", "")).begins_with("landmark_")):
						has_landmark = true
						break
				if not has_landmark:
					world_fx_issues.append({
						"map": map_id,
						"world": world_num,
						"issue": "missing_landmark_fx",
						"detail": "world_fx.json places has no landmark FX entry",
					})
	var haul_path := "res://assets/park/%s/haul_wear.json" % map_id
	if not FileAccess.file_exists(haul_path):
		world_fx_issues.append({
			"map": map_id,
			"world": world_num,
			"issue": "missing_haul_wear_json",
			"detail": "missing haul_wear.json",
		})


static func _probe_camp(
	tree: SceneTree,
	game: Node,
	plant: String,
	primitives: Array,
	floating_props: Array,
	spaces_checked: Array
) -> void:
	game.screens.toggle_camp()
	await Util.step_frames(tree, 4, 3)
	var hub = game.camp_hub
	if hub == null or not hub.built or not is_instance_valid(hub.root):
		game.screens.toggle_camp()
		return
	var planted_nodes: Array = []
	if Util.plant_has(plant, "spatial_prim_box"):
		var box := MeshInstance3D.new()
		box.name = "PlantedPrimBox"
		var bm := BoxMesh.new()
		bm.size = Vector3(2.0, 2.0, 2.0)
		box.mesh = bm
		box.position = Vector3(5.0, 1.0, 5.0)
		hub.root.add_child(box)
		planted_nodes.append(box)
	if Util.plant_has(plant, "spatial_floating_prop"):
		var floater := Node3D.new()
		floater.name = "PlantedFloatingProp"
		floater.position = Vector3(0.0, 4.5, 0.0)
		var fmi := MeshInstance3D.new()
		fmi.name = "Mesh"
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var pts := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(0, 2, 0)]
		for tri in [[0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4], [0, 3, 2], [0, 2, 1]]:
			for idx in tri:
				st.add_vertex(pts[idx])
		st.generate_normals()
		fmi.mesh = st.commit()
		floater.add_child(fmi)
		hub.root.add_child(floater)
		planted_nodes.append(floater)
	await Util.step_frames(tree, 3, 2)
	var space_state := tree.root.get_world_3d().direct_space_state
	_scan_primitives("space", "camp", hub.root, primitives)
	_scan_floating_props("camp", hub.root, space_state, Callable(), floating_props)
	spaces_checked.append("camp")
	for pnode in planted_nodes:
		if is_instance_valid(pnode):
			pnode.queue_free()
	game.screens.toggle_camp()
	await Util.step_frames(tree, 2, 2)


static func _probe_park_and_boss_spaces(
	tree: SceneTree,
	game: Node,
	plant: String,
	primitives: Array,
	greybox_rows: Array,
	floating_props: Array,
	detached_pieces: Array,
	cross_world_leaks: Array,
	spaces_checked: Array,
	actors_checked: Dictionary
) -> void:
	var boss_by_stage := {}
	for b in BOSS_SPACES:
		boss_by_stage[int(b["stage"])] = b

	for entry in PARK_STAGE_SPACES:
		var map_id := String(entry["space"])
		var stage := int(entry["stage"])
		var world_num := int(entry["world"])
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		await Util.wait_stage_ready(tree, game, stage)
		var stage_root: Node3D = game.ctx.terrain.geometry_root(stage)
		var space_state := tree.root.get_world_3d().direct_space_state
		var ground_cb := Callable(game.ctx.terrain, "height")
		if is_instance_valid(stage_root):
			_scan_primitives("space", map_id, stage_root, primitives)
			_scan_runtime_greybox_nodes(map_id, stage_root, greybox_rows)
			_scan_floating_props(map_id, stage_root, space_state, ground_cb, floating_props)
			if world_num >= 2:
				_scan_cross_world_assets(map_id, world_num, stage_root, cross_world_leaks)
		var acts = game.world.activities if game.world != null else null
		if is_instance_valid(acts):
			if acts.has_method("finish_build"):
				acts.finish_build()
				await Util.step_frames(tree, 2, 2)
			_scan_primitives("space", map_id + "/activities", acts, primitives)
			if world_num >= 2:
				_scan_cross_world_assets(map_id + "/activities", world_num, acts, cross_world_leaks)
				_scan_activities_w1_leaks(map_id, world_num, acts, cross_world_leaks)
		var pres = game.get("presentation")
		var park_props = pres.get("park_props") if pres != null else null
		if is_instance_valid(park_props):
			_scan_primitives("space", map_id + "/park_props", park_props, primitives)
			_scan_floating_props(map_id + "/park_props", park_props, space_state, ground_cb, floating_props)
			if world_num >= 2:
				_scan_cross_world_assets(map_id + "/park_props", world_num, park_props, cross_world_leaks)
		if Util.plant_has(plant, "spatial_w1_leak") and map_id == "park_pit":
			cross_world_leaks.append({
				"space": map_id,
				"world": world_num,
				"leak_kind": "w1_asset_mounted",
				"detail": "planted res://assets/models/world_one/pocket_kit.glb in W2",
				"path": Activities.POCKET_KIT,
				"planted": true,
			})
		spaces_checked.append(map_id)

		if boss_by_stage.has(stage):
			var binfo: Dictionary = boss_by_stage[stage]
			await _probe_boss_space_and_rig(
				tree, game, binfo,
				primitives, floating_props, detached_pieces, spaces_checked, actors_checked
			)


static func _probe_boss_space_and_rig(
	tree: SceneTree,
	game: Node,
	binfo: Dictionary,
	primitives: Array,
	floating_props: Array,
	detached_pieces: Array,
	spaces_checked: Array,
	actors_checked: Dictionary
) -> void:
	var space_id := String(binfo["space"])
	var boss_id := String(binfo["boss_id"])
	game.flow.enter_boss(Vector3.ZERO)
	await Util.step_frames(tree, 5, 3)
	var boss = game.ctx.boss
	if boss == null or not is_instance_valid(boss):
		return
	var space_state := tree.root.get_world_3d().direct_space_state
	if boss_id == "brindle":
		if is_instance_valid(boss.arena):
			_scan_primitives("space", space_id, boss.arena, primitives)
			_scan_floating_props(space_id, boss.arena, space_state, Callable(), floating_props)
		if is_instance_valid(boss.ship):
			_scan_primitives("boss", "brindle_p1", boss.ship, primitives)
			_scan_detached_rig("boss", "brindle_p1", boss.ship, RIG_GAP_LARGE_M, detached_pieces)
			for p in [2, 3]:
				if boss.ship.has_method("show_cranes"):
					boss.ship.show_cranes(p == 1)
				if boss.ship.has_method("open_caps"):
					boss.ship.open_caps(p == 2)
				await Util.step_frames(tree, 2, 2)
				_scan_detached_rig("boss", "brindle_p%d" % p, boss.ship, RIG_GAP_LARGE_M, detached_pieces)
		actors_checked["bosses"] = int(actors_checked["bosses"]) + 1
	else:
		var pad = boss.get("pad")
		if is_instance_valid(pad):
			_scan_primitives("space", space_id, pad, primitives)
		_scan_primitives("space", space_id, boss, primitives)
		var warden = boss.get("warden")
		if is_instance_valid(warden):
			_scan_primitives("boss", "%s_p1" % boss_id, warden, primitives)
			_scan_detached_rig("boss", "%s_p1" % boss_id, warden, RIG_GAP_LARGE_M, detached_pieces)
			if boss.has_method("jump_to_phase"):
				for p in [2, 3, 4]:
					boss.jump_to_phase(p)
					await Util.step_frames(tree, 2, 2)
					if is_instance_valid(boss.warden):
						_scan_detached_rig("boss", "%s_p%d" % [boss_id, p], boss.warden, RIG_GAP_LARGE_M, detached_pieces)
		actors_checked["bosses"] = int(actors_checked["bosses"]) + 1
	spaces_checked.append(space_id)
	if boss.has_method("exit_arena"):
		boss.exit_arena()
	await Util.step_frames(tree, 2, 2)


static func _probe_victory_lap(
	tree: SceneTree,
	game: Node,
	primitives: Array,
	floating_props: Array,
	spaces_checked: Array
) -> void:
	var lap := VictoryLap.new()
	game.ctx.root.add_child(lap)
	var ok := lap.build(game.ctx)
	await Util.step_frames(tree, 3, 2)
	if ok:
		var space_state := tree.root.get_world_3d().direct_space_state
		_scan_primitives("space", "meteor_crater", lap, primitives)
		_scan_floating_props("meteor_crater", lap, space_state, Callable(), floating_props)
		spaces_checked.append("meteor_crater")
	lap.queue_free()
	await Util.step_frames(tree, 2, 2)


static func _probe_actor_rigs(
	tree: SceneTree,
	game: Node,
	plant: String,
	primitives: Array,
	detached_pieces: Array,
	actors_checked: Dictionary
) -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await Util.wait_stage_ready(tree, game, 1)
	var base_pt: Vector3 = game.ctx.terrain.spawn_point(1)

	for pilot in ClassDef.all():
		game.player.fit_class(pilot)
		await Util.step_frames(tree, 2, 3)
		var planted_piece: MeshInstance3D = null
		if Util.plant_has(plant, "spatial_detached_rig") and pilot.id == "pylon_engineer":
			planted_piece = MeshInstance3D.new()
			planted_piece.name = "PlantedDetachedRing"
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for tri in [[Vector3(0, 0, 0), Vector3(0.3, 0, 0), Vector3(0, 0.3, 0)], [Vector3(0, 0, 0), Vector3(0, 0.3, 0), Vector3(0, 0, 0.3)]]:
				for v in tri:
					st.add_vertex(v)
			st.generate_normals()
			planted_piece.mesh = st.commit()
			planted_piece.position = Vector3(0.0, 2.5, 0.0)
			game.player.pod_mount().add_child(planted_piece)
			await Util.step_frames(tree, 1, 1)
		_scan_primitives("pilot", pilot.id, game.player, primitives)
		_scan_detached_rig("pilot", pilot.id, game.player.visual_root(), RIG_GAP_SMALL_M, detached_pieces)
		if is_instance_valid(planted_piece):
			planted_piece.queue_free()
		actors_checked["pilots"] = int(actors_checked["pilots"]) + 1

	game.player.fit_class(ClassDef.all()[0])
	await Util.step_frames(tree, 1, 2)

	var enemy_kinds: Array = Roster.ROWS.keys()
	enemy_kinds.sort()
	for rk in Rogue.ROWS.keys():
		if not enemy_kinds.has(rk):
			enemy_kinds.append(rk)
	var spawn_pos := base_pt + Vector3(14.0, 1.5, 0.0)
	for kind in enemy_kinds:
		var enemy: Node3D = game.combat.spawn_enemy(String(kind), spawn_pos)
		await Util.step_frames(tree, 2, 2)
		if is_instance_valid(enemy):
			_scan_primitives("enemy", String(kind), enemy, primitives)
			var tol := RIG_GAP_LARGE_M if String(kind) in ["warden", "miniboss", "rogue_crane", "rogue_skip", "rogue_tender"] else RIG_GAP_SMALL_M
			_scan_detached_rig("enemy", String(kind), enemy, tol, detached_pieces)
			enemy.queue_free()
			actors_checked["enemies"] = int(actors_checked["enemies"]) + 1
		await Util.step_frames(tree, 1, 1)

	var WardenScript := load("res://src/combat/warden.gd") as Script
	for wspec in WARDEN_SPECS:
		var w: Node3D = WardenScript.new()
		game.ctx.root.add_child(w)
		w.global_position = spawn_pos
		w.setup(game.player, game.ctx.terrain, game.ctx.root, Callable(game.flow, "in_play"), 1.0, {
			"stage": int(wspec["stage"]),
			"family": String(wspec["family"]),
			"variant": String(wspec["variant"]),
			"fight": "posture",
		})
		await Util.step_frames(tree, 2, 2)
		_scan_primitives("warden", String(wspec["id"]), w, primitives)
		_scan_detached_rig("warden", String(wspec["id"]), w, RIG_GAP_LARGE_M, detached_pieces)
		w.queue_free()
		actors_checked["wardens"] = int(actors_checked["wardens"]) + 1
		await Util.step_frames(tree, 1, 1)

	var rack = game.combat.actives if game.combat != null else null
	if rack != null:
		var dummy: Node3D = game.combat.spawn_enemy("chaser", base_pt + Vector3(0.0, 1.0, -10.0))
		await Util.step_frames(tree, 2, 1)
		for aid in ActiveDefs.ROWS.keys():
			rack.rack(String(aid), true)
			rack.press()
			await Util.step_frames(tree, 3, 2)
			_scan_primitives("active", String(aid), rack, primitives)
			actors_checked["actives"] = int(actors_checked["actives"]) + 1
		if is_instance_valid(dummy):
			dummy.queue_free()

	var pres = game.get("presentation")
	var comp_body = pres.get_node_or_null("CompanionBody") if pres != null else null
	if comp_body == null and game.ctx.root != null:
		comp_body = game.ctx.root.find_child("CompanionBody", true, false)
	var piece_pairs := [
		["primer_coil", "ram_prow"],
		["primer_mesh", "ram_spring"],
		["escape_vent", "cog_scoop"],
		["escape_rail", "cartridge_caddy"],
	]
	if is_instance_valid(comp_body):
		for pair in piece_pairs:
			comp_body.seat_for_capture(pair[0], pair[1])
			await Util.step_frames(tree, 2, 2)
			var label := "spil9_%s__%s" % [pair[0], pair[1]]
			_scan_primitives("companion", label, comp_body, primitives)
			_scan_detached_rig("companion", label, comp_body, RIG_GAP_SMALL_M, detached_pieces)
			actors_checked["companion_configs"] = int(actors_checked["companion_configs"]) + 1


static func _scan_primitives(scope: String, subject_id: String, root_node: Node, out: Array) -> void:
	if not is_instance_valid(root_node):
		return
	var seen := {}
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Node3D and not (cur as Node3D).visible:
			continue
		if Util.is_particle_or_fx(cur):
			continue
		if cur is CSGShape3D and (cur as Node3D).is_visible_in_tree():
			var rel := Util.relative_path_str(cur, root_node)
			var key := "%s|%s|%s|CSGShape3D" % [scope, subject_id, rel]
			if not seen.has(key):
				seen[key] = true
				out.append({
					"scope": scope,
					"id": subject_id,
					"node_path": rel,
					"mesh_class": cur.get_class(),
					"dimensions": [0.0, 0.0, 0.0],
				})
		elif cur is MeshInstance3D and (cur as Node3D).is_visible_in_tree():
			var mi := cur as MeshInstance3D
			var prim := Util.mesh_primitive_class(mi.mesh)
			if prim != "":
				var box := Util.world_aabb_of_mesh(mi)
				if box.size.length_squared() > 1e-6:
					var rel := Util.relative_path_str(mi, root_node)
					var key := "%s|%s|%s|%s" % [scope, subject_id, rel, prim]
					if not seen.has(key):
						seen[key] = true
						out.append({
							"scope": scope,
							"id": subject_id,
							"node_path": rel,
							"mesh_class": prim,
							"dimensions": Util.vec3_arr(box.size),
						})
		for child in cur.get_children():
			stack.append(child)


static func _scan_runtime_greybox_nodes(space_id: String, root_node: Node, greybox_rows: Array) -> void:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur.has_meta("seat_refused") or cur.has_meta("tile_refused") or cur.has_meta("landmark_proxy"):
			var why := "landmark_proxy" if cur.has_meta("landmark_proxy") else (
				"seat_refused: " + String(cur.get_meta("seat_refused")) if cur.has_meta("seat_refused")
				else "tile_refused: " + String(cur.get_meta("tile_refused"))
			)
			greybox_rows.append({
				"map": space_id,
				"group": "runtime_fallback",
				"row_id": String(cur.name),
				"element": String(cur.get_meta("landmark_kind", "setpiece")),
				"recipe": why,
				"plain_slope": false,
			})
		for child in cur.get_children():
			stack.append(child)


static func _is_intentional_airborne(node: Node) -> bool:
	var cur: Node = node
	while cur != null:
		var lower := String(cur.name).to_lower()
		for tok in AIRBORNE_NAME_TOKENS:
			if lower.contains(tok):
				return true
		if cur.is_in_group(ParkRecipes.MOVING_GROUP):
			return true
		cur = cur.get_parent()
	return false


static func _collect_prop_candidates(space_id: String, root_node: Node) -> Array[Node3D]:
	var candidates: Array[Node3D] = []
	if space_id == "camp":
		for child in root_node.get_children():
			if not (child is Node3D) or not (child as Node3D).visible:
				continue
			var n := String(child.name)
			if n in ["Ground", "CampGround", "Berm", "Skyline", "Airmail", "Evening", "Lights", "Lanterns"]:
				continue
			if child.get_child_count() > 0 and n in ["Fair", "Gardens", "Wreck", "Landmarks", "Delivery", "Banks"]:
				for sub in child.get_children():
					if sub is Node3D and (sub as Node3D).visible:
						candidates.append(sub as Node3D)
			else:
				candidates.append(child as Node3D)
		return candidates
	var park_rows := root_node.get_node_or_null("ParkRows")
	if park_rows != null:
		for child in park_rows.get_children():
			if child is Node3D and (child as Node3D).visible:
				candidates.append(child as Node3D)
	for child in root_node.get_children():
		if not (child is Node3D) or not (child as Node3D).visible:
			continue
		var n := String(child.name)
		if n in ["Ground", "Scatter", "CaveRoof", "Skirt", "Backdrop", "Water", "Sky", "ParkRows", "CampGround", "Terrain"]:
			continue
		if n.begins_with("Scatter") or n.begins_with("Ground") or n.begins_with("Roof") or n.begins_with("Water"):
			continue
		candidates.append(child as Node3D)
	return candidates


static func _scan_floating_props(
	space_id: String,
	root_node: Node,
	space_state: PhysicsDirectSpaceState3D,
	ground_cb: Callable,
	out: Array
) -> void:
	if space_state == null or not is_instance_valid(root_node):
		return
	var candidates := _collect_prop_candidates(space_id, root_node)
	for prop in candidates:
		if not is_instance_valid(prop) or not prop.is_visible_in_tree():
			continue
		if _is_intentional_airborne(prop) or Util.is_particle_or_fx(prop):
			continue
		var info := Util.combined_world_aabb(prop)
		if not bool(info["valid"]):
			continue
		var box: AABB = info["aabb"]
		if box.size.y < 0.25 or maxf(box.size.x, box.size.z) < 0.25:
			continue
		if box.size.x > 180.0 and box.size.z > 180.0:
			continue
		var exclude := Util.collect_collision_rids(prop)
		var inset_x := box.size.x * 0.1
		var inset_z := box.size.z * 0.1
		var x0 := box.position.x + inset_x
		var x1 := box.end.x - inset_x
		var z0 := box.position.z + inset_z
		var z1 := box.end.z - inset_z
		var cx := box.position.x + box.size.x * 0.5
		var cz := box.position.z + box.size.z * 0.5
		var sample_pts := [
			Vector2(x0, z0),
			Vector2(x1, z0),
			Vector2(x0, z1),
			Vector2(x1, z1),
			Vector2(cx, cz),
		]
		var bottom_y := box.position.y
		var ray_start_y := minf(box.end.y, bottom_y + 2.0)
		if ray_start_y < bottom_y + 0.35:
			ray_start_y = bottom_y + 0.5
		var best_gap := INF
		var hits := 0
		for pt in sample_pts:
			var from := Vector3(pt.x, ray_start_y, pt.y)
			var to := Vector3(pt.x, bottom_y - RAY_DROP_M, pt.y)
			var query := PhysicsRayQueryParameters3D.create(from, to, 1, exclude)
			query.hit_from_inside = false
			var res := space_state.intersect_ray(query)
			if not res.is_empty():
				hits += 1
				var hit_y: float = (res["position"] as Vector3).y
				best_gap = minf(best_gap, bottom_y - hit_y)
			if ground_cb.is_valid():
				var gh := float(ground_cb.call(pt.x, pt.y))
				if is_finite(gh) and gh > -1000.0:
					best_gap = minf(best_gap, bottom_y - gh)
		var floating := (hits == 0 and not ground_cb.is_valid()) or best_gap > FLOAT_TOLERANCE_M
		if floating:
			out.append({
				"space": space_id,
				"prop": String(prop.name),
				"node_path": Util.relative_path_str(prop, root_node),
				"bottom_y": Util.round_f(bottom_y),
				"gap_m": Util.round_f(best_gap) if is_finite(best_gap) else -1.0,
				"ray_hits": hits,
				"aabb_size": Util.vec3_arr(box.size),
			})


static func _is_rig_nonstructural(node: Node, root_node: Node) -> bool:
	var cur: Node = node
	while cur != null and cur != root_node:
		var n := String(cur.name)
		if n in ["WardenRing", "TelegraphRing", "PulseRing", "CounterRing", "Badge", "Telegraph", "ContactShadowAO", "AimLine", "Reticle"]:
			return true
		if n.begins_with("Scorch") or n.begins_with("CableSpan") or n.begins_with("Shadow") \
				or n.begins_with("ContactShadow") or n.begins_with("Glow") or n.begins_with("Halo") \
				or n.begins_with("Backing") or n.begins_with("Arc") \
				or n.begins_with("Outline") or n.begins_with("Laser") or n.begins_with("Beam") \
				or n.ends_with("AO") or n.ends_with("Shadow"):
			return true
		cur = cur.get_parent()
	return false


static func _scan_detached_rig(
	scope: String,
	actor_id: String,
	rig_root: Node,
	tol_m: float,
	out: Array
) -> void:
	if not is_instance_valid(rig_root):
		return
	var pieces: Array = []
	var stack: Array[Node] = [rig_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Node3D and not (cur as Node3D).visible:
			continue
		if Util.is_particle_or_fx(cur) or _is_rig_nonstructural(cur, rig_root):
			continue
		if cur is MeshInstance3D and (cur as Node3D).is_visible_in_tree():
			var mi := cur as MeshInstance3D
			var n := String(mi.name)
			if mi.mesh != null:
				var box := Util.world_aabb_of_mesh(mi)
				if box.size.length_squared() > 1e-6:
					if box.size.y < 0.04 and maxf(box.size.x, box.size.z) > 1.2:
						continue
					var vol := maxf(0.0001, box.size.x * box.size.y * box.size.z)
					pieces.append({
						"node": mi,
						"name": n,
						"path": Util.relative_path_str(mi, rig_root),
						"aabb": box,
						"volume": vol,
					})
		for child in cur.get_children():
			stack.append(child)
	if pieces.size() <= 1:
		return
	var core_idx := 0
	for i in range(1, pieces.size()):
		if float(pieces[i]["volume"]) > float(pieces[core_idx]["volume"]):
			core_idx = i
	var connected := {}
	connected[core_idx] = true
	var queue: Array[int] = [core_idx]
	while not queue.is_empty():
		var u: int = queue.pop_front()
		var box_u: AABB = pieces[u]["aabb"]
		for v in pieces.size():
			if connected.has(v):
				continue
			if Util.aabb_min_gap(box_u, pieces[v]["aabb"]) <= tol_m:
				connected[v] = true
				queue.append(v)
	for i in pieces.size():
		if connected.has(i):
			continue
		var box_i: AABB = pieces[i]["aabb"]
		var nearest_gap := INF
		var nearest_name := ""
		for j in connected.keys():
			var g := Util.aabb_min_gap(box_i, pieces[int(j)]["aabb"])
			if g < nearest_gap:
				nearest_gap = g
				nearest_name = String(pieces[int(j)]["name"])
		out.append({
			"scope": scope,
			"actor_id": actor_id,
			"piece": String(pieces[i]["name"]),
			"node_path": String(pieces[i]["path"]),
			"gap_m": Util.round_f(nearest_gap),
			"nearest_core_piece": nearest_name,
			"piece_size": Util.vec3_arr(box_i.size),
		})


static func _scan_cross_world_assets(space_id: String, world_num: int, root_node: Node, out: Array) -> void:
	if world_num < 2 or not is_instance_valid(root_node):
		return
	var seen := {}
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		var paths_to_check: Array[String] = []
		if cur.scene_file_path != "":
			paths_to_check.append(cur.scene_file_path)
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var rp := (cur as MeshInstance3D).mesh.resource_path
			if rp != "":
				paths_to_check.append(rp)
		var lower_name := String(cur.name).to_lower()
		if lower_name.contains("pocketblock") or lower_name.contains("pocketpost") or lower_name.contains("pocket_kit"):
			paths_to_check.append(Activities.POCKET_KIT)
		for p in paths_to_check:
			var lp := p.to_lower()
			if lp.contains("world_one/") or lp.contains("pocket_kit.glb") or lp.contains("spillway_"):
				var key := "%s|%s|%s" % [space_id, Util.relative_path_str(cur, root_node), p]
				if not seen.has(key):
					seen[key] = true
					out.append({
						"space": space_id,
						"world": world_num,
						"leak_kind": "w1_asset_mounted",
						"node_path": Util.relative_path_str(cur, root_node),
						"path": p,
					})
		for child in cur.get_children():
			stack.append(child)


static func _scan_activities_w1_leaks(space_id: String, world_num: int, acts: Node, out: Array) -> void:
	if world_num < 2 or not is_instance_valid(acts):
		return
	var roots: Array = [acts]
	var site_list = acts.get("sites")
	if site_list is Array:
		for s in site_list:
			if is_instance_valid(s) and not roots.has(s):
				roots.append(s)
	var seen := {}
	var found_pocket := false
	for r in roots:
		var pocket_nodes := (r as Node).find_children("*", "Node3D", true, false)
		for pn in pocket_nodes:
			var nm := String(pn.name)
			if nm == "PocketBlock" or nm == "PocketPost" or nm.begins_with("Interior_"):
				found_pocket = true
				var rel := Util.relative_path_str(pn, r)
				var key := "%s|%s|%s" % [space_id, String((r as Node).name), rel]
				if not seen.has(key):
					seen[key] = true
					out.append({
						"space": space_id,
						"world": world_num,
						"leak_kind": "w1_pocket_kit_in_activity",
						"node_path": "%s/%s" % [String((r as Node).name), rel],
						"path": Activities.POCKET_KIT,
					})
	if not found_pocket and String(Activities.POCKET_KIT).contains("world_one/"):
		out.append({
			"space": space_id,
			"world": world_num,
			"leak_kind": "w1_pocket_kit_hardcoded_world",
			"node_path": "Activities.POCKET_KIT",
			"path": Activities.POCKET_KIT,
		})
