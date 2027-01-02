extends SceneTree
# PLANT --plant-bare-kiln -> [is laid brick with iron, glaze and embers]
# PLANT --plant-fat-kiln -> [follows the wall the ball touches]
# PLANT --plant-cold-kiln -> [each part of it takes its own heat]
# PLANT --plant-door-vanishes -> [a door that gives way falls in lumps, outward, and stays down]
# PLANT --plant-early-shards -> [a stack of boxes falls whole and breaks where it lands]
# PLANT --plant-few-embers -> [fire shows in rows all round the crater]
# PLANT --plant-low-vault -> [the great kiln leaves its road to the ball]

# A bottle kiln is drawn as a built thing, and where the ball meets its wall (presentation/kiln_bodies.gd against
# HeatWorks.BOTTLE), at every level of detail. Reads meshes only, over in two seconds.

const T := preload("res://tests/support/t.gd")
const Works := preload("res://src/world/heat_works.gd")
const Kilns := preload("res://src/presentation/kiln_bodies.gd")

const Door := preload("res://src/presentation/kiln_door.gd")
const Smash := preload("res://src/world/smash_show.gd")
const Stuff := preload("res://src/world/kiln_stuff.gd")

const Road := preload("res://src/presentation/kiln_road.gd")
const GraphTool := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")

const PARK := "res://src/world/park/park_kilns.json"
const BAKE := "res://assets/park/park_kilns"
const LEAST_CHAMBERS := 6
# What lies on the ground is no thicker. All else is in it or this high over the road.
const FLUSH_M := 0.1
const OVERHEAD_M := 5.0
const SIZE := Vector3(22, 26, 22)
# docs/DESIGN.md: a solid is at most 0.4 m from its drawing.
const OFF_M := 0.4
const DOOR_FREE_M := 3.1
const LEAST_TRIS: Array[int] = [12000, 5000, 2500]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("kiln_bodies_test")
	var kiln := Kilns.new()
	root.add_child(kiln)
	kiln.build({"size": SIZE, "frame": Transform3D.IDENTITY, "inverse": Transform3D.IDENTITY, "open": false, "share": 0.0})
	for level in Kilns.LOD_M.size():
		var views: Array[MeshInstance3D] = []
		for half: Node3D in [kiln.get_node("Crown"), kiln.get_node("Stump")]:
			for view: MeshInstance3D in half.find_children("*", "MeshInstance3D", false, false):
				if view.name.contains("Out") and view.visibility_range_begin == Kilns.LOD_M[level]:
					views.append(view)
		if T.plant_active("--plant-bare-kiln"):
			for view in views:
				view.mesh = CylinderMesh.new()
				view.material_override = StandardMaterial3D.new()
		_built(t, views, level)
		_follows(t, views, level)
	_heat(t, kiln)
	kiln.queue_free()
	_door(t)
	_boxes(t)
	_road(t)
	for i in 2:
		await process_frame
	quit(t.verdict())


func _built(t: T, views: Array[MeshInstance3D], level: int) -> void:
	var stuffs := {}
	var tris := 0
	var relief := true
	for view in views:
		for s in view.mesh.get_surface_count():
			var arrays := view.mesh.surface_get_arrays(s)
			var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			tris += floori(corners.size() / 3.0)
			var look := view.get_active_material(s) as ShaderMaterial
			relief = relief and look != null and look.get_shader_parameter("bumps") != null and arrays[Mesh.ARRAY_TEX_UV] != null and arrays[Mesh.ARRAY_TANGENT] != null
			if look != null:
				stuffs[look.resource_name] = true
	var whole := ["fired_brick", "iron_frame", "glazed_brick_green", "ember_hole", "ash"].all(func(stuff: String) -> bool: return stuffs.has(stuff))
	var _r := t.check("level %d is laid brick with iron, glaze and embers" % level, views.size() == 2 and whole and relief and tris > LEAST_TRIS[level], "%s, %d triangles, relief %s" % [stuffs.keys(), tris, relief])


