extends SceneTree

# A robot that aims for the shots of a park's table (docs/DESIGN.md, "The park as a table"). It lines up RUN_UP_M before a
# mouth, on a side with a clear line, and drives through. It measures whether aiming pays; no test judges by it.
#   PLAN=empty  no machines: how well does it aim? (default)
#   PLAN=fight  machines only, no shot is meant
#   PLAN=gates  three shots, the third by the piece it holds, then the machines of the mode
# BANK=<worth>: with so much in the pot it leaves what it does and goes through the nearest made shot. 0 never does.
# FETCH=1: in the peak it goes for the piece at once. 0 fights on and gets it only by chance.
# More settings by environment: SEED, STAGE, ERR (degrees it aims wrong: 15 passes a mouth at its rim, 25 misses it), SECONDS, START_X and START_Z, TRACE=1.
# Without a start it begins on the road from the park's way in, START_M before the nearest shot. The first park keeps the place its earlier runs had.
# Start: godot --headless --fixed-fps 60 --script res://tools/table_robot.gd -- --table=park, with a save folder of its own.
# Its hull is filled up in every tick, so that all plans run as long; `hurt` is what the hits would have cost.
# HULL=1 leaves the hull as the hits make it: the game ends with it, and what the pot then holds is gone.
# SLIP=<share>: so often it takes a wrong line past a mouth (SLIP_DEG), as a good player does now and then.
# JUDGE=<worth>: it also banks a pot of so much while a big machine (BIG_ONES) is within THREAT_M.

