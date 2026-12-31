# smoke: fixed-fps=60 timeout=300s
extends SceneTree

# What is drawn as floor holds. On every landing curve of the high decks and round the bowl the sailcloth and the spar at
# its foot end where the ground ends: there is ground right under each point of them, a ball set down each metre up to the
# edge stays up, and one that rolls out slowly stays on the cloth until it is past the spar, at 60, 90 and 120 Hz.
# Planted: a sheet that runs on 2 m past the foot of its curve, where the ground is cut away, and a spar further out are
# caught in each of these ways.
# The sheet runs unbroken up to its rope: the spar piece leaves out the strip of canvas it brings, which would cover it.

const T := preload("res://tests/support/t.gd")
const Cloth := preload("res://src/presentation/highdraft_cloth.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const Terrain := preload("res://src/world/terrain.gd")

# Sheets of each park: one for each landing curve, and eight round the Islands' bowl.
const SHEETS := {"park_islands": 13, "park_crown": 2}
# The part of a sheet beside its foot that is felt for ground, and how far under the cloth that may lie.
const FELT_M := 10.0
const SINKS_M := 0.4
# Points this close to the border of a triangle move in, so that no ray runs along an edge of the ground.
const INSIDE := 0.98
const CORNERS := [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5), Vector3(0.5, 0, 0.5)]
# Past the foot of the curve, which is where the row in the park's file ends.
const PLANT_M := 2.0
# Places on a spar piece: along it, and out to its rope. A terrace may stand on one, so its ground is looked for from above.
const SPAR_X := [-9.9, -5.0, 0.0, 5.0, 9.9]
const SPAR_Z := [0.0, 0.7, 1.3]
const SPAR_ABOVE_M := 8.0
# Round the bowl the ground still holds in places up to this far out.
const SPAR_PLANT_M := 5.0
# Before the loom's landing curve the deck runs on, a step lower, under the three spars at its foot.
const RUNS_ON := {"park_islands": 3}
const SET_DOWN_S := 0.4
# The curve carries the ball out by itself, so it starts almost at rest.
const ROLL_FROM_M := 8.0
const ROLL_MPS := 2.0
const ROLL_S := 6.0
const ACROSS := [0.15, 0.5, 0.85]

class Park:
	var DEFS: Array

	func _init(map: String) -> void:
		DEFS = [{"map": map, "stage": 1, "world": 3}]


var t := T.new("highdraft_cloth_holds_test")
var _world: Node3D
var _land
var _player: PlayerBall


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	physics_interpolation = false
	for map: String in SHEETS:
		await _park(map)
	quit(t.verdict())


func _park(map: String) -> void:
	_land = Terrain.new(Park.new(map))
	_world = Node3D.new()
	root.add_child(_world)
	_world.add_child(Camera3D.new())
	_land.build(_world)
	_land.use(1)
	while not _land.is_ready(1) or not _land.rows_ready(1):
		await physics_frame
	_land.finish_scatter(1)
	var cloth := Cloth.build(_world, _land.maps[0], _land.ground_callable(1))
	var events := GameEvents.new()
	_world.add_child(events)
	_player = PlayerBall.new()
	_world.add_child(_player)
	_player.source = Intent.Scripted.new()
	_player.setup(Tuning.new(), events, _land.spawn_point(1))
	_player.set_process(false)
	await physics_frame
	var sheets := cloth.find_children("Sheet_*", "MeshInstance3D", true, false)
	t.eq("%s: the sheets" % map, sheets.size(), SHEETS[map])
	for sheet: MeshInstance3D in sheets:
		var points := _points(sheet.mesh)
		var bare := points.filter(func(p: Vector3) -> bool: return not _held(p))
		t.check("%s: ground under all of the cloth at its foot" % sheet.name, not points.is_empty() and bare.is_empty(),
			"%d of %d places bare, %s" % [bare.size(), points.size(), bare.slice(0, 3)])
	_spars(cloth, int(RUNS_ON.get(map, 0)))
	_strips(cloth)
	for sheet: MeshInstance3D in sheets:
		for share: float in ACROSS:
			await _set_down(sheet, share)
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for sheet: MeshInstance3D in sheets:
			await _roll_out(sheet, hz)
	Engine.physics_ticks_per_second = rate
	_world.free()


# There is something solid close under this drawn point.
func _held(p: Vector3, above := SINKS_M) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * above, p + Vector3.DOWN * SINKS_M)
	return not _world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


# Places on the sheet beside its foot, no more than a metre apart.
func _points(mesh: Mesh) -> Array:
	var rows: Array = mesh.surface_get_arrays(0)
	var at: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var ways: PackedVector2Array = rows[Mesh.ARRAY_TEX_UV]
	var order: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
	var out := []
	for i in range(0, order.size(), 3):
		if ways[order[i]].y > FELT_M:
			continue
		var a := at[order[i]]
		var b := at[order[i + 1]]
		var c := at[order[i + 2]]
		for share: Vector3 in CORNERS:
			var near := share * INSIDE + Vector3.ONE * (1.0 - INSIDE) / 3.0
			out.append(a * near.x + b * near.y + c * near.z)
	return out