# How far from its middle the solid wall is, that way and that high over the foot.
static func _wall_m(turn: float, high: float) -> float:
	var bit := TAU / Works.BOTTLE_SIDES
	# The wall is flat between its corners.
	var flat := cos(bit * 0.5) / cos(fposmod(turn, bit) - bit * 0.5)
	for k in range(1, Works.BOTTLE.size()):
		var low: Array = Works.BOTTLE[k - 1]
		var top: Array = Works.BOTTLE[k]
		if high <= top[1] * SIZE.y or k == Works.BOTTLE.size() - 1:
			return lerpf(low[0], top[0], clampf((high / SIZE.y - low[1]) / (top[1] - low[1]), 0.0, 1.0)) * SIZE.x * 0.5 * flat
	return 0.0


func _follows(t: T, views: Array[MeshInstance3D], level: int) -> void:
	var worst := 0.0
	var where := Vector3.ZERO
	var barred := 0
	# One bit of wall for each 9 degrees and 1.3 m, so nothing of it may be missing.
	var seen := {}
	for view in views:
		for s in view.mesh.get_surface_count():
			var slot: String = view.get_active_material(s).resource_name
			for p: Vector3 in view.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var at := p + Vector3.UP * SIZE.y * 0.5
				if T.plant_active("--plant-fat-kiln"):
					at *= Vector3(1.08, 1.0, 1.08)
				# The ash at its foot lies on the ground, flat enough to roll on.
				if slot == "ash" or at.y < 0.0:
					continue
				var turn := atan2(at.x, at.z)
				var off := Vector2(at.x, at.z).length() - _wall_m(turn, at.y)
				if absf(off) > absf(worst):
					worst = off
					where = at
				barred += int(at.z > 0.0 and absf(at.x) < DOOR_FREE_M and at.y > 0.2 and at.y < 6.4)
				seen[Vector2i(int(fposmod(turn, TAU) / TAU * 8.0), int(at.y / 5.2))] = true
	var _r1 := t.check("level %d follows the wall the ball touches" % level, absf(worst) <= OFF_M and seen.size() >= 40, "%.2f m off at %s, %d of 40 parts" % [worst, where, seen.size()])
	var _r2 := t.check("level %d leaves the door open" % level, barred == 0, "%d points in it" % barred)


# Only a paint that reads the number of its mesh shows a kiln warming up.
func _heat(t: T, kiln: Kilns) -> void:
	var cold := []
	for part: MeshInstance3D in kiln.find_children("*", "MeshInstance3D", true, false):
		var warms := part.name.begins_with("Belt") or part.name.contains("In") or part.name.contains("Out")
		var look := part.get_active_material(0) as ShaderMaterial
		if warms and (look == null or look.shader != Stuff.FIRED or T.plant_active("--plant-cold-kiln")):
			cold.append(part.name)
	var _r := t.check("each part of it takes its own heat", cold.is_empty(), str(cold))


# Bricked up it is one wall. Given way, its lumps are what is seen, from the first moment on, until they have sunk.
func _door(t: T) -> void:
	var row := {"size": Door.SIZE_M, "frame": Transform3D(Basis.IDENTITY, Vector3.UP * Door.SIZE_M.y * 0.5), "open": false}
	var door := Door.new()
	root.add_child(door)
	door.build(row)
	door.show_now(0.0)
	var whole: Node3D = door.find_child("Whole", true, false)
	var lumps := door.find_children("Lump_*", "MeshInstance3D", true, false)
	var shown := func() -> int: return lumps.filter(func(lump: Node3D) -> bool: return lump.visible).size()
	var stood: bool = whole.visible and shown.call() == 0
	row.open = true
	door.show_now(1.0 / 60.0)
	var gave: int = 0 if T.plant_active("--plant-door-vanishes") else shown.call()
	var seats := lumps.map(func(lump: Node3D) -> Vector3: return lump.position)
	var back := 0
	for i in 90:
		door.show_now(1.0 / 60.0)
		for k in lumps.size():
			var at: Vector3 = (lumps[k] as Node3D).position
			back += int(at.z < seats[k].z - 0.01 or at.y < -Door.SIZE_M.y * 0.5)
	var high: int = lumps.filter(func(lump: Node3D) -> bool: return lump.position.y > 0.5 - Door.SIZE_M.y * 0.5).size()
	var _r1 := t.check("a door that gives way falls in lumps, outward, and stays down", stood and not whole.visible and gave == lumps.size() and gave >= 20 and back == 0 and high == 0,
		"%d of %d lumps, %d went back or under, %d still up" % [gave, lumps.size(), back, high])
	for i in 240:
		door.show_now(1.0 / 60.0)
	var left: int = shown.call()
	row.open = false
	door.show_now(1.0 / 60.0)
	var _r2 := t.check("then the way is free, and the next time it is bricked up again", left == 0 and whole.visible and shown.call() == 0, "%d lumps left" % left)
	door.queue_free()


