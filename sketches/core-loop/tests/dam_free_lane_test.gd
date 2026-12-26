# smoke: solo timeout=300s fixed-fps=90
extends SceneTree

# While the water stands before the Dam's Warden, the way from the ball to its foot and up the ramp is free: whoever
# waits for a turn waits beside it. Nine machines begin in a ring round the ball, some of them in the way. Only one that
# strikes may be there, one at a time, and it is gone soon after it is up again. That holds in
# every phase.
# A blow that would come down on the water, from its foot to the crest and to both its edges, is held back.
# A lobber never walks, so the director places none in the run-up, on the ramps or on the crest.
# The way is called free from the first lamp until the water has stopped, also when a ball that comes in fast or a
# jammed gate brings the water early. A ball between the water and the gates is sent back first: no way is kept for it.
# --hz=60, 90 or 120 runs one rate alone.
# Plants, each must turn this red: --plant-no-lane (the Warden's row does not ask for a free lane), --plant-late-call
# (the way is called free only once the water stands), --plant-behind (it is called free for a ball behind the water too),
# --plant-to-the-gate (the free way ends at the marked gate behind the crest, so the ramp is kept too narrow),
# --plant-no-post (the row lets a lobber stand anywhere), --plant-lingers (a chaser stays 2 s where it got up).