const BotDriver := preload("res://tools/bot_driver.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Context := preload("res://src/core/context.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const ParkTable := preload("res://src/world/park_table.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const TableRules := preload("res://src/world/table_rules.gd")

const RUN_UP_M := 24.0
const SLIP_DEG := 22.0
const THREAT_M := 45.0
const BIG_ONES: Array[String] = ["rogue_crane", "rogue_skip", "rogue_tender", "ballast_heavy", "miniboss"]
const START_M := 130.0
const START_WIDE_M := 12.0
const STARTS := {1: Vector2(0.0, 262.0)}
const SIDES := 24
const RUN_S := 4.0
# A shot is given up after so long, or after so long without speed, and left alone for a while.
const TRY_S := 25.0
const JAM_S := 7.0
const LEAVE_S := 20.0
const FOE_SEEN_M := 60.0
# The Warden's fight ends the hordes: machines near it are left alone.
const WARDEN_M := 75.0
# A machine it neither gets nearer to nor wears down for so long is left alone for LEAVE_S, whatever the plan.
const HUNT_S := 7.0
const NEARER_M := 2.0
# A road a ball can not roll: a lift, or something steep in the way that the park's map does not know.
const RIDE_COST := 1e7
const STEEP_COST := 12.0
# A trough on stilts is no part of the park's map: inside one the ball rolls on with the fall and jumps out on the side it wants.
const TROUGH_WIDE_M := 8.5
const TROUGH_UNDER_M := 2.0
const TROUGH_OVER_M := 7.0
const LEAP_MPS := 11.0
# Which piece it wants, best first, and how many metres of detour one place in the list is worth.
const WANTS: Array[String] = ["punch_rivet", "vent_louvre", "ram_bumper", "hull_tile", "fin_plate", "splash_skirt",
	"range_sight", "cell_bracket", "rope_spool", "winch_drum", "ratchet_collar", "dunk_tank"]
const WANT_M := 25.0

var g: Game
var ctx: Context
var ball: PlayerBall
var camera: ChaseCamera
var driver: BotDriver
var src: Intent.Scripted
var table: ParkTable
var graph: ParkGraph
var rng := RandomNumberGenerator.new()
var plan := ""
var ready := false
var clock := 0.0
var middle := Vector3.ZERO

var target: ParkTable.Shot
var stand := Vector3.INF
var running := false
var tried_s := 0.0
var run_s := 0.0
var jam_s := 0.0
var slow_s := 0.0
var error := 0.0
var aims_to_close := ""
var left_until := {}
var bad_sides := {}
var fields := {}
# The troughs of the park, each as the points of its middle line.
var troughs: Array[PackedVector3Array] = []
var in_trough_s := 0.0
var leap_s := 0.0
var via := Vector3.INF
var looks := 0
var hunted := 0
var hunt_m := INF
var hunt_hp := INF
var hunts := false
var hunt_s := 0.0

var first_try := {}
var misses: Array[String] = []
var shots := 0
var chains: Array[int] = []
var phases: Array[String] = []
var beaten := 0
var foes_left := 0
var worth := 0.0
var paid := 0.0
# What machines thrown through shots paid at once, and the pay of shots that waited for a machine when it was seen last.
var threw := 0.0
var waited := 0.0
var hurt := 0.0
var hurt_by := {}
# Blows that hurt, all and while a chain ran, and what was in the pot then.
var blows := 0
var blows_in_chain := 0
var at_stake: Array[float] = []
# The most each pot held before it was paid, banked or lost, and the seconds in which a pot could be banked at all.
var tops: Array[float] = []
var top := 0.0
var bankable_s := 0.0
var least_hull := 1.0
# Machines beaten at each number of steps, from none to MOST, and the seconds from one shot to the next.
var beaten_at: Array[int] = [0, 0, 0, 0, 0, 0]
var steps_was := 0
var gaps: Array[String] = []
var shot_at := -1.0
# What was in the pot one tick ago: the table hears of a blow before the robot does.
var pot_was := 0.0
var least_bank := 0.0
var held := ""
var pieces: Array[String] = []
# When the piece of each peak was fetched, in seconds from its start, or -1 when it stayed there.
var fetched: Array[float] = []
var prize_since := -1.0
var fetches := false
var chosen := 0
var meant := false
var rolled_m := 0.0


static func setting(key: String, otherwise: String) -> String:
	var out := OS.get_environment(key)
	return out if out != "" else otherwise


func _initialize() -> void:
	plan = setting("PLAN", "empty")
	rng.seed = int(setting("SEED", "1"))
	least_bank = float(setting("BANK", "0"))
	fetches = setting("FETCH", "0") != "0"
	seed(rng.seed)
	SimClock.ticks = true
	Engine.physics_ticks_per_second = 60
	g = Game.new()
	g.test_mode = true
	g.table = "beyond"
	root.add_child(g)
	_enter.call_deferred()


func _enter() -> void:
	ctx = g.ctx
	ball = g.player
	camera = g.camera
	driver = BotDriver.new(g, "skipper", rng.seed)
	src = driver.source
	ball.source = src
	# In a test game the dice of the hordes are the same in every run. The park draws its own from these as it is entered.
	ctx.rng.seed = hash(["table_robot", rng.seed])
	var _a: Variant = ctx.flow.call(&"press_start")
	_a = ctx.flow.call(&"choose_class", int(setting("PILOT", "0")))
	_a = ctx.flow.call(&"enter_stage", int(setting("STAGE", "1")), Vector3.ZERO, true)
	ctx.calm = plan == "empty"
	for _i in 5:
		await physics_frame
	var world: Node = g.world
	for child: Node in world.get_children():
		if child is ParkTable:
			table = child
	if table == null:
		push_error("table_robot: this park is no table")
		quit(1)
		return
	for shot in table.shots():
		middle += shot.at / table.shots().size()
	var spawn := _read_roads()
	_start(int(setting("STAGE", "1")), spawn)
	var bus: GameEvents = ctx.events
	var _c := bus.table_shot.connect(_on_shot)
	_c = bus.table_chain_ended.connect(func(mult: int, pay: float) -> void:
		chains.append(mult)
		waited = table.rules.waits
		target = null
		paid += pay)
	_c = bus.table_phase.connect(_on_phase)
	_c = bus.enemy_killed.connect(func(_kind: String, _at: Vector3, value: int) -> void:
		beaten += 1
		beaten_at[steps_was] += 1
		waited = table.rules.waits
		worth += value)
	_c = bus.player_hit.connect(func(amount: float, source: String) -> void:
		hurt += amount
		hurt_by[source] = snappedf(float(hurt_by.get(source, 0.0)) + amount, 0.1)
		if setting("TRACE", "") != "":
			print("ROBOT hit %.0f by %s at %s, %.0f s" % [amount, source, ball.ball_position().round(), clock]))
	_c = bus.player_blow.connect(func(blow: Dictionary) -> void:
		var lost: float = blow.lost
		if lost > 0.0:
			blows += 1
			if table.rules.mult > 0:
				blows_in_chain += 1
				at_stake.append(snappedf(pot_was, 0.1)))
	ready = true


func height(x: float, z: float) -> float:
	return ctx.terrain.call(&"height", x, z)


# --- the road ---

# Puts the ball on its start, rolling towards the shots.
func _start(stage: int, spawn: Vector2) -> void:
	var at := Vector2(float(setting("START_X", "0")), float(setting("START_Z", "0")))
	var way := Vector3(0.0, 0.0, 14.0)
	if setting("START_Z", "") == "" and STARTS.has(stage):
		at = STARTS[stage]
	elif setting("START_Z", "") == "":
		var ends := PackedInt32Array()
		for shot in table.shots():
			var _e := ends.append(graph.nearest(shot.at))
		var field := graph.search(ends, true)
		var node := graph.nearest(Vector3(spawn.x, height(spawn.x, spawn.y), spawn.y))
		while field[node] > START_M:
			var next := _next(node, field)
			if next < 0:
				break
			node = next
		# A start to the left or right of it that is as near to the shots and on the same floor.
		var near: Array[int] = []
		for other in graph.disc_nodes(Vector2(graph.position(node).x, graph.position(node).z), START_WIDE_M):
			if absf(graph.position(other).y - graph.position(node).y) < 3.0 and field[other] < START_M * 1.2:
				near.append(other)
		if not near.is_empty():
			node = near[rng.randi_range(0, near.size() - 1)]
		var here := graph.position(node)
		var ahead := _next(node, field)
		if ahead >= 0:
			way = (graph.position(ahead) - here).slide(Vector3.UP).normalized() * 14.0
		ball.reset_to(here + Vector3.UP * 1.5, way)
		return
	at.x += rng.randf_range(-14.0, 14.0)
	ball.reset_to(Vector3(at.x, height(at.x, at.y) + 1.5, at.y), way)


func _next(node: int, field: PackedFloat32Array) -> int:
	var next := -1
	var best := INF
	for edge in range(graph.off[node], graph.off[node + 1]):
		var cost := field[graph.to[edge]] + graph.length[edge]
		if cost < best:
			best = cost
			next = graph.to[edge]
	return next


# Gives the park's way in.
func _read_roads() -> Vector2:
	var map: Object = ctx.terrain.call(&"map")
	var park: Dictionary = map.get(&"park")
	graph = ParkGraph.read("res://assets/park/%s/graph.bin" % park.map)
	for node in graph.node_count():
		var here := graph.position(node)
		for edge in range(graph.off[node], graph.off[node + 1]):
			if graph.ride[edge] >= 0:
				graph.length[edge] = RIDE_COST
			elif not clear_line(here, graph.position(graph.to[edge]), 1.1, [1.1], 0.6):
				graph.length[edge] *= STEEP_COST
	graph.reverse()
	for row: Dictionary in park.get("trough_rows", []):
		var line := PackedVector3Array()
		for point: Array in row.points:
			var _a := line.append(Vector3(point[0], point[1], point[2]))
		troughs.append(line)
	var spawn: Dictionary = park.spawn
	var at: Array = spawn.at
	return Vector2(at[0], at[-1])


# A ball is wide: the middle and both sides. Ground that rises less than `steep` can be rolled over.
func clear_line(from: Vector3, to: Vector3, wide := 0.9, highs: Array[float] = [0.9, 1.6], steep := INF) -> bool:
	var body := ball.body()
	var space := body.get_world_3d().direct_space_state
	var side := (to - from).cross(Vector3.UP).normalized() * wide
	for aside: Vector3 in [Vector3.ZERO, side, -side]:
		for high in highs:
			var up := aside + Vector3.UP * high
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + up, to + up, 1, [body.get_rid()]))
			if not hit.is_empty():
				var normal: Vector3 = hit.normal
				if normal.y < steep:
					return false
	return true


