extends SceneTree
# smoke: timeout=300s
# PLANT --plant-shelf -> [no ball rests on a front, hangs under it or slips behind it]

# Nothing before the rock under the Crown's edges holds a ball: not the cloth, not the boards, not the iron hoops. Real
# balls roll over each edge, fly against its face at every depth and come up from the net under it, all along its width, with
# the stick let go and held toward the rock, at 60, 90 and 120 Hz. Each has to come off and fall on past it.
# What is drawn is solid: a ray at the drawn face from outside meets the body there.

const DeckFronts := preload("res://src/presentation/deck_fronts.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const Terrain := preload("res://src/world/terrain.gd")
const T := preload("res://tests/support/t.gd")

const FRONTS := {"yard_apron": "cloth", "drum_apron": "planks", "crown_bowl_rim": "hoops"}
const RATES := [60, 90, 120]
# Metres along the edge: the lane, half way, the long corners and the last ball that still meets the wall.
const ALONG := [0.0, 24.0, -47.0, 62.0, -86.0, 89.0]
const DEPTHS := [2.0, 6.0, 11.0, 18.0, 27.0]
const HITS := [8.0, 35.0]
# Metres out from the edge a ball comes up at, and how fast.
const UNDER := [1.5, 4.0, 7.0, 9.5]
const UP_MPS := 34.0
const UP_FROM_M := 45.0
const ROLLS := [1.5, 9.0]
const DONE_BELOW_M := 50.0
const LIMIT_S := 14.0
# A ball this slow for so long lies somewhere. One at the top of its way is slow for a moment only.
const STILL_MPS := 0.8
const STILL_S := 0.6
# The ground ends in steps, up to three metres in from a round edge.
const BEHIND_M := 3.2
const DRAWN_OFF_M := 0.3

class Park:
	var DEFS := [{"map": "park_crown", "stage": 1, "world": 3}]


var _t := T.new("crown_fronts_test")
var _world: Node3D
var _balls: Array[PlayerBall] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	physics_interpolation = false
	var land = Terrain.new(Park.new())
	_world = Node3D.new()
	root.add_child(_world)
	_world.add_child(Camera3D.new())
	land.build(_world)
	land.use(1)
	while not land.is_ready(1) or not land.rows_ready(1):
		await physics_frame
	land.finish_scatter(1)
	var park: Dictionary = land.maps[0].park
	var rows: Array = park["park_rows"].filter(func(row: Dictionary) -> bool: return row.has("front"))
	var kinds := {}
	for row: Dictionary in rows:
		kinds[row["id"]] = DeckFronts.kind(row)
	_t.eq("one front of its own for each throw", kinds, FRONTS)
	DeckFronts.stand(_world, park, land.ground_callable(1))
	var drawn := DeckFronts.draw(_world, park)
	await physics_frame
	await physics_frame
	for row: Dictionary in rows:
		_solid(drawn, row)
		if "--plant-shelf" in OS.get_cmdline_user_args():
			_shelf(row)
	await physics_frame
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for row: Dictionary in rows:
			await _fly(row, hz, land.spawn_point(1))
	quit(_t.verdict())


func _fly(row: Dictionary, hz: int, spawn: Vector3) -> void:
	var trials := []
	for u: float in ALONG:
		for held: bool in [false, true]:
			for mps: float in ROLLS:
				trials.append(_start(row, "rolls over %.0f" % mps, u, -4.0, -1.4 - (4.0 * float(row.get("catch", {}).get("foot_slope", 0.0))), mps, 0.0, held))
			for deep: float in DEPTHS:
				for mps: float in HITS:
					trials.append(_start(row, "flies in %.0f m down at %.0f" % [deep, mps], u, 16.0, deep, -mps, 0.0, held))
			for out: float in UNDER:
				trials.append(_start(row, "comes up %.1f m out" % out, u, out, UP_FROM_M, 0.0, UP_MPS, held))
	while _balls.size() < trials.size():
		var ball := PlayerBall.new()
		var events := GameEvents.new()
		_world.add_child(events)
		_world.add_child(ball)
		ball.source = Intent.Scripted.new()
		ball.setup(Tuning.new(), events, spawn)
		ball.set_process(false)
		_balls.append(ball)
	for i in _balls.size():
		_balls[i].set_frozen(i >= trials.size())
		if i < trials.size():
			var trial: Dictionary = trials[i]
			_balls[i].reset_to(trial["from"], trial["v"])
			_balls[i].source.hold = {"move": Vector2(0.0, 1.0)} if trial["held"] else {}
			_balls[i].drive_basis = Basis.looking_at(-trial["out"])
	var bad := []
	var left := trials.size()
	for tick in int(LIMIT_S * hz):
		await physics_frame
		for i in trials.size():
			var trial: Dictionary = trials[i]
			if trial.has("end"):
				continue
			var p: Vector3 = _balls[i].shown_position()
			var out := _out_m(row, p)
			trial["still"] = trial["still"] + 1 if _balls[i].state.velocity.length() < STILL_MPS else 0
			var down: float = _top(row) - p.y
			if down > DONE_BELOW_M:
				trial["end"] = "past"
			elif down < 0.0 and out < -6.0:
				trial["end"] = "deck"
			elif down > 3.0 and out < -BEHIND_M:
				trial["end"] = "behind"
			elif trial["still"] > STILL_S * hz:
				trial["end"] = "lies"
			else:
				continue
			left -= 1
			_balls[i].set_frozen(true)
			if trial["end"] in ["behind", "lies"]:
				bad.append("%s: %s, u %.0f, held %s at %s" % [trial["end"], trial["what"], trial["u"], trial["held"], p])
		if left == 0:
			break
	for i in trials.size():
		if not trials[i].has("end"):
			bad.append("still there: %s, u %.0f, held %s at %s" % [trials[i]["what"], trials[i]["u"], trials[i]["held"], _balls[i].shown_position()])
	print("FRONT %s %d Hz: %d balls, %d past it, %d up on the deck, %d held" % [row["id"], hz, trials.size(),
		trials.filter(func(r): return r.get("end") == "past").size(), trials.filter(func(r): return r.get("end") == "deck").size(), bad.size()])
	_t.check("%s, %d Hz: no ball rests on a front, hangs under it or slips behind it" % [row["id"], hz], bad.is_empty(), "%d: %s" % [bad.size(), "; ".join(bad.slice(0, 6))])


# `out` metres before the edge and `deep` under it, going out at `mps` and up at `up`.
func _start(row: Dictionary, what: String, u: float, out: float, deep: float, mps: float, up: float, held: bool) -> Dictionary:
	var f := ParkStamps.frame(row)
	var way: Vector2 = -f["along"]
	var edge: Vector2 = f["at"] - f["along"] * f["length"] * 0.5 + f["across"] * u
	if row["stamp"] == "butte":
		var radius: float = f["width"] * 0.5
		way = Vector2.UP.rotated(u / radius)
		edge = f["at"] + way * radius
	var at := edge + way * out
	var way3 := Vector3(way.x, 0.0, way.y)
	return {"what": what, "u": u, "held": held, "out": way3, "from": Vector3(at.x, _top(row) - deep, at.y), "v": way3 * mps + Vector3.UP * up, "still": 0}


func _top(row: Dictionary) -> float:
	return float(row["size"][1]) - float(row.get("catch", {}).get("drop", 0.0))


func _out_m(row: Dictionary, p: Vector3) -> float:
	var f := ParkStamps.frame(row)
	var at: Vector2 = Vector2(p.x, p.z) - f["at"]
	if row["stamp"] == "butte":
		return at.length() - f["width"] * 0.5
	# Past the end of a deck there is no rock to be behind.
	return -at.dot(f["along"]) - f["length"] * 0.5 if absf(at.dot(f["across"])) < f["width"] * 0.5 else 0.0


# A place to rest under each edge, all along it.
func _shelf(row: Dictionary) -> void:
	for u: float in ALONG:
		var seat := _start(row, "", u, 9.0, 20.0, 0.0, 0.0, false)
		var body := StaticBody3D.new()
		var part := CollisionShape3D.new()
		part.shape = BoxShape3D.new()
		part.shape.size = Vector3(14.0, 1.0, 14.0)
		body.add_child(part)
		body.position = seat["from"]
		_world.add_child(body)


# Every triangle of the drawn face, felt from half a metre before it.
func _solid(drawn: Node3D, row: Dictionary) -> void:
	var view := drawn.get_node("Front_%s" % row["id"]) as MeshInstance3D
	var points: PackedVector3Array = view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var order = view.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var corners: Array = Array(order) if order != null else range(points.size())
	var space := _world.get_world_3d().direct_space_state
	var bare := 0
	for i in range(0, corners.size(), 3):
		var a := points[corners[i]]
		var b := points[corners[i + 1]]
		var c := points[corners[i + 2]]
		var middle := (a + b + c) / 3.0
		var out := (a - c).cross(a - b).normalized()
		var ray := PhysicsRayQueryParameters3D.create(middle + out * 0.5, middle - out * DRAWN_OFF_M)
		bare += int(space.intersect_ray(ray).is_empty())
	_t.check("%s: what is drawn is solid" % row["id"], corners.size() > 0 and bare == 0, "%d of %d faces have nothing behind them" % [bare, corners.size() / 3])
