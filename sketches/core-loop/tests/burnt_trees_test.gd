# smoke: solo fixed-fps=90 timeout=600s
# PLANT --plant-on-the-road -> [none stands on a way of the park or in one of its things]
# PLANT --plant-stands-fast -> [the touched tree is gone]
extends SceneTree

# The struck trees of the Crown, in the real game: they stand on firm ground off every way, the other parks have none, and one that
# the ball touches bursts and takes nothing from the ball, slow or fast, at 60, 90 and 120 Hz. The first ride breaks one,
# stakes mark the road, and what people built there is burnt too.

const Continued := preload("res://tests/support/continued_run.gd")
const BurntTrees := preload("res://src/world/burnt_trees.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const ParkGrowth := preload("res://src/core/park_growth.gd")
const Splinters := preload("res://src/world/splinters.gd")
const T := preload("res://tests/support/t.gd")

const ISLES := 5
const CROWN := 6
const CLOCKS := [60, 90, 120]
const OFF_WAY_M := 10.0
const OFF_THINGS_M := 6.0
const ROAD_M := 5.0
const START_M := 7.0
const RUN_S := 1.2
# The ground itself takes this much of a roll, more or less.
const SAME_MPS := 0.3
const STUMP_MOST_M := 0.4

var _t := T.new("burnt_trees_test")
var _c


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_c = Continued.new(self, "burnt_trees_test")
	await _c.start(ISLES)
	_t.check("the Isles have none", not _c.game.ctx.terrain.geometry_root(ISLES).has_node(BurntTrees.NAME))
	_t.check("nothing the Isles' people built is burnt", _built(ISLES) == {"beams": Color.WHITE, "sheets": [0.0]}, str(_built(ISLES)))
	_c.close()
	await _c.ticks(3)
	_c = Continued.new(self, "burnt_trees_test")
	await _c.start(CROWN)
	_c.game.ctx.calm = true
	var built := _built(CROWN)
	_t.check("the Crown's masts are charred and its cloths scorched", built.beams.get_luminance() < 0.3 and built.sheets == [1.0], str(built))
	_t.eq("the beams that other parks share are not", CampSurfaces.resolve(3, "ash_beam").albedo_color, Color.WHITE)
	var trees: Node = _c.game.ctx.terrain.geometry_root(CROWN).get_node(BurntTrees.NAME)
	var growth := ParkGrowth.of("park_crown")
	var rows: Array = growth.struck.duplicate()
	_t.eq("every tree and stake of the row stands", trees.standing(), BurntTrees.rows_of(growth).size())
	_t.check("most stand where the ride begins", rows.filter(func(row: Array) -> bool: return row[2] < -585.0).size() > rows.size() / 2)
	if _t.plant_active("--plant-on-the-road"):
		rows.append(["stub", 2.0, -600.0, 0, 1.0])
	_places(rows)
	_stakes(BurntTrees.rows_of(growth))
	await _first_ride(trees, growth.on_way[0])
	var hz := Engine.physics_ticks_per_second
	for clock: int in CLOCKS:
		Engine.physics_ticks_per_second = clock
		for speed: float in [3.0, 14.0, 40.0]:
			await _touch(trees, speed, "%d Hz, %.0f m/s" % [clock, speed])
	Engine.physics_ticks_per_second = hz
	await _breaks()
	quit(_t.verdict())


# A small stand of its own: every tree and stake breaks at the first touch from any side, leaves a stump too low to stop anything
# and splinters that go away again.
func _breaks() -> void:
	var rows := BurntTrees.rows_of(ParkGrowth.of("park_crown"))
	var flat := func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, lift, z)
	var ground := Node3D.new()
	root.add_child(ground)
	for kind: String in BurntTrees.KINDS:
		_t.eq("no splinter of a %s is inside out" % kind, _turned_in(kind), 0)
	_t.eq("every wall of a tree is drawn from the outside", await _inside_out(ground, flat), [])
	for side in 4:
		var trees: Node3D = BurntTrees.build(ground, rows, flat)
		var way := Vector3.BACK.rotated(Vector3.UP, side * PI * 0.5 + 0.3)
		for row: Array in rows:
			trees.roll_through(Vector3(row[1], 1.0, row[2]) - way * (1.0 + BurntTrees.TOUCH_M), 1.0, way * 20.0)
		_t.eq("side %d: every one the ball touches breaks" % side, trees.standing(), 0)
		if side == 0:
			_t.eq("each leaves a stump", trees.stumps().size(), rows.size())
			_t.check("no stump stands higher than a thing without a body may", trees.stumps().max() <= STUMP_MOST_M, "%.2f m" % trees.stumps().max())
			_t.check("and nothing of it is solid", trees.find_children("*", "CollisionObject3D", true, false).is_empty())
			var flying := trees.get_children().filter(func(n: Node) -> bool: return n is Splinters).size()
			_t.eq("each goes to splinters", flying, rows.size())
			for i in int((Splinters.LIFE_S + 0.5) * Engine.physics_ticks_per_second):
				await physics_frame
			_t.eq("which are gone soon after", trees.get_children().filter(func(n: Node) -> bool: return n is Splinters).size(), 0)
		trees.queue_free()
		await physics_frame
	ground.queue_free()