func in_sight(from: Vector3, to: Vector3) -> bool:
	return clear_line(from, to, 1.4, [0.3, 0.9, 1.6], 0.55)


static func flat_m(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# Walks the park's road from the place under the ball and gives the farthest point on it that is in sight.
func road(here: Vector3, key: String, to: Vector3, again := false) -> Vector3:
	if here.distance_to(to) < 18.0 and clear_line(here, to):
		return to
	if again or not fields.has(key):
		fields[key] = graph.search(PackedInt32Array([graph.nearest(to)]), true)
		via = Vector3.INF
	looks += 1
	if looks % 6 != 1 and via.is_finite():
		return via
	var field: PackedFloat32Array = fields[key]
	var node := graph.nearest(here)
	var least := INF
	# The nearest place may lead nowhere but onto a lift, or lie behind a wall.
	for near in graph.disc_nodes(Vector2(here.x, here.z), 9.0):
		var at := graph.position(near)
		var cost := field[near] + at.distance_to(here) * 1.5
		if field[near] >= RIDE_COST * 0.1 or absf(at.y - here.y) >= 5.0 or cost >= least:
			continue
		if not in_sight(here, at):
			cost += 60.0
		if cost < least:
			least = cost
			node = near
	via = graph.position(node)
	var gone := 0.0
	for step in 40:
		var next := _next(node, field)
		if next < 0:
			break
		gone += graph.position(node).distance_to(graph.position(next))
		if gone > 26.0:
			break
		node = next
		var at := graph.position(node)
		if step == 0 or gone < 9.0 or flat_m(here, via) < 6.0 or in_sight(here, at):
			via = at
	return via


# The way a trough runs under the ball, or zero outside of one.
func _trough_way(here: Vector3) -> Vector3:
	if here.y - height(here.x, here.z) < 2.0:
		return Vector3.ZERO
	for line in troughs:
		for i in line.size() - 1:
			var at := Geometry3D.get_closest_point_to_segment(here, line[i], line[i + 1])
			if flat_m(at, here) < TROUGH_WIDE_M and here.y > at.y - TROUGH_UNDER_M and here.y < at.y + TROUGH_OVER_M:
				return (line[i + 1] - line[i]).slide(Vector3.UP).normalized()
	return Vector3.ZERO


func _leave_trough(here: Vector3, way: Vector3, v: Vector3, delta: float) -> void:
	in_trough_s += delta
	var to := (target.at if target != null else middle) - here
	var side := way.cross(Vector3.UP)
	side *= 1.0 if side.dot(to) >= 0.0 else -1.0
	# Up the wall with the speed it has, and off its rim.
	leap_s = leap_s + delta if v.length() > LEAP_MPS or leap_s > 0.0 else 0.0
	if leap_s > 1.6:
		leap_s = 0.0
	var push := way + side * (1.4 if leap_s > 0.0 else 0.0)
	camera.yaw = lerp_angle(camera.yaw, atan2(-way.x, -way.z), minf(1.0, 8.0 * delta))
	_push(push, ball.state.grounded and v.length() < 20.0 and v.length() > 4.0 and v.normalized().dot(push.normalized()) > 0.6)
	if leap_s > 0.35 and ball.state.grounded:
		src.press["jump_pressed"] = true


# --- what it goes for ---

# The best place to start a run through a shot, as [metres it costs, place].
func _stand_for(shot: ParkTable.Shot, here: Vector3) -> Array:
	var least := INF
	var best := Vector3.INF
	for i in SIDES:
		if bad_sides.has("%s%d" % [shot.id, i]):
			continue
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / SIDES)
		var at := shot.at + out * RUN_UP_M
		at.y = height(at.x, at.z)
		if absf(at.y - shot.at.y) >= 4.0 or not clear_line(at, shot.at):
			continue
		var even := true
		for k in 4:
			var on := at.lerp(shot.at, k / 4.0)
			even = even and absf(height(on.x, on.z) - on.y) <= 2.5
		# A turn on the spot costs as much as some metres of road.
		var cost := at.distance_to(here) + 12.0 * (1.0 + out.dot((shot.at - here).normalized()))
		if even and cost < least:
			least = cost
			best = at
	return [least, best]