# What falls is what stood there: a box that turned into a shard, or shrank, in the air would be a jump.
func _boxes(t: T) -> void:
	var show := Smash.new()
	root.add_child(show)
	show.setup(Color.WHITE, func(_x: float, _z: float) -> float: return 0.0)
	var pictures: Dictionary = show.dress("saggar_stack", 4.0, "stack", 1)
	var stood: Node3D = pictures.visual
	var rest: Node3D = pictures.remains
	rest.position.y = 4.0
	show.add_child(rest)
	show.broke("stack", "", 1, Vector3.ZERO, Vector3(20, 0, 0))
	var early := 0
	var jump := 0.0
	var last := rest.get_children().map(func(box: Node3D) -> Vector3: return box.global_position)
	for step in 120:
		show.step(1.0 / 60.0)
		for i in rest.get_child_count():
			var box: MeshInstance3D = rest.get_child(i)
			var whole: bool = box.mesh == (stood.get_child(i) as MeshInstance3D).mesh and is_equal_approx(box.global_basis.get_scale().y, 1.0)
			early += int(box.global_position.y > 0.6 and (not whole or T.plant_active("--plant-early-shards")))
			jump = maxf(jump, box.global_position.distance_to(last[i]))
			last[i] = box.global_position
	var up := rest.get_children().filter(func(box: Node3D) -> bool: return box.global_position.y > 0.5).size()
	var _r := t.check("a stack of boxes falls whole and breaks where it lands", early == 0 and up == 0 and jump < 0.5, "%d broken in the air, %d still up, %.2f m in one step" % [early, up, jump])
	stood.free()
	show.queue_free()


# The great kiln stands over its road and in the banks beside it, and a ball rolls the ground it always rolled.
func _road(t: T) -> void:
	var heights: PackedFloat32Array = GraphTool.load_bake(BAKE)["ground"]
	var land := func(x: float, z: float) -> float: return Terrain.grid_height(heights, x, z)
	var works := Works.new()
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var rows: Array = park.heat_rows
	works.setup(null, rows.filter(func(row: Dictionary) -> bool: return row.kind == "draught").map(func(row: Dictionary) -> Dictionary: return Works.on_ground(row, land)))
	var chambers := 0
	var wrong := 0
	var where := Vector3.ZERO
	for r in works.rows:
		chambers += Road.seats(r, land).size()
		var low := 9.0 if T.plant_active("--plant-low-vault") else 0.0
		for part in Road.body(r, land):
			var levels: Array[PackedScene] = part[0]
			for level in levels:
				var model := level.instantiate()
				var points := PackedVector3Array()
				for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
					for s in view.mesh.get_surface_count():
						points.append_array(view.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
				model.free()
				for at: Transform3D in part[1]:
					for p in points:
						var here := at * p + Vector3.DOWN * low
						var road := here - at.basis.x * p.x
						if here.y - land.call(here.x, here.z) > FLUSH_M and here.y - land.call(road.x, road.z) < OVERHEAD_M:
							wrong += 1
							where = here
	works.free()
	# In each of twelve directions from the middle there are several.
	var ways := PackedInt32Array()
	var _sized := ways.resize(12)
	for at in Road.embers(Road.crests(land), land):
		if not T.plant_active("--plant-few-embers"):
			ways[floori(fposmod(atan2(at.x, at.z), TAU) / TAU * 12.0)] += 1
	var _r3 := t.check("fire shows in rows all round the crater", Array(ways).min() >= 5, str(ways))
	var _r1 := t.check("the great kiln stands over the deep part of its road", chambers >= LEAST_CHAMBERS, "%d chambers" % chambers)
	var _r2 := t.check("the great kiln leaves its road to the ball", wrong == 0, "%d points in the way, one at %s" % [wrong, where])
