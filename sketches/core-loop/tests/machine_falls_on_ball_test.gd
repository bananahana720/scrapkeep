extends SceneTree
# guards: src/combat/enemy.gd _sweep _come_onto_ball
# smoke: solo fixed-fps=60 timeout=300s

# A machine that comes down on the ball gives way: the ball is never pressed through the ground and takes no speed
# from the body, in the corner of ground and rock in the Dam and on open ground, resting and rolling.

# A few cases in each place; --full plays every body, height and side. With --plant-solid no body gives way.
# PLANT --plant-solid

const FastSolids := preload("res://src/movement/fast_solids.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const Roster := preload("res://src/combat/roster.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Trough := preload("res://src/world/trough.gd")
const ExceptionHold := preload("res://src/movement/exception_hold.gd")
const T := preload("res://tests/support/t.gd")

const CORNER := Vector3(198.65, 60.6, 283.16)
# Kind, affix, whether it leads a pack.
const BODIES := [["chaser", "", false], ["chaser", "", true], ["chaser", "plated", false], ["hooker", "", false],
	["plated_brute", "", false], ["plated_brute", "", true], ["ballast_heavy", "", false], ["mag_trapper", "", false],
	["drill_crew", "", false]]
const FEW := [["chaser", "", true], ["plated_brute", "", false], ["ballast_heavy", "", false]]
const DROPS := [0.6, 3.0]
const SIDES := [Vector2(0.0, 0.0), Vector2(0.6, 0.0), Vector2(-0.6, -0.6), Vector2(0.0, 1.3)]
const SPEEDS := [0.0, 5.0]
const RAY_M := 50.0
const STRAY_M := 0.3
const BRIDGE := Vector3(130.0, 0.0, 260.0)
const CANAL := Vector2(128.0, -222.0)
const SHOULDER_DROP := 9.0
const WALL_AT := Vector3(30.0, 0.0, 0.0)
const SLACK := 0.5
# What a body that lands beside a ball may nudge it.
const NUDGE_MPS := 0.9

var _t := T.new(_suite())
var _game
var _each_case := false
var rates := [60, 90, 120]
var places := ["corner", "open", "deck", "trough", "wall"]
var speeds := SPEEDS
var bodies := FEW
var drops := [3.0]
var sides := SIDES.slice(0, 2)
var watch_s := 0.8
var _trace := false
var _trough_spot := Vector3.ZERO


class Solid extends ExceptionHold:
	func clear_of(_body: PhysicsBody3D) -> bool:
		return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			rates = [int(word.trim_prefix("--hz="))]
		elif word.begins_with("--place="):
			places = [word.trim_prefix("--place=")]
		elif word.begins_with("--speed="):
			speeds = [float(word.trim_prefix("--speed="))]
		elif word == "--full":
			bodies = BODIES
			drops = DROPS
			sides = SIDES
		elif word.begins_with("--body="):
			bodies = [BODIES[int(word.trim_prefix("--body="))]]
		elif word == "--all-kinds":
			bodies = Roster.ROWS.keys().filter(PackMuster.governs).map(func(kind): return [kind, "", false])
		elif word.begins_with("--kinds="):
			bodies = Array(word.trim_prefix("--kinds=").split(",")).map(func(kind): return [kind, "", false])
		elif word == "--trace":
			_trace = true
		elif word.begins_with("--watch="):
			watch_s = float(word.trim_prefix("--watch="))
		elif word == "--each-case":
			_each_case = true
	await _boot()
	await _all()
	quit(_t.verdict())


func _suite() -> String:
	return "machine_falls_on_ball_test"


func _all() -> void:
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for place in places:
			for speed in speeds:
				await _bodies(place, speed, hz)
		await _shoulder(hz)


# A long fall onto the shoulder of a ball that has gathered ram speed on the slope of the canal by then.
func _shoulder(hz: int) -> void:
	var usual := [bodies, drops, sides]
	bodies = [["plated_brute", "", false]]
	drops = [SHOULDER_DROP]
	sides = [Vector2(0.6, 0.0), Vector2(-0.6, -0.6), Vector2(1.4, 1.0)]
	for speed in [5.0, 14.0]:
		await _bodies("canal", speed, hz)
	bodies = usual[0]
	drops = usual[1]
	sides = usual[2]


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	if T.plant_active("--plant-solid"):
		_game.player.exceptions = Solid.new(_game.player.body(), Tuning.RADIUS)
		for child in _game.player.get_children():
			if child is FastSolids:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 5:
		await physics_frame
	await _build_places()


func _spot(place: String) -> Vector3:
	var terrain = _game.ctx.terrain
	match place:
		"corner":
			return CORNER
		"canal":
			return terrain.drop_point(CANAL.x, CANAL.y, Tuning.RADIUS + 0.02)
		"deck":
			return _top(Vector3(BRIDGE.x, terrain.height(BRIDGE.x, BRIDGE.z) + 20.0, BRIDGE.z)) + Vector3.UP * (Tuning.RADIUS + 0.02)
		"trough":
			return _trough_spot + Vector3.UP * (Tuning.RADIUS + 0.02)
	var spawn: Vector3 = terrain.spawn_point(1)
	var at: Vector3 = spawn + (WALL_AT if place == "wall" else Vector3.ZERO)
	return terrain.drop_point(at.x, at.z, Tuning.RADIUS + 0.02)


# The first solid world face under a point.
func _top(from: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * RAY_M, 1)
	var hit: Dictionary = root.world_3d.direct_space_state.intersect_ray(ray)
	return hit.position if not hit.is_empty() else from + Vector3.DOWN * RAY_M


# How far the ball's middle is under the face it lay on.
func _depth(place: String, at: Vector3, from: Vector3) -> float:
	if place in ["deck", "trough"]:
		return _top(Vector3(at.x, from.y + 1.0, at.z)).y - at.y
	return _game.ctx.terrain.height(at.x, at.z) - at.y


# A steep wall on open ground, and a straight length of the Flume's own trough hung high in the air.
func _build_places() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 40.0, RAY_M)
	_solid(box, Transform3D(Basis.IDENTITY, _spot("wall") + Vector3.LEFT * (Tuning.RADIUS + 1.0)))
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))
	var trough := Trough.from_row(Trough.row_in(park, "trough_big"))
	var half := trough.line.total * 0.5
	var tangent: Vector3 = trough.line.tangent(half)
	var hung := Transform3D(Basis(Vector3.UP, -atan2(tangent.x, tangent.z)), Vector3.ZERO)
	hung.origin = _spot("open") + Vector3.UP * 80.0 - hung.basis * trough.line.at(half)
	var shell := ConcavePolygonShape3D.new()
	shell.backface_collision = true
	shell.set_faces(trough.piece(half - 40.0, half + 40.0).faces)
	_solid(shell, hung)
	await physics_frame
	await physics_frame
	_trough_spot = _top(_spot("open") + Vector3.UP * 85.0)