func _fetches() -> bool:
	return fetches and table.rules.prize != ""


func _note_prize() -> void:
	var waits := table.rules.prize != ""
	if waits and prize_since < 0.0:
		prize_since = clock
	elif not waits and prize_since >= 0.0:
		if table.rules.phase == TableRules.PEAK:
			pieces.append(held)
			chosen += int(meant)
		fetched.append(snappedf(clock - prize_since, 0.1) if table.rules.phase == TableRules.PEAK else -1.0)
		prize_since = -1.0


func _banks() -> bool:
	if _fetches():
		return false
	var judge := float(setting("JUDGE", "0"))
	if judge > 0.0 and table.rules.pot >= judge and table.rules.full_enough() and _threatened():
		return true
	return least_bank > 0.0 and table.rules.pot >= least_bank


func _threatened() -> bool:
	return get_nodes_in_group("enemy").any(func(foe: Node3D) -> bool:
		return foe.get(&"kind") in BIG_ONES and foe.global_position.distance_to(ball.ball_position()) < THREAT_M)


func _pick(here: Vector3) -> void:
	running = false
	tried_s = 0.0
	jam_s = 0.0
	var least := INF
	for shot in table.shots():
		var until: float = left_until.get(shot.id, 0.0)
		if (shot.id != table.rules.prize if _fetches() else table.rules.lit(shot.id) == _banks()) or until > clock:
			continue
		var found := _stand_for(shot, here)
		var cost: float = found[0]
		if plan == "gates" and table.rules.decides(shot.id):
			cost += WANT_M * WANTS.find(shot.piece)
		if cost < least:
			least = cost
			target = shot
			stand = found[1]
	aims_to_close = target.id if target != null and table.rules.decides(target.id) else ""
	var slip := float(setting("SLIP", "0"))
	# Drawn only when asked: another draw would change the games of older settings.
	var slips := slip > 0.0 and rng.randf() < slip
	error = deg_to_rad(SLIP_DEG if slips else float(setting("ERR", "0"))) * (1.0 if rng.randf() < 0.5 else -1.0)