# Faces whose corners go round the other way than their normal says: they would be lit from behind.
func _turned_in(kind: String) -> int:
	var pieces := []
	Splinters.cut(BurntTrees.KINDS[kind], BurntTrees.paint_of, pieces)
	var at: PackedVector3Array = pieces[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = pieces[Mesh.ARRAY_NORMAL]
	var wrong := 0
	for i in range(0, at.size(), 3):
		wrong += int((at[i + 2] - at[i]).cross(at[i + 1] - at[i]).dot(normals[i]) < -0.000001)
	return wrong


# The kinds with more walls that face into the wood than out of it. Seen from outside such a trunk is hollow.
func _inside_out(ground: Node3D, flat: Callable) -> Array:
	var trees: Node3D = BurntTrees.build(ground, BurntTrees.KINDS.keys().map(func(kind: String) -> Array: return [kind, 0.0, 0.0, 0, 1.0]), flat)
	for tick in 30:
		await physics_frame
	var wrong := []
	for view: MultiMeshInstance3D in trees.find_children("*", "MultiMeshInstance3D", false, false):
		var walls: PackedVector3Array = view.multimesh.mesh.get_faces()
		var out := 0
		for i in range(0, walls.size(), 3):
			if walls[i].y > 1.0 or walls[i + 1].y > 1.0 or walls[i].y > -0.1 and walls[i + 1].y > -0.1 and walls[i + 2].y > -0.1:
				continue
			# Only the foot of the trunk, which stands round the middle. A wall seen from the front goes with the clock.
			var facing := (walls[i + 2] - walls[i]).cross(walls[i + 1] - walls[i])
			out += 1 if facing.dot((walls[i] + walls[i + 1] + walls[i + 2]) * Vector3(1, 0, 1)) > 0.0 else -1
		if out <= 0:
			wrong.append(String(view.name))
	trees.free()
	return wrong


# The colour of the masts' beams, and how burnt the landing cloths are.
func _built(stage: int) -> Dictionary:
	# A park without masts has nothing to char.
	var out := {"beams": Color.WHITE, "sheets": []}
	var scenery: Node = _c.game.ctx.terrain.geometry_root(stage).get_node("HighdraftScenery")
	for view: MultiMeshInstance3D in scenery.find_children("hd_mast*", "MultiMeshInstance3D", true, false):
		for s in view.multimesh.mesh.get_surface_count():
			var material := view.multimesh.mesh.surface_get_material(s)
			if material.resource_name == "camp_w3_ash_beam":
				out.beams = material.albedo_color
	for view: MeshInstance3D in scenery.get_node("HighdraftCloth").find_children("Sheet_*", "MeshInstance3D", true, false):
		var burnt: Variant = view.material_override.get_shader_parameter("burnt")
		out.sheets.append(float(burnt) if burnt != null else 0.0)
	out.sheets = [out.sheets.max()] if out.sheets.min() == out.sheets.max() else out.sheets
	return out


func _places(rows: Array) -> void:
	var map = _c.game.ctx.terrain.map()
	var bad := []
	var low := []
	var things := []
	for table: String in ["activity_rows", "destructible_rows", "ring_rows", "home_rows", "contraption_rows", "survival_rows"]:
		for thing: Dictionary in map.park.get(table, []):
			var at: Array = thing.get("at", thing.get("post", {}).get("at", []))
			if not at.is_empty():
				things.append(Vector2(at[0], at[-1]))
	for thing: Dictionary in map.park.park_rows:
		if thing.recipe == "anchor_hoodoo":
			things.append(Vector2(thing.at[0], thing.at[-1]))
	for row: Array in rows:
		var at := Vector2(row[1], row[2])
		if map.line_within(at, OFF_WAY_M) or things.any(func(o: Vector2) -> bool: return o.distance_to(at) < OFF_THINGS_M):
			bad.append(row)
		if _c.game.ctx.terrain.height(at.x, at.y) < map.sky_below():
			low.append(row)
	_t.check("none stands on a way of the park or in one of its things", bad.is_empty(), str(bad))
	_t.check("all stand on firm ground", low.is_empty(), str(low))


# Both edges of the first road show, and nothing but a tree that is meant to be hit stands between them.
func _stakes(rows: Array) -> void:
	var edge := rows.filter(func(row: Array) -> bool: return row[0] == "stake" and row[2] < -560.0)
	_t.check("stakes stand along both edges of the first road", [-1.0, 1.0].all(func(side: float) -> bool:
		return edge.filter(func(row: Array) -> bool: return signf(row[1]) == side).size() >= 15), str(edge.size()))
	_t.check("and leave the road between them free", edge.all(func(row: Array) -> bool: return absf(row[1]) > ROAD_M), str(edge))


# Whoever only rolls on from where the park begins breaks a tree, and so learns that they give way.
func _first_ride(trees: Node, row: Array) -> void:
	var spawn: Vector2 = _c.game.ctx.terrain.map().spawn
	var from := Vector3(spawn.x, _c.game.ctx.terrain.height(spawn.x, spawn.y) + 1.05, spawn.y)
	var before: int = trees.standing()
	_c.game.player.reset_to(from, Vector3.BACK * 14.0)
	while _c.game.player.shown_position().z < float(row[2]) + 3.0 and _c.game.player.shown_position().y > from.y - 40.0:
		await physics_frame
	_t.eq("the first ride straight on breaks one tree", trees.standing(), before - 1)


# The same roll twice from the same place: through the tree, and once it is gone.
func _touch(trees: Node, speed: float, what: String) -> void:
	var before: int = trees.standing()
	var stumps: int = trees.stumps().size()
	var first := await _roll(trees, speed)
	if _t.plant_active("--plant-stands-fast"):
		first.left = before
	_t.check("%s: the touched tree is gone" % what, first.left < before, "%d of %d stand" % [first.left, before])
	_t.eq("%s: and has left one stump for each that broke" % what, trees.stumps().size() - stumps, before - trees.standing())
	var second := await _roll_from(first.from, first.way, speed)
	_t.check("%s: the ball rolls as if no tree had stood there" % what, absf(first.speed - second) < SAME_MPS, "%.2f and %.2f m/s" % [first.speed, second])


func _roll(trees: Node, speed: float) -> Dictionary:
	var at: Vector3 = trees.next_standing()
	var way := Vector3(0.0, 0.0, 1.0)
	var reach := START_M if speed > 10.0 else 2.5
	var from := at - way * reach
	from.y = _c.game.ctx.terrain.height(from.x, from.z) + 1.05
	var ends := await _roll_from(from, way, speed)
	return {"from": from, "way": way, "speed": ends, "left": trees.standing()}


func _roll_from(from: Vector3, way: Vector3, speed: float) -> float:
	var player = _c.game.player
	player.reset_to(from, way * speed)
	for i in int(RUN_S * Engine.physics_ticks_per_second):
		player.grant_immunity(1.0)
		await physics_frame
	return Vector2(player.state.velocity.x, player.state.velocity.z).length()
