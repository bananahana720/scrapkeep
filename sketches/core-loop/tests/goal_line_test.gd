# smoke: solo fixed-fps=60 timeout=360s
# guards: src/core/park_first.gd leading _follow _take _let_go _cost
# guards: src/world/park_lead.gd leading offers _pass_stops _behind_rock
# guards: src/core/flow.gd goal_stop
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const T := preload("res://tests/support/t.gd")

# The goal lamp's first place lies on a way one can roll: between the start of a park and that place no wall of rock
# stands across the straight line. The first place is the layout's first goal stop, or the Warden where it has none.
# It sees walls, not drops: a place hidden behind an edge counts as free.
# It finds walls, not drops: a place hidden behind an edge the ball rolls over counts as free, and so it does not say
# that the lamp is in sight from the start.
#
# Then a ball rolls down each park's own road to the Warden and touches nothing. Wherever the lamp moves to while it shows
# the park, the new place is near, on the way to the Warden, before the ball and no long way round. No rock stands before
# the first one. What the ball has passed for good is let go of. `--seed=N` rides another draw in all six parks.
#
# It is told over four files: two draws of three parks each. This one holds the ground alone as well.
#
# PLANT --plant-no-first-stop -> [park_sinkhole: nothing stands between the start and the first lamp]
# PLANT --plant-no-road-stop -> [park_pit 11: every place the lamp shows is near]
# PLANT --plant-no-road-stop -> [park_pit 11: no rock stands before the first place the lamp shows]
# PLANT --plant-holds-on -> [park_dam 11: what the ball has passed is let go of]

const Shares := preload("res://tests/support/shares.gd")
# What each file rides: which draw, and the how-many-eth of the parks that show themselves first.
const SHARES := {
	"goal_line_test": ["11 1", "11 2", "11 3"],
	"goal_line_far_test": ["11 4", "11 5", "11 6"],
	"goal_line_draw_test": ["5 1", "5 2", "5 3"],
	"goal_line_far_draw_test": ["5 4", "5 5", "5 6"],
}
const STEP_M := 1.0
# Ground that climbs this much over FACE_M is a face the ball does not roll up.
const FACE_RISE := 3.0
const FACE_M := 3
# A face counts as a wall only if its top stands above the ground the ball has come over: the far edge of a gap one
# flies across is as low as the edge one left.
const BEHIND_M := 120
const TOP_M := 12
const SEEDS := [11, 5]
const PARKS_RIDDEN := 6
# The Islands' decks lie farther apart than this, and their row says how far.
const NEAR_M := 400.0
const RIDE_MPS := 28.0
const LOOK_M := 15.0
# A ball that rolls on lets go 60 m of road and two seconds past a place, 4.2 s at this speed. The rest is for bends.
const BEHIND_S := 5.0
# How much longer than the straight line the road to a place may be.
const ROUND_SHARE := 1.6
const ROUND_M := 20.0
# The lamp follows a guard on its feet. Only a farther jump is a new place.
const JUMP_M := 10.0

var _t := T.new(Shares.suite(self))
var _game


func _initialize() -> void:
	if not _t.refused:
		_go.call_deferred()


func _go() -> void:
	if Shares.suite(self) == "goal_line_test":
		var all := []
		for run_seed: int in SEEDS:
			for park in PARKS_RIDDEN:
				all.append("%d %d" % [run_seed, park + 1])
		Shares.check_whole(_t, SHARES, all)
		_rule()
		_first_places()
	await _rides()
	_game.queue_free()
	quit(_t.verdict())


func _first_places() -> void:
	for row: Dictionary in ParkDefs.PARKS:
		var id: String = row["map"]
		var layout := "res://src/world/park/%s.json" % id
		if not FileAccess.file_exists(ParkTerrain.bake_dir(id) + "/ground.bin") or not FileAccess.file_exists(layout):
			_t.skip("%s: nothing stands between the start and the first lamp" % id, "no baked ground")
			continue
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(layout))
		var stops: Array = park["landmark"].get("goal_stops", []).duplicate()
		if "--plant-no-first-stop" in OS.get_cmdline_user_args():
			stops.pop_front()
		var to: Array = park["landmark"]["at"] if stops.is_empty() else stops[0]["at"]
		var from: Array = park["spawn"]["at"]
		var wall := _wall(_heights(id, Vector2(from[0], from[1]), Vector2(to[0], to[1])))
		_t.check("%s: nothing stands between the start and the first lamp" % id, wall < 0, "lamp at %s, rock after %d m" % [str(to), wall])