func _give_up(why: String) -> void:
	if not first_try.has(target.id):
		first_try[target.id] = false
	misses.append("%s:%s@%.0f" % [target.id, why, clock])
	left_until[target.id] = clock + LEAVE_S
	var out := stand - target.at
	bad_sides["%s%d" % [target.id, posmod(roundi(atan2(-out.z, out.x) / TAU * SIDES), SIDES)]] = true
	target = null


func _foe(here: Vector3) -> Node3D:
	var warden: Node3D = ctx.flow.get(&"warden")
	var best: Node3D = null
	var least := INF
	for node: Node in get_nodes_in_group("enemy"):
		var foe := node as Node3D
		if foe == null or foe == warden or foe.is_queued_for_deletion() or not foe.is_inside_tree():
			continue
		if foe.has_method(&"is_dead") and foe.call(&"is_dead"):
			continue
		var until: float = left_until.get(foe.get_instance_id(), 0.0)
		if until > clock or warden != null and flat_m(foe.global_position, warden.global_position) < WARDEN_M:
			continue
		var far := foe.global_position.distance_to(here)
		if far < least:
			least = far
			best = foe
	return best


# --- every tick ---

func _physics_process(delta: float) -> bool:
	if not ready:
		return false
	clock += delta
	pot_was = table.rules.pot
	steps_was = table.rules.steps()
	bankable_s += delta if table.rules.full_enough() else 0.0
	if pot_was < top:
		tops.append(snappedf(top, 0.1))
		top = 0.0
	top = maxf(top, pot_was)
	ctx.calm = plan == "empty"
	if setting("HULL", "0") != "1":
		ctx.run.hp = ctx.run.max_hp
	least_hull = minf(least_hull, ctx.run.hp / ctx.run.max_hp)
	var here := ball.ball_position()
	var v := ball.planar_velocity()
	rolled_m += v.length() * delta
	var foe := _foe(here) if plan != "empty" else null
	_note_prize()
	if _fetches() and target != null and target.id != table.rules.prize or _banks() and target != null and table.rules.lit(target.id):
		target = null
	var trough := _trough_way(here)
	if trough != Vector3.ZERO and not running:
		_leave_trough(here, trough, v, delta)
	elif not _banks() and not _fetches() and (plan == "fight" or (plan == "gates" and table.rules.phase != TableRules.NONE and foe != null)):
		target = null
		# A chase that was broken off starts anew.
		hunted = hunted if hunts else 0
		hunts = true
		_chase(foe, here, v, delta)
	else:
		hunts = false
		if target == null:
			_pick(here)
		if target == null:
			_roll_to(road(here, "middle", middle), foe, v, delta, 13.0)
		else:
			_aim(foe, here, v, delta)
	if setting("TRACE", "") != "" and int(clock * 60.0) % 120 == 0:
		print("ROBOT %.0f s %s %.0f m/s to %s, %s" % [clock, here.round(), v.length(), target.id if target != null else "-", "trough" if trough != Vector3.ZERO else ("run" if running else "road")])
	var plays: bool = ctx.flow.call(&"in_stage")
	if clock < float(setting("SECONDS", "180")) and plays:
		return false
	_report()
	quit(0)
	return true


