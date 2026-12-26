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
	quit(_t.verdict())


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
	var first := await _roll(trees, speed)
	if _t.plant_active("--plant-stands-fast"):
		first.left = before
	_t.check("%s: the touched tree is gone" % what, first.left < before, "%d of %d stand" % [first.left, before])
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