func _rides() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var mine: Array = SHARES[Shares.suite(self)]
	var seeds := SEEDS.duplicate()
	var every := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seeds = [int(arg.trim_prefix("--seed="))]
			every = true
	var ridden := 0
	for stage in range(1, ParkDefs.COUNT + 1):
		var id := String(ParkDefs.of(stage).get("map", ""))
		if LockRows.park_first(id).is_empty():
			continue
		ridden += 1
		for run_seed in seeds:
			if every or "%d %d" % [run_seed, ridden] in mine:
				await _ride(stage, id, run_seed)
	_t.eq("six parks show themselves first", ridden, PARKS_RIDDEN)


func _ride(stage: int, id: String, run_seed: int) -> void:
	var tag := "%s %d: " % [id, run_seed]
	_game.run.run_seed_override = run_seed
	_game.run.run_seed = run_seed
	_game.run.pocket_draw_cache = {}
	_game.ctx.rng.seed = run_seed
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	var lead = _game.world.park_lead
	var row := LockRows.park_first(id)
	if T.plant_active("--plant-no-road-stop"):
		row.erase("stops")
	if T.plant_active("--plant-looks-back"):
		row.merge({"ahead_m": -INF, "aside_m": INF, "roll_mps": INF, "take_m": INF, "leave_m": INF, "passes": 9, "most": 9}, true)
	if T.plant_active("--plant-holds-on"):
		row.merge({"pass_m": INF, "on_m": INF}, true)
	lead.begin(id, row)
	var start: Vector3 = _game.player.shown_position()
	for i in 60:
		_game.player.reset_to(start)
		await physics_frame
	var near := maxf(NEAR_M, LockRows.park_first(id).take_m)
	var graph = _game.world.activities.shared_graph(_game.world.activities.graph_path(id))
	var road := _road(graph)
	var at := start
	var heading := (road.sample_baked(LOOK_M) - start).slide(Vector3.UP).normalized()
	var faults := {"far": [], "back": [], "behind": [], "round": []}
	var rock := -1
	var shown := []
	var lamp := Vector3.INF
	var behind_s := 0.0
	var worst_s := 0.0
	var gone := 0.0
	# Over open sky no road begins. There the road is measured from where the ball left it.
	var road_at := start
	while gone < road.get_baked_length() - LOOK_M:
		var here: Vector3 = _game.flow.goal_stop() if not lead.leading().is_empty() else Vector3.INF
		if is_finite(_left(graph, at)):
			road_at = at
		if here.is_finite():
			var way := (here - at).slide(Vector3.UP)
			if here.distance_to(lamp) > JUMP_M:
				var road_m: float = graph.path_m(_flat(road_at), _flat(here))
				var text := "%s at %s from %s, %.0f m, by road %.0f m" % [lead.leading().kind, here.round(), at.round(), way.length(), road_m]
				if shown.is_empty():
					rock = _wall(_heights(id, _flat(at), _flat(here)))
				shown.append(text)
				if way.length() > near:
					faults.far.append(text)
				if _left(graph, here) >= _left(graph, road_at):
					faults.back.append(text)
				if way.dot(heading) < 0.0:
					faults.behind.append(text)
				# A guard may stand on a ledge no road leads to: it comes down to the ball.
				if lead.leading().kind != "guard" and road_m > _flat(road_at).distance_to(_flat(here)) * ROUND_SHARE + ROUND_M:
					faults.round.append(text)
			behind_s = behind_s + 1.0 / Engine.physics_ticks_per_second if way.dot(heading) < 0.0 else 0.0
			worst_s = maxf(worst_s, behind_s)
		elif not shown.is_empty():
			break
		lamp = here
		gone += RIDE_MPS / Engine.physics_ticks_per_second
		at = road.sample_baked(gone)
		# Between its points the road is a straight line, which may cut below the ground. There the ball would be lost and
		# carried back to the start.
		at.y = maxf(at.y, _game.ctx.terrain.floor_height(at.x, at.z))
		heading = (road.sample_baked(gone + LOOK_M) - at).slide(Vector3.UP).normalized()
		_game.player.reset_to(at + Vector3.UP * 2.0, heading * RIDE_MPS)
		_game.run.hp = _game.run.max_hp
		await physics_frame
	print(tag, shown)
	_t.check(tag + "the lamp shows the park before the Warden", not shown.is_empty())
	_t.eq(tag + "every place the lamp shows is near", faults.far, [])
	_t.eq(tag + "every place the lamp shows is on the way to the Warden", faults.back, [])
	_t.eq(tag + "every place the lamp shows lies before the ball", faults.behind, [])
	_t.eq(tag + "no place the lamp shows is a long way round", faults.round, [])
	_t.check(tag + "no rock stands before the first place the lamp shows", rock < 0, "rock after %d m" % rock)
	_t.check(tag + "what the ball has passed is let go of", worst_s <= BEHIND_S, "%.1f s behind the ball" % worst_s)