func _chase(foe: Node3D, here: Vector3, v: Vector3, delta: float) -> void:
	if foe != null:
		_hunt(foe, here, delta)
	var to := foe.global_position if foe != null else middle
	if to.distance_to(here) > 30.0:
		to = road(here, "foe", to, looks % 30 == 0)
	_roll_to(to, foe, v, delta, 6.0)


func _hunt(foe: Node3D, here: Vector3, delta: float) -> void:
	var far := foe.global_position.distance_to(here)
	var hp: float = foe.get(&"hp")
	hunt_s += delta
	if foe.get_instance_id() != hunted or far < hunt_m - NEARER_M or hp < hunt_hp:
		hunt_m = far if foe.get_instance_id() != hunted else minf(hunt_m, far)
		hunted = foe.get_instance_id()
		hunt_hp = hp
		hunt_s = 0.0
	elif hunt_s > HUNT_S:
		left_until[hunted] = clock + LEAVE_S
		hunted = 0
		foes_left += 1


func _aim(foe: Node3D, here: Vector3, v: Vector3, delta: float) -> void:
	tried_s += delta
	jam_s += delta if v.length() < 6.0 else 0.0
	var flat := (target.at - here).slide(Vector3.UP)
	if not running:
		# Already on a good line: no need to go to the stand first.
		var lined := flat.length() < 40.0 and flat.length() > 12.0 and v.length() > 10.0 \
			and v.normalized().dot(flat.normalized()) > 0.94 and absf(here.y - target.at.y) < 4.0 and clear_line(here, target.at)
		if here.distance_to(stand) < 7.0 or lined:
			running = true
			run_s = 0.0
	if running:
		_run(here, v, flat, delta)
	elif here.distance_to(stand) < 30.0 and v.length() > 15.0 and v.normalized().dot((target.at - stand).normalized()) < 0.8:
		# Comes to its stand no faster than it can turn there.
		_push(-v, false)
	else:
		_roll_to(road(here, "%s%s" % [target.id, stand.round()], stand), foe, v, delta, 13.0)
	if target != null and (tried_s > TRY_S or jam_s > JAM_S):
		_give_up("jam" if jam_s > JAM_S else "road")