func _solid(shape: Shape3D, at: Transform3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	root.add_child(body)
	body.global_transform = at
	return body


func _bodies(place: String, speed: float, hz: int) -> void:
	var spot := _spot(place)
	# Up the slope of the corner and of the bridge: down it, the ball is soon fast enough to ram.
	if place in ["corner", "deck"]:
		speed = 0.0 - speed
	# What the ground alone does to the ball.
	var alone := await _case([], place, spot, speed, drops[-1], Vector2.ZERO, hz)
	print("RATE %d asked, a step is %.5f s" % [hz, _game.player.get_physics_process_delta_time()])
	for body in bodies:
		var under := 0
		var cases := 0
		var push := 0.0
		var off := 0.0
		var held := 0.0
		for drop in drops:
			for side in sides:
				var got := await _case(body, place, spot, speed, drop, side, hz)
				var strays := 0.0
				var gains := 0.0
				for i in mini(got.path.size(), alone.path.size()):
					strays = maxf(strays, got.path[i].distance_to(alone.path[i]))
					gains = maxf(gains, (got.going[i] - alone.going[i]).length())
				cases += 1
				under += int(got.deepest > 0.0)
				push = maxf(push, gains)
				off = maxf(off, strays)
				held = maxf(held, got.held)
				if _each_case:
					print("CASE %d %s %.0f m/s %s drop=%.1f side=%s deepest=%.2f push=%.2f stray=%.2f held=%.2f" % [hz, place, speed, body, drop, side, got.deepest, gains, strays, got.held])
				if got.back != "":
					print("BACK %d %s %.0f m/s %s drop=%.1f side=%s %s" % [hz, place, speed, body, drop, side, got.back])
		var label := "%d Hz, %s, ball at %.0f m/s, %s: " % [hz, place, speed, " ".join(body.map(str))]
		_t.check(label + "never under the ground", under == 0, "under in %d of %d" % [under, cases])
		_t.check(label + "the ball goes on as if it were alone", push <= NUDGE_MPS and off <= STRAY_M, "%.2f m/s and %.2f m off" % [push, off])
		_t.check(label + "off the ball again within a second", held < 1.0, "%.2f s" % held)


func _case(body: Array, place: String, spot: Vector3, speed: float, drop: float, side: Vector2, hz: int) -> Dictionary:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_game.player.reset_to(spot)
	await physics_frame
	await physics_frame
	var enemy: Node3D = null
	if not body.is_empty():
		var rank: Dictionary = PackMuster.ranks([body[0]])[0] if body[2] else PackMuster.recruit(body[0])
		enemy = _game.ctx.spawner.muster(rank, spot + Vector3(0.0, 30.0, 0.0), body[1])
		enemy.hp = 100000.0
		var ahead := speed * sqrt(2.0 * drop / Enemy.GRAVITY)
		enemy.global_position = spot + Vector3(side.x, Tuning.RADIUS + enemy.half_height + drop, side.y + ahead)
		enemy.velocity = Vector3.ZERO
		enemy.knockdown(2.0, Vector3.UP, 0.01)
	_game.player.reset_to(spot, Vector3(0.0, 0.0, speed))
	var deepest := -INF
	var held := 0
	var path := PackedVector3Array()
	var going := PackedVector3Array()
	var hull: float = _game.run.hp
	for i in int((watch_s + drop * 0.1) * hz):
		await physics_frame
		var at: Vector3 = _game.player.ball_position()
		deepest = maxf(deepest, _depth(place, at, spot))
		path.append(at)
		going.append(_game.player.state.velocity)
		held += int(enemy != null and _game.player.exceptions.holding(enemy))
		if _trace and enemy != null:
			print("  %d ball %s going %s machine %s falls %s held %s touches %s" % [i, at - spot, going[-1], enemy.global_position - spot, enemy.velocity, _game.player.exceptions.holding(enemy), _game.player.touches(enemy)])
	return {"deepest": deepest, "path": path, "going": going, "held": float(held) / hz,
		"back": _way_back(path, going, place, spot, hull, hz) if deepest > 0.0 else ""}


# From the first step under the ground to the first one above it again.
func _way_back(path: PackedVector3Array, going: PackedVector3Array, place: String, spot: Vector3, hull: float, hz: int) -> String:
	var went := -1
	for i in path.size():
		var deep := _depth(place, path[i], spot) > 0.0
		if went < 0 and deep:
			went = i
		elif went >= 0 and not deep:
			return "back after %.2f s, %.1f m beside the spot, %.1f m/s, hull lost %.1f" % [float(i - went) / hz,
				Vector2(path[i].x - path[went].x, path[i].z - path[went].z).length(), going[i].length(), hull - _game.run.hp]
	return "not back in %.2f s" % (float(path.size() - went) / hz)
