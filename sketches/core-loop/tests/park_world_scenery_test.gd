# smoke: solo timeout=300s (enters every park stage)
extends SceneTree

# Every park stage wears its world's scenery and effects (intent check w16, gap 6): the Spillway's
# cottonwoods and spill mist on the dam and the flume, the Dig's cut kit, carts and lamp lines with
# their effects on the pit and the sinkhole, and the Highdraft's thermal vents, wind effects and
# ball-centred sky on the islands and the crown. Each is built on the entry, stands clear of every
# built row, and comes back after its stage is freed and entered again. Only the physical basalt
# ribs have colliders, one per column.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkSites := preload("res://src/presentation/park_sites.gd")
const HighdraftFinishes := preload("res://src/presentation/highdraft_finishes.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const Spillway := preload("res://src/presentation/spillway_scenery.gd")

const NODES := {1: "SpillwayScenery", 2: "DigScenery", 3: "HighdraftScenery"}

# A tree this close outside a clear view shows the strip is cut from a planted bank, not an empty one.
const NEAR_STRIP_M := 25.0
# The packed basalt wall sections that still stand in the Sinkhole. A piece of single columns takes the place of one or more.
const BASALT_WALLS := 0

var _t := T.new("park_world_scenery_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	var terrain = game.ctx.terrain
	var highdraft_promises := {"cloud_sea": 0, "far_land": 0, "sky_net": 0, "sky_net_expected": 0, "hanging_isle": 0, "crown_spire": 0}
	for stage in range(1, 7):
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		await physics_frame
		await _wait_stage_build(game, terrain.geometry_root(stage), stage)
		var map = terrain.map_for(stage)
		var world: int = game.ctx.stages.world_of(stage)
		var stage_root: Node3D = terrain.geometry_root(stage)
		var id := String(map.park["map"])
		var eye: Vector3 = terrain.spawn_point(stage)
		var sight: Array = map.park.landmark.sight_top
		var reach := eye.distance_to(Vector3(sight[0], sight[1], sight[2]))
		_t.check("stage %d can show the landmark at the drop" % stage, game.camera.cam.far >= reach, "%.0f m to the top, %.0f m to the clip plane" % [reach, game.camera.cam.far])
		for other in NODES:
			_t.eq("stage %d (%s) carries %s only in world %d" % [stage, id, NODES[other], other],
				stage_root.get_node_or_null(NODES[other]) != null, other == world)
		var scenery: Node3D = stage_root.get_node_or_null(NODES[world])
		if scenery == null:
			continue
		var sites := ParkSites.new(map, terrain.ground_callable(stage), stage)
		var columns := 0
		if map.park.landmark.kind == "sinkhole":
			columns = _check_basalt(scenery, sites)
		_t.check("stage %d has no collision in decorative scenery" % stage, _bodies(scenery) == columns
			and _bodies(stage_root.get_node_or_null("Cottonwoods")) == 0)
		var blocked := []
		var count := 0
		for holder in [scenery, stage_root.get_node_or_null("Cottonwoods")]:
			if holder == null:
				continue
			for view: MultiMeshInstance3D in holder.find_children("*", "MultiMeshInstance3D", true, false):
				if not view.has_meta("origins") or String(view.name).contains("lamp"):
					continue
				for at: Vector3 in view.get_meta("origins"):
					count += 1
					if not sites.clear(Vector2(at.x, at.z), 0.0):
						blocked.append([String(view.name), at])
		_t.check("stage %d: every seated piece stands clear of the built rows and keepouts" % stage, blocked.is_empty(),
			"%d of %d blocked, first %s" % [blocked.size(), count, str(blocked.slice(0, 3))])
		match world:
			1:
				var trees := stage_root.get_node_or_null("Cottonwoods")
				if stage == 2 and trees != null:
					_clear_view_checks(trees, terrain.map().park["park_rows"])
				if trees != null:
					_channel_checks(stage, trees, sites)
				var planted: int = 0 if trees == null else trees.get_child(0).multimesh.instance_count
				_t.check("stage %d plants cottonwoods by its water" % stage, planted >= 8 and planted <= Spillway.PARK_TREES_MAX, "%d trees" % planted)
				_check_spray(stage, scenery.get_node_or_null("WaterMist"), sites)
			2:
				var fx = scenery.get_node("DigFx")
				_t.check("stage %d hangs lamp lines the lamp pool lights" % stage, fx.lamp_views.size() > 0, "%d lamp views" % fx.lamp_views.size())
				var low := 0
				for bulb: Vector3 in fx.lamp_centres:
					if bulb.y - sites.height(Vector2(bulb.x, bulb.z)) < 2.0:
						low += 1
				_t.check("stage %d keeps each lens above a rolling ball" % stage, low == 0 and fx.lamp_centres.size() >= 6,
					"%d low of %d lenses" % [low, fx.lamp_centres.size()])
				if stage == 4:
					var globes := scenery.find_child("LampGlobes", true, false) as MultiMeshInstance3D
					# Headless drawing keeps no instance places, so the posts come from the rows they are built from.
					var posts: Array[Vector2] = []
					for string: Array in DigScenery.LAMP_STRINGS:
						posts.append_array(string)
					var dark := posts.filter(func(post: Vector2) -> bool:
						return not fx.lamp_centres.any(func(at: Vector3) -> bool:
							return Vector2(at.x, at.z).distance_to(post) < 0.1 and absf(at.y - sites.height(post) - 4.62) < 0.5))
					_t.check("every lamp post on the Sinkhole's road gives light",
						posts.size() >= 14 and globes != null and globes.multimesh.instance_count == posts.size() and dark.is_empty(),
						"%d posts, dark: %s" % [posts.size(), dark])
				_t.check("stage %d cut faces raise grit" % stage, fx.faces.size() >= 6 and fx.grit.size() == 2, "%d faces" % fx.faces.size())
				_t.check("stage %d's dig effects are live on entry" % stage, fx.active and fx.available)
			3:
				_check_sky_surfaces(stage, stage_root, str(map.park))
				_check_highdraft_promises(stage, stage_root, scenery, map, highdraft_promises)
				var presence = scenery.get_node("Presence")
				var placed: int = map.park["contraption_rows"].filter(func(row: Dictionary) -> bool: return row["kind"] == "thermal").size()
				_t.check("stage %d skins every thermal of its layout with vents and rising air" % stage,
					presence.thermals.size() == placed and game.world.contraptions[stage].thermals.size() == placed,
					"%d vents, %d in the layout" % [presence.thermals.size(), placed])
				var fx = scenery.get_node_or_null("WindEffects")
				_t.check("stage %d runs the wind effects" % stage, fx != null and fx.thermals.size() == presence.thermals.size())
				game.player.reset_to(terrain.spawn_point(stage))
				await process_frame
				await process_frame
				var ball: Vector3 = game.player.ball_position()
				var sky: Node3D = scenery.get_node("Sky")
				_t.check("stage %d's sky rides with the ball" % stage, Vector2(sky.global_position.x - ball.x, sky.global_position.z - ball.z).length() < 1.0,
					"sky %s, ball %s, visible %s, processing %s" % [sky.global_position, ball, presence.is_visible_in_tree(), presence.can_process()])
	_t.check("the Highdraft draws cloud sea, far land, hemp net, hanging isle and spire",
		int(highdraft_promises["cloud_sea"]) == 2
		and int(highdraft_promises["far_land"]) == 2
		and int(highdraft_promises["sky_net_expected"]) >= 1
		and int(highdraft_promises["sky_net"]) == int(highdraft_promises["sky_net_expected"])
		and int(highdraft_promises["hanging_isle"]) == 1
		and int(highdraft_promises["crown_spire"]) == 1,
		str(highdraft_promises))
	# Stage 1 left memory when the run reached the Highdraft; entering it again builds its scenery again.
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	_t.check("a freed park stage gets its scenery back", terrain.geometry_root(1).get_node_or_null("SpillwayScenery") != null)
	game.queue_free()
	await physics_frame
	quit(_t.verdict())


func _check_basalt(scenery: Node3D, sites: ParkSites) -> int:
	var walls := scenery.get_node_or_null("BasaltColumnWalls") as Node3D
	var bodies := scenery.get_node_or_null("BasaltColumnColliders")
	var specs := DigScenery.malpais_basalt_specs()
	var count := specs.size()
	if not _t.check("each Sinkhole basalt wall has one body", count == BASALT_WALLS and walls != null
			and walls.get_child_count() == count and bodies != null and bodies.get_child_count() == count):
		return 0
	var collision_nodes := 0
	for i in count:
		var body := bodies.get_child(i) as StaticBody3D
		var drawn := DigScenery.basalt_column_transform(specs[i], sites.height(specs[i].at))
		var wall := walls.get_child(i) as Node3D
		_t.check("basalt wall %d is drawn at its mark" % i, wall != null and wall.transform.is_equal_approx(drawn))
		var shapes := body.get_child_count() if body != null else 0
		var has_box := body != null and body.collision_layer == 1 and shapes >= 1
		if has_box:
			for ci in shapes:
				var sh := body.get_child(ci) as CollisionShape3D
				has_box = has_box and sh != null and not sh.disabled and sh.shape is BoxShape3D
		_t.check("basalt wall %d has matching closed box collider(s)" % i,
			has_box and body.transform.is_equal_approx(drawn.orthonormalized()))
		collision_nodes += 1 + shapes
	return collision_nodes + _check_basalt_cliffs(scenery, sites)


# A cliff piece or a free stand is on its floor and has closed solids, as wide as the drawn rock.
func _check_basalt_cliffs(scenery: Node3D, sites: ParkSites) -> int:
	var holder := scenery.get_node_or_null("BasaltCliffs")
	var rows: Array = DigScenery.BASALT_CLIFFS
	if not _t.check("each basalt cliff of the list is built", holder != null and holder.get_child_count() == rows.size()):
		return 0
	var nodes := 0
	for i in rows.size():
		var piece := holder.get_child(i) as Node3D
		var solids := piece.find_children("*", "CollisionShape3D", true, false)
		var views := piece.find_children("*", "MeshInstance3D", true, false)
		_t.check("basalt cliff %d stands on the floor before it" % i, absf(piece.position.y - sites.height(rows[i].floor)) < 0.01)
		var far := views.filter(func(view: Node) -> bool: return String(view.name).ends_with("_far")).size()
		var fits: bool = solids.size() >= 1 and far >= 1 and views.size() == 2 * far
		if fits:
			var solid := AABB()
			for hull: CollisionShape3D in solids:
				fits = fits and hull.shape is ConvexPolygonShape3D and not hull.disabled
				for point: Vector3 in (hull.shape as ConvexPolygonShape3D).points:
					solid = solid.expand(point)
			var drawn := AABB()
			for view: MeshInstance3D in views:
				if not String(view.name).ends_with("_far"):
					drawn = drawn.merge(piece.global_transform.affine_inverse() * view.global_transform * view.mesh.get_aabb())
			fits = fits and absf(solid.size.x - drawn.size.x) < 1.6 and absf(solid.end.z - drawn.end.z) < 1.2
		_t.check("basalt cliff %d has closed solids the size of its rock" % i, fits)
		nodes += 1 + solids.size()
	return nodes


# A park that lays marked stone or net decks draws them, each with its own finish. Returns how many it draws.
func _check_sky_surfaces(stage: int, holder: Node, layout: String) -> int:
	var deck := 0
	var net := 0
	var missing := 0
	for view: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		var shape := String(view.name)
		if shape.begins_with("net_deck"):
			net += 1
		elif shape.begins_with("mesa_lip_kicker") or shape.begins_with("mesa_shelf_edge"):
			deck += 1
		else:
			continue
		if shape == "net_deck":
			var weave := view.get_active_material(0) as ShaderMaterial
			if weave == null or weave.shader == null or weave.shader.code != HighdraftFinishes.CATCH_FLOOR_SHADER_CODE \
					or weave.get_shader_parameter("net_pitch") != 1.25 or weave.get_shader_parameter("net_height") != 0.0 \
					or weave.get_shader_parameter("stone_normal") == null or weave.get_shader_parameter("stone_albedo") == null:
				missing += 1
			continue
		var mat := view.get_active_material(0) as BaseMaterial3D
		var textile := shape.begins_with("net_deck")
		var tile := "braided_net" if textile else "cloud_stone"
		if mat == null or not mat.uv1_world_triplanar or not mat.vertex_color_use_as_albedo or mat.normal_texture == null \
				or mat.albedo_texture == null or not mat.albedo_texture.resource_path.ends_with(tile + "_albedo.png"):
			missing += 1
	_t.check("stage %d keeps the marked stone and net weave across every detail level" % stage,
		(deck > 0) == (layout.contains("mesa_lip_kicker") or layout.contains("mesa_shelf_edge"))
		and (net > 0) == layout.contains("net_deck") and missing == 0,
		"%d bare of %d stone and %d net surfaces" % [missing, deck, net])
	return deck + net


func _check_highdraft_promises(stage: int, stage_root: Node3D, scenery: Node3D, map, counts: Dictionary) -> void:
	var far := stage_root.get_node_or_null("FarLand") as Node3D
	var cloud: MeshInstance3D = far.get_node_or_null("CloudSea") as MeshInstance3D if far != null else null
	var has_cloud := cloud != null and cloud.is_visible_in_tree() and cloud.mesh != null and cloud.mesh.get_surface_count() > 0
	var far_slices := 0
	if far != null:
		for view: MeshInstance3D in far.find_children("*", "MeshInstance3D", true, false):
			if not view.is_visible_in_tree() or view.mesh == null or view.mesh.get_surface_count() == 0:
				continue
			var mat := view.get_active_material(0) as ShaderMaterial
			if mat != null and mat.shader != null and mat.shader.resource_path.ends_with("far_land.gdshader"):
				far_slices += 1
	_t.check("stage %d draws its sea of cloud" % stage, has_cloud, "CloudSea=%s" % [str(cloud)])
	_t.check("stage %d draws its far land" % stage, far_slices > 0, "%d far land meshes" % far_slices)
	if has_cloud:
		counts["cloud_sea"] = int(counts["cloud_sea"]) + 1
	if far_slices > 0:
		counts["far_land"] = int(counts["far_land"]) + 1
	if map.has_method("sky_below") and float(map.sky_below()) > -INF:
		counts["sky_net_expected"] = int(counts["sky_net_expected"]) + 1
		var net := scenery.get_node_or_null("SkyNet") as MeshInstance3D
		var has_net := net != null and net.is_visible_in_tree() and net.mesh != null and net.mesh.get_surface_count() > 0
		_t.check("stage %d draws the hemp net below the decks" % stage, has_net, "SkyNet=%s" % [str(net)])
		if has_net:
			counts["sky_net"] = int(counts["sky_net"]) + 1
	var mark: Dictionary = map.park.get("landmark", {})
	var mark_kind := String(mark.get("kind", ""))
	var mark_node := "Landmark_%s" % String(mark.get("id", ""))
	if mark_kind == "sky_island":
		var isle := stage_root.find_child(mark_node, true, false) as Node3D
		var isle_meshes := _drawn_meshes(isle)
		_t.check("stage %d draws the hanging mountain" % stage, isle_meshes > 0, "%s meshes=%d" % [mark_node, isle_meshes])
		if isle_meshes > 0:
			counts["hanging_isle"] = int(counts["hanging_isle"]) + 1
	elif mark_kind == "spire":
		var spire := stage_root.find_child(mark_node, true, false) as Node3D
		var spire_meshes := _drawn_meshes(spire)
		_t.check("stage %d draws the spire" % stage, spire_meshes > 0, "%s meshes=%d" % [mark_node, spire_meshes])
		if spire_meshes > 0:
			counts["crown_spire"] = int(counts["crown_spire"]) + 1


static func _drawn_meshes(node: Node3D) -> int:
	if node == null or not node.is_visible_in_tree():
		return 0
	var count := 0
	for view: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if view.is_visible_in_tree() and view.mesh != null and view.mesh.get_surface_count() > 0:
			count += 1
	return count


func _wait_stage_build(game, stage_root: Node3D, stage: int) -> void:
	for _i in 240:
		var scenery_done := Spillway.is_park_built(stage_root)
		var c = game.world.contraptions.get(stage)
		var contraptions_done: bool = c == null or c.is_built()
		var far = stage_root.get_node_or_null("FarLand")
		var far_done: bool = far == null or not far.has_method("is_ready") or bool(far.call("is_ready"))
		if scenery_done and contraptions_done and far_done:
			return
		await process_frame


func _bodies(node: Node) -> int:
	if node == null:
		return 0
	return node.find_children("*", "CollisionObject3D", true, false).size() + node.find_children("*", "CollisionShape3D", true, false).size()


# Every row with a clear_view keeps trees out of its strip, and trees still stand just outside it, so the check cannot
# pass on an empty bank. The strip is worked out here from the row's own frame: along its run from the rear edge back
# depth_m, across its centre line half_width_m.
# Every puff of spray hangs low over the foot of a row that water falls over; a park with none has none.
func _check_spray(stage: int, mist: MeshInstance3D, sites) -> void:
	var falls: Array = sites.rows([], Spillway.PARK_WET).filter(func(row): return row.get("water_falls", false))
	if falls.is_empty():
		_t.check("stage %d hangs no spray where no water falls" % stage, mist == null)
		return
	if not _t.check("stage %d hangs spray at its falls" % stage, mist != null):
		return
	var stray := []
	for at: Vector3 in mist.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if not falls.any(func(row) -> bool: return _at_foot(row, at, sites)):
			stray.append(at)
	_t.check("stage %d: every puff hangs at the foot of falling water" % stage, stray.is_empty(), "%d corners stray, first %s" % [stray.size(), str(stray.slice(0, 2))])


static func _at_foot(row: Dictionary, at: Vector3, sites) -> bool:
	var f := ParkSites.frame(row)
	var foot: Vector2 = f["at"] + f["run"] * float(f["half_length"])
	var off := Vector2(at.x, at.z) - foot
	return absf(off.dot(f["run"])) <= 8.0 and absf(off.dot(f["run"].orthogonal())) <= float(f["half_width"]) + 6.0 \
		and at.y <= sites.height(foot) + 8.0


func _tree_feet(trees: Node3D) -> Array[Vector2]:
	var feet: Array[Vector2] = []
	for shell: Node3D in trees.find_children("Cottonwood*", "Node3D", false, false):
		feet.append(Vector2(shell.global_position.x, shell.global_position.z))
	return feet


func _channel_checks(stage: int, trees: Node3D, sites) -> void:
	var feet := _tree_feet(trees)
	var channels: Array = sites.rows(["half_pipe"])
	var inside := []
	for row: Dictionary in channels:
		for foot in feet:
			if ParkSites.ParkMap.footprint_contains(row, foot):
				inside.append([String(row["id"]), foot])
	_t.check("stage %d: no tree stands in a channel the ball rolls through" % stage,
		inside.is_empty() and not feet.is_empty() and not channels.is_empty(), "%d trees, %d channels, inside %s" % [feet.size(), channels.size(), inside])


func _clear_view_checks(trees: Node3D, rows: Array) -> void:
	var feet := _tree_feet(trees)
	var strips := 0
	for row: Dictionary in rows:
		if not row.has("clear_view"):
			continue
		strips += 1
		var run := Vector2.from_angle(PI * 0.5 - deg_to_rad(float(row["yaw_deg"])))
		var across := Vector2(-run.y, run.x)
		var back: float = -float(row["size"][0]) * 0.5
		var depth: float = row["clear_view"]["depth_m"]
		var half: float = row["clear_view"]["half_width_m"]
		var inside := 0
		var near := 0
		for foot in feet:
			var offset := foot - Vector2(float(row["at"][0]), float(row["at"][1]))
			var gap := Vector2(maxf(maxf(back - depth - offset.dot(run), offset.dot(run) - back), 0.0),
				maxf(absf(offset.dot(across)) - half, 0.0)).length()
			inside += 1 if gap == 0.0 else 0
			near += 1 if gap > 0.0 and gap <= NEAR_STRIP_M else 0
		_t.check("%s: no tree stands in its clear view" % row["id"], inside == 0, "%d of %d trees" % [inside, feet.size()])
		_t.check("%s: trees stand within %.0f m of its clear view" % [row["id"], NEAR_STRIP_M], near > 0, "%d trees" % near)
	_t.check("the siphon's park carries a clear view", strips > 0)