# The park's own road from the arrival to the Warden.
func _road(graph) -> Curve3D:
	var before: PackedInt32Array = graph.search_prev(graph.spawn_node).prev
	var nodes := PackedVector3Array()
	var node: int = graph.nearest(_flat(_game.flow.warden.global_position))
	while node >= 0 and node != graph.spawn_node:
		nodes.append(graph.position(node))
		node = before[node]
	nodes.reverse()
	var road := Curve3D.new()
	for i in range(0, nodes.size(), 12):
		road.add_point(nodes[i])
	return road


# By road to the Warden. INF where no road begins.
static func _left(graph: ParkGraph, at: Vector3) -> float:
	return graph.d_landmark(_flat(at))


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _rule() -> void:
	var flat := PackedFloat32Array()
	flat.resize(200)
	_t.eq("flat ground has no wall", _wall(flat), -1)
	var wall := flat.duplicate()
	var gap := flat.duplicate()
	for i in range(100, 200):
		wall[i] = 20.0
	for i in range(80, 120):
		gap[i] = -60.0
	_t.check("a rock face is a wall", _wall(wall) in range(95, 101), str(_wall(wall)))
	_t.eq("the far edge of a gap is none", _wall(gap), -1)


func _heights(id: String, from: Vector2, to: Vector2) -> PackedFloat32Array:
	var side := ParkTerrain.SIDE
	var file := FileAccess.open_compressed(ParkTerrain.bake_dir(id) + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var ground := file.get_buffer(side * side * 4).to_float32_array()
	var out := PackedFloat32Array()
	for k in int(from.distance_to(to) / STEP_M) + 1:
		var cell := (from.move_toward(to, k * STEP_M) + Vector2.ONE * ParkTerrain.HALF) / ParkTerrain.STEP
		var x := clampi(floori(cell.x), 0, side - 2)
		var z := clampi(floori(cell.y), 0, side - 2)
		var near := lerpf(ground[z * side + x], ground[z * side + x + 1], cell.x - x)
		var far := lerpf(ground[(z + 1) * side + x], ground[(z + 1) * side + x + 1], cell.x - x)
		out.append(lerpf(near, far, cell.y - z))
	return out


# Metres from the start to the first wall, -1 where there is none.
func _wall(line: PackedFloat32Array) -> int:
	for i in line.size() - FACE_M:
		if line[i + FACE_M] - line[i] <= FACE_RISE:
			continue
		var behind := -INF
		for k in range(maxi(0, i - BEHIND_M), i + 1):
			behind = maxf(behind, line[k])
		var top := -INF
		for k in range(i, mini(line.size(), i + TOP_M)):
			top = maxf(top, line[k])
		if top > behind + FACE_RISE:
			return i
	return -1