const HandsOff := preload("res://tests/support/hands_off.gd")
const Count := preload("res://src/combat/dam_count.gd")
const T := preload("res://tests/support/t.gd")
const FightRoom := preload("res://src/combat/fight_room.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

# From the middle of the way to the middle of a machine: the ball, half a machine and a hand's breadth.
const BESIDE_M := 3.5
const BEGINS_M := 26.0
# Machines in the way get this long to walk off.
const LEAVE_S := 2.5
const STANDS_S := 10.0
# One that has struck is off the way this soon after it can walk again, and all of them together lie there no longer.
const UP_S := 1.0
const LIES_S := 3.0
const LINGERS_S := 2.0

var _t := T.new("dam_free_lane_test")
var _yard := HandsOff.new()


class Placing extends "res://src/world/director.gd":
	# Where the lobbers of one draw land: a pack's `ahead` of the ball, or three that are asked for.
	func lobbers(ball: Vector2, ahead: Vector2, pack: bool, number: int) -> Array:
		arrivals.clear()
		_pack_seq = number
		if pack:
			_place_pack(ball + ahead * 34.0, ["lobber", "chaser", "chaser", "chaser"], ball)
		else:
			request_arrivals("lobber", 3, ball, ahead)
		return arrivals.filter(func(a): return KIND_NAMES[a.kind] == "lobber").map(func(a): return a.at)


# A machine that would strike right where it stands.
class Striker extends Node3D:
	var kind := "lobber"


# A Warden that names only its gate.
class ToTheGate:
	var gate: Vector3

	func where_now() -> Vector3:
		return gate

	func where_clears() -> bool:
		return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _yard.boot(self)
	await _posts()
	await _wide()
	for hz in [60, 90, 120]:
		if Array(OS.get_cmdline_user_args()).any(func(arg: String) -> bool: return arg.begins_with("--hz=")) \
				and not T.plant_active("--hz=%d" % hz):
			continue
		for phase in [1, 2]:
			await _stands(hz, phase)
		await _called(hz, "a ball that comes in fast", func(w):
			var foot: Vector3 = w.where_lane()
			_yard.game.player.reset_to(_yard.game.ctx.terrain.drop_point(foot.x, foot.z - BEGINS_M - 20.0, 1.05), Vector3.BACK * 28.0))
		# Held: a machine that knocks the ball past the water ends the word that the way is free, and rightly so.
		_yard.held = true
		await _called(hz, "a jammed gate", func(w):
			w.mount_driver.count.time = -3.0
			w.mount_driver.jam_gates(3.0))
		_yard.held = false
		await _behind(hz)
	_yard.game.free()
	quit(_t.verdict())


func _stands(hz: int, phase: int) -> void:
	var label := "%d Hz, phase %d" % [hz, phase]
	await _yard.begin(hz, true)
	var game = _yard.game
	var w = game.flow.warden
	var rule: Dictionary = w.spec.get("crowd", {})
	_t.eq("%s: and for the whole ramp: as long and as wide as the water" % label, rule.get("lane_on", []).map(func(m): return float(m)), [0.0, Count.RUN, Count.SPAN])
	game.world.director.near_warden(w.spec, 0.0, phase)
	rule = game.world.director.crowd
	_t.check("%s: the Dam's row asks for a free lane, one attacker and one big machine" % label,
		rule.get("lane", false) and rule.get("attackers", 0) == 1 and rule.get("large_max", 0) == 1, str(rule))
	if T.plant_active("--plant-no-lane"):
		game.world.director.crowd = rule.merged({"lane": false}, true)
	if T.plant_active("--plant-no-post"):
		game.world.director.crowd = rule.merged({"no_post": {}}, true)
	var count: Count = w.mount_driver.count
	count.time = Count.COUNT
	count.duration = LEAVE_S + STANDS_S + 1.0
	var foot: Vector3 = w.where_lane()
	var ball: Vector3 = game.ctx.terrain.drop_point(foot.x, foot.z - BEGINS_M, 1.05)
	game.player.reset_to(ball)
	await physics_frame
	for enemy in _yard.pack:
		_yard.put_off(enemy, HandsOff.ARRIVE_M)
	var lobber: Node3D = _yard.pack[HandsOff.PACK.find("lobber")]
	var post: Vector2 = game.world.director.post_for("lobber", _flat(lobber.global_position), _flat(ball), [] as Array[Vector2])
	_yard.put_at(lobber, Vector3(post.x, 0.0, post.y))
	var began := 0
	var worst := 0
	var blocked := 0
	var open := true
	# Seconds since each could walk again. One that has not struck yet has no business in the way.
	var up := {}
	var got_up_at := {}
	var wrong := {}
	var stretch := {}
	for tick in roundi((LEAVE_S + STANDS_S) * hz):
		game.player.reset_to(ball)
		await _yard.tick()
		open = open and w.where_open()
		var there: Array = _yard.pack.filter(func(enemy): return _in_the_way(enemy, ball, w.where_lane(), w.mount_driver.crest(w).z))
		for i in _yard.pack.size():
			var enemy = _yard.pack[i]
			if not is_instance_valid(enemy) or enemy.kind == "lobber":
				continue
			if not _yard.free_to_go(enemy):
				up[i] = 0.0
				got_up_at[i] = enemy.global_position
			elif up.has(i):
				up[i] += 1.0 / hz
				if T.plant_active("--plant-lingers") and enemy.kind == "chaser" and up[i] < LINGERS_S:
					_yard.put_at(enemy, got_up_at[i])
		if tick < LEAVE_S * hz:
			began = maxi(began, there.size())
			continue
		blocked += int(not there.is_empty())
		worst = maxi(worst, there.size())
		for i in _yard.pack.size():
			if not there.has(_yard.pack[i]):
				_tell(hz, stretch, i)
				continue
			var enemy = _yard.pack[i]
			if not stretch.has(i):
				stretch[i] = {"from": float(tick) / hz - LEAVE_S, "ticks": 0, "free": 0, "near": INF, "does": {}, "who": "%s %d" % [enemy.kind, i]}
			stretch[i].ticks += 1
			stretch[i].free += int(_yard.free_to_go(enemy))
			stretch[i].near = minf(stretch[i].near, _yard.metres_off(enemy))
			stretch[i].does[_yard.why(enemy.get_instance_id())] = true
			if up.get(i, INF) > UP_S:
				wrong[stretch[i].who] = "%.1f s up, %s, %.1f m from the ball" % [up.get(i, INF), _yard.why(enemy.get_instance_id()), _yard.metres_off(enemy)]
	for i in _yard.pack.size():
		_tell(hz, stretch, i)
	_t.check("%s: the water stands all along, and some machine stood in the way at first" % label, open and began > 0, str([open, began]))
	_t.check("%s: after that nobody does, but for one that has struck and is not up for %.0f s yet" % [label, UP_S], wrong.is_empty(), str(wrong))
	_t.check("%s: never two of them at once" % label, worst <= 1, "%d at once" % worst)
	_t.check("%s: together for %.0f s of the %.0f at most" % [label, LIES_S, STANDS_S], blocked <= LIES_S * hz, "%.1f s" % (float(blocked) / hz))


# One line for each stay in the way, once it is over.
func _tell(hz: int, stretch: Dictionary, i: int) -> void:
	if stretch.has(i):
		var s: Dictionary = stretch[i]
		print("LANE %d Hz %s from %.2f s for %.2f s, free to go %.2f s of it, nearest %.1f m, %s" % [hz, s.who, s.from, float(s.ticks) / hz, float(s.free) / hz, s.near, s.does.keys()])
		stretch.erase(i)


# Blows on the ramp of each lane while the water stands: on it near both edges, and well beside it.
func _wide() -> void:
	await _yard.begin(60, true)
	var game = _yard.game
	var w = game.flow.warden
	# The fight's crowd counts from the approach on, and nobody rolled up to it here.
	game.world.director.near_warden(w.spec, 0.0)
	var count: Count = w.mount_driver.count
	var striker := Striker.new()
	game.add_child(striker)
	for lane in [-1, 0, 1]:
		count.lane = lane
		count.time = Count.COUNT
		count.duration = STANDS_S
		var foot: Vector3 = w.where_lane()
		game.player.reset_to(game.ctx.terrain.drop_point(foot.x, foot.z - BEGINS_M, 1.05))
		await _yard.tick()
		if T.plant_active("--plant-to-the-gate"):
			var other := ToTheGate.new()
			other.gate = w.mount_driver.gate(w)
			FightRoom.watch(game.player.shown_position(), other, w.spec.crowd)
		var let_on := []
		var held_beside := []
		for along in [1.0, Count.RUN * 0.5, Count.RUN - 1.0]:
			for side in [-1.0, 1.0]:
				striker.global_position = foot + Vector3(side * (Count.SPAN - 0.5), 0.0, along)
				if not FightRoom.closes_way(striker, 0.5):
					let_on.append([along, side])
				striker.global_position = foot + Vector3(side * (Count.SPAN + 1.5), 0.0, along)
				if FightRoom.closes_way(striker, 0.5):
					held_beside.append([along, side])
		_t.check("lane %d: no blow comes down on the water, from its foot to the crest" % lane, count.lane == lane and let_on.is_empty(), str(let_on))
		_t.check("lane %d: beside it blows go on" % lane, held_beside.is_empty(), str(held_beside))
	striker.free()


# The director's own ways to place a machine, for a ball at each gate: as it is and with a row that forbids nothing.
func _posts() -> void:
	await _yard.begin(60, true)
	var w = _yard.game.flow.warden
	var d := Placing.new(3101)
	d.use_row(ParkDefs.DEFS.filter(func(row): return String(row.map) == "park_dam")[0])
	d.terrain = _yard.game.ctx.terrain
	d.play_rect = _yard.game.world.director.play_rect
	var rule: Dictionary = w.spec.crowd
	var anywhere := rule.merged({"no_post": {}}, true)
	var area := Rect2(w.home.x - Count.PITCH - Count.SPAN, w.home.z - 42.0 - Count.RUN - Count.LAMP_RUN,
		(Count.PITCH + Count.SPAN) * 2.0, 30.0 + Count.RUN + Count.LAMP_RUN)
	var free_row := _place(d, anywhere, area)
	var kept := _place(d, anywhere if T.plant_active("--plant-no-post") else rule, area)
	print("POSTS without the row %s, with it %s" % [free_row, kept])
	_t.check("without the row lobbers land in the run-up, on the ramps or the crest", free_row.inside > 0, str(free_row))
	_t.check("the director places none there", kept.inside == 0, str(kept))
	_t.check("and as many beside it as would have come", kept.placed >= free_row.placed, "%d of %d" % [kept.placed, free_row.placed])


func _place(d: Placing, rule: Dictionary, area: Rect2) -> Dictionary:
	var out := {"placed": 0, "inside": 0}
	d.crowd = rule
	for lane in [-1, 0, 1]:
		for z in [area.position.y - 30.0, area.position.y + 20.0, area.end.y - Count.RUN - 26.0]:
			var ball := Vector2(area.get_center().x + lane * Count.PITCH, z)
			for turn in 8:
				var ahead := Vector2.DOWN.rotated(TAU * turn / 8.0)
				for pack in [false, true]:
					for at: Vector2 in d.lobbers(ball, ahead, pack, turn):
						out.placed += 1
						out.inside += int(area.has_point(at))
	return out


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


# On the straight way from the ball to the foot, or on the ramp behind it.
func _in_the_way(enemy, ball: Vector3, foot: Vector3, crest_z: float) -> bool:
	if not is_instance_valid(enemy) or enemy.is_dead():
		return false
	var at := Vector2(enemy.global_position.x, enemy.global_position.z)
	var near := Geometry2D.get_closest_point_to_segment(at, Vector2(ball.x, ball.z), Vector2(foot.x, foot.z))
	return at.distance_to(near) < BESIDE_M or (at.y > foot.z and at.y < crest_z and absf(at.x - foot.x) < Count.SPAN)


func _called(hz: int, what: String, starts: Callable) -> void:
	await _yard.begin(hz, true)
	var w = _yard.game.flow.warden
	starts.call(w)
	var called := 0
	var stood := 0
	var uncalled := 0
	var late := 0
	var stopped := false
	for tick in 12 * hz:
		await _yard.tick()
		var count: Count = w.mount_driver.count
		var calls: bool = w.where_open() if T.plant_active("--plant-late-call") else w.where_clears()
		if w.mount_driver.sheet_live():
			stood += 1
			uncalled += int(not calls)
		elif stood > 0:
			stopped = true
			late += int(calls and count.time < 0.0)
			break
		elif calls:
			called += 1
	_t.check("%d Hz: %s: the way is called free before the water stands" % [hz, what], called > 0, "%.2f s before" % (float(called) / hz))
	_t.check("%d Hz: %s: all the time it stands, and no longer" % [hz, what], stopped and uncalled == 0 and late == 0, str([stopped, uncalled, late]))


func _behind(hz: int) -> void:
	await _yard.begin(hz, true)
	var game = _yard.game
	var w = game.flow.warden
	var d = w.mount_driver
	var crest: Vector3 = d.crest(w)
	var calls := []
	for z in [crest.z + 6.0, d.run_up(w).z]:
		var ball: Vector3 = game.ctx.terrain.drop_point(crest.x, z, 1.05)
		for tick in 3:
			d.count.time = 1.0
			game.player.reset_to(ball)
			await _yard.tick()
		calls.append(d.count.time >= 0.0 if T.plant_active("--plant-behind") else w.where_clears())
	_t.eq("%d Hz: lamps on: no way is kept for a ball behind the water, and one for the same ball at the run-up" % hz, calls, [false, true])