func _run(here: Vector3, v: Vector3, flat: Vector3, delta: float) -> void:
	run_s += delta
	var line := target.at - stand
	var goal := target.at
	if error != 0.0:
		# A wrong line, held to its end: steering by a wrong angle would still arrive.
		goal += line.normalized().cross(Vector3.UP) * RUN_UP_M * tan(error)
		goal += (goal - stand).normalized() * 8.0
	var to := (goal - here).slide(Vector3.UP).normalized()
	var aside := v - to * v.dot(to)
	camera.yaw = lerp_angle(camera.yaw, atan2(-to.x, -to.z), minf(1.0, 8.0 * delta))
	_push(to * 14.0 - aside * 1.4, v.length() > 4.0 and v.length() < 26.0 and v.normalized().dot(to) > 0.9)
	var over := flat.length() < 3.0 or (error != 0.0 and here.distance_to(goal) < 4.0)
	if run_s > RUN_S:
		_give_up("late")
	elif over and v.length() < TableRules.FAST_MPS:
		_give_up("slow")


func _push(way: Vector3, boost: bool) -> void:
	var push := way.normalized()
	var yaw := camera.yaw_basis()
	src.hold = {"move": Vector2(push.dot(yaw.x), push.dot(-yaw.z)).normalized()}
	if boost:
		src.press["boost_pressed"] = true


# The bot driver rolls, looks and shoots. It goes round walls by itself.
func _roll_to(to: Vector3, foe: Node3D, v: Vector3, delta: float, boost_from: float) -> void:
	var here := ball.ball_position()
	src.hold = {}
	driver.act_toward(to, foe if foe != null and foe.global_position.distance_to(here) < FOE_SEEN_M else null, delta, null, false)
	var way := (to - here).slide(Vector3.UP)
	if v.length() > 5.0 and v.length() < 20.0 and way.length() > boost_from and v.normalized().dot(way.normalized()) > 0.93 and ball.state.grounded:
		src.press["boost_pressed"] = true
	# Held up by something low: over it, as a player would.
	slow_s = slow_s + delta if v.length() < 6.0 else 0.0
	if slow_s > 1.5 and ball.state.grounded:
		slow_s = -0.5
		src.press["jump_pressed"] = true


# --- what it counts ---

func _on_shot(id: String, _at: Vector3, _mult: int) -> void:
	shots += 1
	gaps.append("%s %.1f" % [id, clock - maxf(shot_at, 0.0)])
	shot_at = clock
	# Only what the ball makes waits for a machine.
	if table.rules.waits <= waited + 0.001:
		threw += table.rules.thrown_pay()
	waited = table.rules.waits
	if not first_try.has(id):
		first_try[id] = true
	target = null


func _on_phase(phase: String) -> void:
	phases.append("%s@%.0f" % [phase if phase != TableRules.NONE else "end", clock])
	if phase == TableRules.MODE:
		held = ""
		for shot in table.shots():
			if shot.id == table.rules.closed_by:
				held = shot.piece
		meant = aims_to_close == table.rules.closed_by


func _report() -> void:
	var long := chains.filter(func(mult: int) -> bool: return mult >= TableRules.MODE_SHOTS).size()
	print("ROBOT plan %s err %s seed %d: %.0f s, %.1f m/s, first try %d of %d, shots %d, chains %s (%d long), phases %s, misses %s, %.0f s in a trough" % [
		plan, setting("ERR", "0"), rng.seed, clock, rolled_m / clock, first_try.values().count(true), table.shots().size(), shots, chains, long, phases, misses, in_trough_s])
	var world: Node = g.world
	print("ROBOT dice %s, beaten %d, left %d, worth %.0f + %.1f from chains + %.1f still open + %.1f from throws, hurt %.0f, pieces %s, %d of them chosen, blows %d, %d in a chain with this in the pot: %s, pieces fetched after %s" % [world.get(&"_stage_seed"), beaten, foes_left, worth, paid, table.rules.pot, threw, hurt, pieces, chosen, blows, blows_in_chain, at_stake, fetched])
	print("ROBOT hull %s after %.0f s, at its least %.2f of %.0f" % ["gone" if ctx.run.hp <= 0.0 else "left", clock, least_hull, ctx.run.max_hp])
	print("ROBOT pots at their most %s, still %.1f, bankable for %.0f s, beaten at each number of steps %s, shots and the seconds before each %s, hurt by %s" % [tops, top, bankable_s, beaten_at, gaps, hurt_by])
