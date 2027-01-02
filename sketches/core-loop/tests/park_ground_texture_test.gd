extends SceneTree

# The park keeps two terrain slots. Loading a different world must change the
# live slot's artwork even when the old slot is reused.
# PLANT --plant-bare-fin -> [carries drawn rock from foot to back]
# PLANT --plant-no-stones -> [fallen stones lie at the terraces]

const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const MaterialSlots := preload("res://src/presentation/material_slots.gd")
const Palette := preload("res://src/core/palette.gd")
const Scenery := preload("res://src/presentation/spillway_scenery.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const Rubble := preload("res://src/world/park/rubble.gd")
const T := preload("res://tests/support/t.gd")

const Table := preload("res://src/core/park_defs.gd")
const SLICKROCK := preload("res://assets/park/spillway_slickrock.gdshaderinc")
const FLUME_CANYON := preload("res://assets/park/flume_canyon.gdshaderinc")
const BASALT := preload("res://assets/park/sinkhole_strata.gdshaderinc")
const STRATA := preload("res://assets/park/pit_strata.gdshaderinc")
const GRANITE := preload("res://assets/park/highdraft_ground.gdshaderinc")
const EROSION_TILE := preload("res://assets/park/spillway_erosion.png")
const QUARRY := ["w2_cinder_slag", "w2_basalt_strata"]
const SKY := ["w3_aerial_deck", "w3_cloud_stone"]
const CANVAS := ["w3_braided_net", "w3_sailcloth_canopy"]

class World:
	extends Node3D

var t := T.new("park_ground_texture_test")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var w := World.new()
	root.add_child(w)
	var camera := Camera3D.new()
	w.add_child(camera)
	camera.current = true
	var terrain := Terrain.new(Table)
	terrain.build(w)
	var row: Dictionary = MaterialSlots.row("ground")
	var sand := [row.textures.floor_map, row.textures.strata_map]
	t.check("the Spillway filters distant cracks and grit with mipmaps", EROSION_TILE.get_image().has_mipmaps())
	# The floor's tile size is the non-park floor's: sandstone.gdshader's own floor_metres default.
	var shader_text := FileAccess.get_file_as_string("res://src/presentation/sandstone.gdshader")
	var found := RegEx.create_from_string("uniform float floor_metres = ([0-9.]+);").search(shader_text)
	# Read by name so the test still runs, and fails on its checks, where the constant is missing.
	var floor_metres := float((load("res://src/world/park/park_terrain.gd") as Script).get_script_constant_map().get("GROUND_FLOOR_METRES", 0.0))
	t.check("park_terrain.gd declares GROUND_FLOOR_METRES", floor_metres > 0.0)
	t.check("sandstone.gdshader declares floor_metres", found != null)
	if found != null:
		t.near("park floor tile = sandstone floor_metres", floor_metres, float(found.get_string(1)), 0.0001)
	var dam := [sand, [floor_metres, float(row.triplanar_scale)]]
	var quarry := [QUARRY, [10.0, 8.0]]
	var grounds := {1: dam, 2: dam, 3: quarry, 4: quarry, 5: [SKY, [24.0, 12.0]], 6: [CANVAS, [5.0, 22.0]]}
	var loaded := {}
	await process_frame
	var nodes: Array = w.get_children().filter(func(n): return n.name.begins_with("ParkRender"))
	t.eq("park build makes two render nodes", nodes.size(), 2)
	terrain.use(1)
	await physics_frame
	_check_window(terrain, w.get_world_3d().direct_space_state)
	for stage in [1, 2, 3, 4, 5, 6, 2, 1]:
		# As after a long ride. A slot with young maps is not reused, see layered_textures_test.
		for node in nodes:
			node.remove_meta(ParkTerrain.UPLOADED)
		terrain.prepare(stage)
		terrain.use(stage)
		await process_frame
		var current: Node = terrain.park_ground(stage).terrain3d
		t.check("the park owns one visible slot", nodes.has(current) and current.visible and nodes.filter(func(n): return n.visible).size() == 1)
		loaded[current] = stage
		if Table.world_of(stage) == 3:
			var data: Object = current.data
			var lanes: Array = terrain.map().park.wear_rows
			var decks := 0
			for lane: Dictionary in lanes:
				var mid: Array = lane.points[lane.points.size() / 2]
				var point := Vector3(mid[0], 0.0, mid[1])
				if not data.get_control_auto(point) and data.get_control_base_id(point) == 1 \
						and data.get_control_overlay_id(point) == 0 and data.get_control_blend(point) > 0.8:
					decks += 1
			t.check("stage %d wears a deck into each haul lane" % stage, decks == lanes.size() and decks > 0, str(decks))
			if stage == 5:
				t.check("the approach carries a deck under both sides of the ball",
					data.get_control_blend(Vector3(-5, 0, -702)) > 0.8 and data.get_control_blend(Vector3(5, 0, -702)) > 0.8)
				t.check("the launch lane keeps bare stone on both sides",
					data.get_control_blend(Vector3(-23, 0, -670)) == 0.0 and data.get_control_blend(Vector3(23, 0, -670)) == 0.0
					and data.get_control_blend(Vector3(5, 0, -670)) > 0.8)
			t.check("stage %d leaves the shoulder clear" % stage, data.get_control_base_id(Vector3(530.0, 0.0, 430.0)) == 1 and data.get_control_blend(Vector3(530.0, 0.0, 430.0)) == 0.0)
		for node in nodes:
			var label := "stage %d %s" % [stage, node.name]
			var ground: Array = grounds[loaded.get(node, 1)]
			_check_node(node, ground[0], ground[1], label)
			var material: Object = node.material
			var named: Shader = material.shader_override
			var shader: Shader = named.get_meta(ParkTerrain.PAINTER, null) if named != null else null
			var active: bool = shader != null and material.shader_override_enabled
			var passes := shader.code.count(SLICKROCK.code) if active else 0
			t.eq(label + " applies slickrock once in the Dam", passes, 1 if loaded.get(node) == 1 else 0)
			var canyon := shader.code.count(FLUME_CANYON.code) if active else 0
			t.eq(label + " applies flume canyon sandstone only in the Flume", canyon, 1 if loaded.get(node) == 2 else 0)
			var beds := shader.code.count(STRATA.code) if active else 0
			t.eq(label + " exposes ironstone only in the pit", beds, 1 if loaded.get(node) == 3 else 0)
			var basalt := shader.code.count(BASALT.code) if active else 0
			t.eq(label + " exposes vesicular basalt only in the sinkhole", basalt, 1 if loaded.get(node) == 4 else 0)
			# The height map stands before the hole's model in places: the floor there is drawn back behind it.
			var behind := shader.code.count("v_vertex = behind_walls(v_vertex);") if active else 0
			t.eq(label + " draws the floor behind a model's wall only in the sinkhole", behind, 1 if loaded.get(node) == 4 else 0)
			var granite := shader.code.count(GRANITE.code) if active else 0
			t.eq(label + " lays granite only on the islands and the crown", granite, 1 if loaded.get(node) in [5, 6] else 0)
			if active:
				t.check(label + " has a compiled terrain shader", not shader.get_shader_uniform_list().is_empty())
	t.eq("both terrain slots take a turn", loaded.size(), 2)
	if nodes.size() == 2:
		t.check("each render node has its own asset list", nodes[0].assets != null and nodes[0].assets != nodes[1].assets)
	quit(t.verdict())


func _check_window(terrain, space: PhysicsDirectSpaceState3D) -> void:
	var arch: Node = terrain.park_rows(1).get_node_or_null("Park_tailwater_window")
	if not t.check("the tailwater crossing has a rock span", arch != null):
		return
	Scenery.dress_park_architecture(terrain.geometry_root(1))
	for name in ["tailwater_window", "training_wall_west", "training_wall_east"]:
		var rock: Node = terrain.park_rows(1).get_node("Park_" + name)
		var meshes := rock.find_children("*", "MeshInstance3D", true, false)
		t.check(name + " carries the exposed sandstone beds",
				meshes.any(func(view): return view.get_active_material(0) == Scenery.SANDSTONE))
	_check_drawn_rock(terrain)
	var bar: Node = terrain.park_rows(1).get_node("Park_tailwater_bar")
	var sheet: MeshInstance3D = bar.find_child("dam_tailwater_bar", true, false)
	var extent := sheet.get_aabb().size
	for shell: MeshInstance3D in bar.find_children("*", "MeshInstance3D", true, false):
		var water := shell.get_active_material(0) as ShaderMaterial
		t.check("the shoreline follows one footprint across %s" % shell.name,
				water != null and water.get_shader_parameter("half_span") == Vector2(extent.x, extent.z) * 0.5)
	for foot in [Vector2(-54, 422), Vector2(-56, 444), Vector2(22, 436), Vector2(28, 452),
			Vector2(-29, 458), Vector2(36, 508), Vector2(50, 522), Vector2(68, 516), Vector2(52, 580),
			Vector2(80, 586), Vector2(-54, 538), Vector2(-50, 580)]:
		var point := Vector3(foot.x, terrain.height(foot.x, foot.y), foot.y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP, point + Vector3.DOWN, 1))
		t.check("the bank at %s meets the rolling surface" % foot,
				not hit.is_empty() and hit.position.distance_to(point) < 0.05, str(hit))
	t.check("the high shelf and lower approach are distinct",
			terrain.height(22, 452) > 6.0 and terrain.height(22, 436) > 0.75)
	t.check("the sluice terrace stands above two steps with a low saddle between them",
			terrain.height(68, 516) > 9.0 and terrain.height(50, 522) > 5.0
			and terrain.height(36, 508) > 1.0 and terrain.height(48, 534) < 0.0 and terrain.height(58, 528) < 0.0)
	t.check("the way along the dam's foot is level and open behind them",
			range(40, 101, 4).all(func(x: int) -> bool: return absf(terrain.height(x, 580)) < 0.5))
	var clear := true
	for z in range(488, 596, 2):
		for x in range(-18, 19, 2):
			clear = clear and terrain.height(x, z) <= 0.1
	t.check("the full gate approach between the shelves stays below the beacon sill", clear)
	for x in range(-18, 9, 2):
		var z := 466.0 - (x + 4) * 0.49
		var floor_point := Vector3(x, terrain.height(x, z), z)
		var ray := PhysicsRayQueryParameters3D.create(floor_point + Vector3.UP * 0.25, floor_point + Vector3.UP * 35.0, 1)
		var roof := space.intersect_ray(ray)
		t.check("a hop clears the rock span at x %d" % x,
				not roof.is_empty() and arch.is_ancestor_of(roof.collider) and roof.position.y - floor_point.y >= 9.0, str(roof))
	var scenery := Scenery.build_park(terrain.geometry_root(1), terrain.map(), terrain.ground_callable(1), 1)
	var dam: Node = terrain.park_rows(1).landmark
	var wall_material := preload("res://assets/park/dam_concrete.tres")
	for name in ["landmark_dam", "landmark_dam_mid", "landmark_dam_far"]:
		var face := dam.find_child(name, true, false) as MeshInstance3D
		if t.check(name + " has a wall", face != null):
			var poured := false
			for i in face.mesh.get_surface_count():
				poured = poured or face.get_active_material(i) == wall_material
			t.check(name + " is the Dam's concrete at every distance", poured)
			t.check(name + " is solid concrete with no painted view in it",
					not wall_material.shader.get_shader_uniform_list().any(func(row): return row.name == "canyon"))
	for label in ["spillway_outfall", "spillway_seep"]:
		var part := scenery.find_child(label, true, false) as MeshInstance3D
		if t.check(label + " is present on the dam", part != null):
			for i in part.mesh.get_surface_count():
				t.check(label + " dresses surface %d" % i, part.get_active_material(i) is ShaderMaterial)
			t.check(label + " leaves contact to the baked bank", part.get_parent().find_children(
					"*", "CollisionObject3D", true, false).is_empty())
			if label == "spillway_seep":
				t.check("the plume and its leaves cast no solid shadows",
						part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


# The natural ridges and the terraces' foot have no model of their own: the park's walls are drawn as rock from its height map
# (cliff_skin.gd), with fallen stones at their foot (rubble.gd). A model there would be the same wall twice.
func _check_drawn_rock(terrain) -> void:
	var ground: Node = terrain.park_ground(1)
	var faces := PackedVector3Array()
	var painted := true
	for tile: MeshInstance3D in ground.get_node("Cliffs").find_children("*", "MeshInstance3D", true, false):
		var paint := tile.material_override as ShaderMaterial
		painted = painted and paint != null and paint.shader != null and paint.shader.resource_path == CliffSkin.ROCK
		if tile.position.distance_to(Vector3(0, tile.position.y, 392)) < 200.0:
			for corner in tile.mesh.get_faces():
				faces.append(tile.position + corner)
	t.check("all drawn rock wears the sandstone paint", painted)
	var ridges: Array = terrain.map().park.park_rows.filter(ParkRecipes.rock_over_ground)
	var twice := ridges.filter(func(row: Dictionary) -> bool:
		return not terrain.park_rows(1).get_node("Park_" + String(row.id)).find_children("*", "GeometryInstance3D", true, false).is_empty())
	t.check("no natural ridge is drawn a second time by a model", ridges.size() >= 10 and twice.is_empty(),
			"%d ridges, %s" % [ridges.size(), twice.map(func(row): return row.id)])
	for name: String in ["west_lane_fin", "east_lane_fin"]:
		var row: Dictionary = terrain.map().park.park_rows.filter(func(r: Dictionary) -> bool: return r.id == name)[0]
		var bare := []
		var from := roundi(row.at[1] - row.size[0] * 0.5) + 10
		var to := roundi(row.at[1] + row.size[0] * 0.5) - 10
		# Lowest and highest drawn point on each flank, in a cut across the fin every 5 m.
		var cuts := {}
		for i in range(0, 0 if T.plant_active("--plant-bare-fin") else faces.size(), 3):
			var corners := [faces[i], faces[i + 1], faces[i + 2]]
			if corners.all(func(at: Vector3) -> bool: return absf(at.x - row.at[0]) > row.size[2]):
				continue
			var near: float = minf(corners[0].z, minf(corners[1].z, corners[2].z))
			var far: float = maxf(corners[0].z, maxf(corners[1].z, corners[2].z))
			var z := from + maxi(ceili((near - from) / 5.0), 0) * 5
			while z <= mini(floori(far), to):
				for k in 3:
					var a: Vector3 = corners[k]
					var b: Vector3 = corners[(k + 1) % 3]
					if (a.z - z) * (b.z - z) > 0.0 or is_equal_approx(a.z, b.z):
						continue
					var at := a.lerp(b, (z - a.z) / (b.z - a.z))
					if absf(at.x - row.at[0]) < row.size[2]:
						var key := Vector2i(signi(roundi((at.x - row.at[0]) * 100.0)), z)
						var span: Vector2 = cuts.get(key, Vector2(INF, -INF))
						cuts[key] = Vector2(minf(span.x, at.y), maxf(span.y, at.y))
				z += 5
		for side: int in [-1, 1]:
			for z in range(from, to + 1, 5):
				var span: Vector2 = cuts.get(Vector2i(side, z), Vector2.ZERO)
				var rise: float = terrain.height(row.at[0], z) - terrain.height(row.at[0] + side * row.size[2], z)
				if span.y - span.x < rise * 0.8:
					bare.append([side, z, snappedf(span.y - span.x, 0.1), snappedf(rise, 0.1)])
		t.check(name + " carries drawn rock from foot to back on both flanks", bare.is_empty(), str(bare))
	t.check("the terraces' foot has no shingle model under the drawn rock",
			Scenery.relief_rows("park_dam", "landmark_dam").all(func(relief: Dictionary) -> bool: return not relief.path.ends_with("spillway_shingle.glb")))
	var stones := Rubble.read_stones("res://assets/park/park_dam/rubble.bin").filter(func(stone: Dictionary) -> bool:
		return Rect2(-62, 394, 90, 94).has_point(Vector2(stone.x, stone.z)) and not T.plant_active("--plant-no-stones"))
	t.check("fallen stones lie at the terraces' foot in its place", stones.size() > 100 and ground.get_node("Rubble").get_child_count() > 0, "%d stones" % stones.size())


# Terrain3D's tile is 1 / (uv_scale * 0.5) at control 0 (see park_terrain.gd ground_assets).
func _check_node(node: Node, want: Array, metres: Array, label: String) -> void:
	var assets: Object = node.assets
	t.check(label + " has assets", assets != null)
	if assets == null:
		return
	t.check(label + " texture list non-empty", assets.get_texture_count() > 0)
	t.eq(label + " texture count", assets.get_texture_count(), 2)
	for i in mini(2, assets.get_texture_count()):
		var tex: Object = assets.get_texture(i)
		var id: String = want[i]
		var path := "res://assets/textures/pbr/nb3_%s_albedo.png" % id if want in [QUARRY, SKY, CANVAS] else Palette.look_texture(id).resource_path
		t.eq(label + " texture %d path" % i, tex.albedo_texture.resource_path if tex.albedo_texture else "", path)
		t.eq(label + " texture %d matched normal" % i, tex.normal_texture, Palette.look_normal(id))
		t.check(label + " has a mipmapped normal", tex.normal_texture != null and tex.normal_texture.get_image().has_mipmaps())
		t.near(label + " texture %d tile metres" % i, 2.0 / tex.uv_scale, float(metres[i]), 0.001)
	var material: Object = node.material
	t.check(label + " auto-shader on", material.auto_shader)