# The spars at the feet slope down outward. Those at the top of a curve lie on the deck.
func _spars(cloth: Node3D, runs_on: int) -> void:
	var seats := {}
	for view: MultiMeshInstance3D in cloth.find_children("hd_canvas_edge_*", "MultiMeshInstance3D", true, false):
		for seat: Transform3D in view.get_meta("seats"):
			seats[seat] = true
	var bare := []
	var feet := 0
	var caught := 0
	for seat: Transform3D in seats:
		for x: float in SPAR_X:
			for z: float in SPAR_Z:
				var p := seat * Vector3(x, 0.0, z)
				if not _held(p, SPAR_ABOVE_M):
					bare.append(p)
		if seat.basis.z.y < 0.0:
			feet += 1
			caught += int(not _held(seat * Vector3(0.0, 0.0, SPAR_Z[-1] + SPAR_PLANT_M)))
	t.check("ground under every spar out to its rope", not seats.is_empty() and bare.is_empty(), "%d places bare on %d spars, %s" % [bare.size(), seats.size(), bare.slice(0, 3)])
	t.check("planted: spars %.0f m further out hang over nothing" % SPAR_PLANT_M, feet > runs_on and caught == feet - runs_on, "%d of %d" % [caught, feet])


func _strips(cloth: Node3D) -> void:
	var left := 0
	var hanging := 0
	var planted := 0
	for view: MultiMeshInstance3D in cloth.find_children("hd_canvas_edge_*", "MultiMeshInstance3D", true, false):
		for rows: Array in _canvas(view.multimesh.mesh):
			left += Cloth.strip_of(rows).size()
			hanging += (rows[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var source: Node = (load(Cloth.KIT + "hd_canvas_edge.glb") as PackedScene).instantiate()
	for part: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		for rows: Array in _canvas(part.mesh):
			planted += Cloth.strip_of(rows).size()
	source.free()
	t.check("no strip of the spar piece on the sheet, its hanging cloth stays", left == 0 and hanging > 0, "%d and %d triangles" % [left, hanging])
	t.check("planted: the piece as it comes has that strip", planted > 0, "%d triangles" % planted)


# The surfaces of canvas: they are the ones that reach down the furthest.
func _canvas(mesh: Mesh) -> Array:
	return range(mesh.get_surface_count()).map(func(s: int) -> Array: return mesh.surface_get_arrays(s)).filter(func(rows: Array) -> bool:
		return Array(rows[Mesh.ARRAY_VERTEX]).any(func(p: Vector3) -> bool: return p.y < -1.0))


# One line of the sheet from its foot inward, `share` of the way across.
func _line(sheet: MeshInstance3D, share: float) -> PackedVector3Array:
	var rows: Array = sheet.mesh.surface_get_arrays(0)
	var at: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var ways: PackedVector2Array = rows[Mesh.ARRAY_TEX_UV]
	var wide := 0
	while is_equal_approx(ways[wide].y, ways[0].y):
		wide += 1
	var out := PackedVector3Array()
	for k in range(int(share * (wide - 1)), at.size(), wide):
		out.append(at[k])
	return out


# How far out from its edge a sheet would reach that ran on past the foot.
func _planted(sheet: MeshInstance3D) -> float:
	return (sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[0].y + PLANT_M


# The point of a line `in_m` metres in from its foot. Outside of it the line runs straight on.
func _on(line: PackedVector3Array, in_m: float) -> Vector3:
	var k := clampi(floori(in_m / Cloth.CELL_M), 0, line.size() - 2)
	return line[k].lerp(line[k + 1], in_m / Cloth.CELL_M - k)


func _set_down(sheet: MeshInstance3D, share: float) -> void:
	var line := _line(sheet, share)
	var planted := -_planted(sheet)
	var fell := []
	for in_m: float in [planted, 0.1, 1.0, 2.0, 3.0, 4.0, 5.0]:
		var at := _on(line, in_m)
		_player.reset_to(at + Vector3.UP * (Tuning.RADIUS + 0.1), Vector3.ZERO)
		for tick in int(SET_DOWN_S * Engine.physics_ticks_per_second):
			await physics_frame
		if _player.shown_position().y < at.y + Tuning.RADIUS - SINKS_M:
			fell.append(in_m)
	t.check("%s at %.2f: a ball set down stays up each metre to the edge, and falls past it (planted)" % [sheet.name, share],
		fell == [planted], "fell at %s" % [fell])


func _roll_out(sheet: MeshInstance3D, hz: int) -> void:
	var line := _line(sheet, 0.5)
	var inward := line[1] - line[0]
	inward.y = 0.0
	inward = inward.normalized()
	_player.reset_to(_on(line, ROLL_FROM_M) + Vector3.UP * (Tuning.RADIUS + 0.05), -inward * ROLL_MPS)
	var least := INF
	var past := INF
	var in_m := ROLL_FROM_M
	var planted := -_planted(sheet)
	for tick in int(ROLL_S * hz):
		await physics_frame
		var ball := _player.shown_position()
		in_m = (ball - line[0]).dot(inward)
		if in_m < planted:
			break
		var over := ball.y - Tuning.RADIUS - _on(line, in_m).y
		if in_m >= 0.0:
			least = minf(least, over)
		else:
			past = minf(past, over)
	t.check("%s: a slow ball rolls out on the cloth up to the edge at %d Hz" % [sheet.name, hz], in_m < 0.0 and least > -SINKS_M,
		"%.2f m over the cloth at the least, came to %.1f m" % [least, in_m])
	t.check("%s: planted, cloth that runs on is caught at %d Hz" % [sheet.name, hz], past < -SINKS_M, "%.2f m" % past)
