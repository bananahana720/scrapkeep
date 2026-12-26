extends SceneTree

# The pipe pigs (pig_run.gd) on a made-up channel, with no game.
# (a) the machine sends pigs down the run while the ball is near, and none once it is wrecked;
# (b) a pig keeps inside the channel, no faster than a solid may, at 60, 90 and 120 Hz alike;
# (c) the ball knocks a pig on ahead and is never touched itself;
# (d) the racked five leave together, ahead of the ball that trips them, once;
# (e) standing water and the end of the run take a pig;
# (f) the ball rolls over the hump as it is drawn, and the slope on either side leaves it its speed.

const PigRun := preload("res://src/world/pig_run.gd")
const Roller := preload("res://src/world/roller.gd")
const Destructibles := preload("res://src/world/destructibles.gd")

const ROW := {"id": "pigs", "muzzle": [8, 0], "period_s": 3.0, "crew": "crew", "run": [[8, 0, 2], [0, 20, 9], [0, 200, 9]], "rack": [5, 80], "rack_yaw_deg": 0}
const SOLID_MPS := 60.0
const POND_Z := 150.0
## The Dam's canal falls by 2.5 degrees towards the hump.
const CANAL_FALL := 0.044

var t := preload("res://tests/support/t.gd").new("pig_run_test")


class FakeGround:
	var pond := false

	func height(_x: float, z: float) -> float:
		return 6.0 if z < 40.0 else 0.0

	func material_at(point: Vector3) -> Dictionary:
		return {"material": "water" if pond and point.z > POND_Z else "rock"}


class FakeEvents:
	signal world_fact(kind: String, at: Vector3)


class FakeState:
	var velocity := Vector3.ZERO


class FakePlayer:
	var at := Vector3(0, 7, 5)
	var state := FakeState.new()

	func ball_position() -> Vector3:
		return at


class FakeCtx:
	var terrain := FakeGround.new()
	var events := FakeEvents.new()
	var player := FakePlayer.new()
	var destructibles


var facts := []


func _initialize() -> void:
	await process_frame
	_sending()
	_rates()
	_ball()
	_rack()
	_ends()
	_sign()
	_ramp()
	quit(t.verdict())


func _stand() -> Array:
	facts.clear()
	var ctx := FakeCtx.new()
	ctx.events.world_fact.connect(func(kind: String, _at: Vector3) -> void: facts.append(kind))
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build([], {"no_visuals": true, "cruise": 14.0})
	pieces.add_piece({"id": "crew", "tier": 3, "at": Vector3(30, 2, 0), "size": Vector3(6, 5, 3), "hp": 60.0})
	ctx.destructibles = pieces
	var run := PigRun.new()
	root.add_child(run)
	run.setup(ctx, ROW, true)
	return [run, pieces, ctx]


func _sign() -> void:
	var made := _stand()
	var rack := Vector2(ROW.rack[0], ROW.rack[1])
	var at: Vector3 = made[0].sign_place()
	t.check("(e) a sign stands beside the hump's foot, clear of the ramp", absf(Vector2(at.x, at.z).distance_to(rack) - sqrt(74.0)) < 0.01, str(at))
	t.check("(e) a ball there still has the ramp ahead", made[0].before_hump(at))
	t.check("(e) one on the far side has not", not made[0].before_hump(Vector3(2.0 * rack.x - at.x, at.y, 2.0 * rack.y - at.z)))
	_drop(made)


func _ramp() -> void:
	var taken := _taken(PigRun.HUMP, -CANAL_FALL)
	t.check("(f) the hump's ramp takes no more than 5 % of the speed", taken <= 0.05, "%.1f %%" % (taken * 100.0))
	taken = _taken([[-4.5, 0.0], [0.0, 1.9], [3.3, 1.9]], -CANAL_FALL)
	t.check("(f) planted: one straight plane takes more", taken > 0.05, "%.1f %%" % (taken * 100.0))
	taken = _taken(_from_behind(PigRun.HUMP), CANAL_FALL)
	t.check("(f) nor does the slope down its back, from below", taken <= 0.05, "%.1f %%" % (taken * 100.0))
	taken = _taken(_from_behind([[3.3, 1.9], [4.5, 0.55], [4.5, -0.2]]), CANAL_FALL)
	t.check("(f) planted: a back that ends in a step takes more", taken > 0.05, "%.1f %%" % (taken * 100.0))
	for foot: Array in [PigRun.HUMP[0], PigRun.HUMP[-1]]:
		t.check("(f) a foot lies under the canal's floor", foot[1] < -foot[0] * CANAL_FALL, str(foot))
	var drawn := _drawn()
	t.check("(f) the ball rolls where the hump is drawn", _apart(PigRun.HUMP, drawn) < 0.01, "%.2f m apart" % _apart(PigRun.HUMP, drawn))
	t.check("(f) planted: another line is not the drawn one", _apart([[-4.5, 0.0]], drawn) > 0.1)


func _from_behind(line: Array) -> Array:
	var turned := line.map(func(p: Array) -> Array: return [-p[0], p[1]])
	turned.reverse()
	return turned


# Every corner of the model's rack, as [along, up].
func _drawn() -> Array[Vector2]:
	var corners: Array[Vector2] = []
	var model: Node3D = PigRun.RACK.instantiate()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for corner in part.mesh.get_faces():
			corners.append(Vector2(corner.z, corner.y))
	model.free()
	return corners


# How far the line's worst corner is from the nearest corner drawn.
func _apart(line: Array, drawn: Array[Vector2]) -> float:
	var worst := 0.0
	for p: Array in line:
		var nearest := INF
		for corner in drawn:
			nearest = minf(nearest, corner.distance_to(Vector2(p[0], p[1])))
		worst = maxf(worst, nearest)
	return worst


## What share of its speed a ball loses at the kinks up to the hump's top, coming in at the angle `way`:
## at each one, the part that points into the next plane.
func _taken(line: Array, way: float) -> float:
	var kept := 1.0
	for i in line.size() - 1:
		var next: float = atan2(line[i + 1][1] - line[i][1], line[i + 1][0] - line[i][0])
		if next <= way:
			break
		kept *= cos(next - way)
		way = next
	return 1.0 - kept


func _go(run, seconds: float, hz := Engine.physics_ticks_per_second) -> void:
	for i in roundi(seconds * hz):
		run._physics_process(1.0 / hz)
		run._process(1.0 / hz)


func _drop(made: Array) -> void:
	made[0].free()
	made[1].free()


func _sending() -> void:
	var made := _stand()
	_go(made[0], 7.0)
	t.eq("(a) three pigs in seven seconds", facts, ["pig_sent", "pig_sent", "pig_sent"])
	made[1].hit_piece("crew", "ram", 999.0, Vector3(30, 2, 0), Vector3.RIGHT, 14.0)
	_go(made[0], 9.0)
	t.eq("(a) none from a wreck", facts.size(), 3)
	_drop(made)
	made = _stand()
	made[2].player.at = Vector3(0, 7, -400)
	_go(made[0], 7.0)
	t.eq("(a) none with nobody near", facts, [])
	_drop(made)


func _rates() -> void:
	var ends := []
	for hz: int in [60, 90, 120]:
		var made := _stand()
		var widest := 0.0
		var fastest := 0.0
		var end := 0.0
		for i in 6 * hz:
			_go(made[0], 1.0 / hz, hz)
			for pig in made[0].rolling():
				if pig.at.z > 20.0:
					widest = maxf(widest, absf(pig.at.x))
				fastest = maxf(fastest, pig.velocity.length())
				end = maxf(end, pig.at.z)
		t.check("(b) %d Hz: in the channel" % hz, widest < 9.0, "%.1f" % widest)
		t.check("(b) %d Hz: no faster than a solid may" % hz, fastest < SOLID_MPS, "%.1f" % fastest)
		ends.append(end)
		_drop(made)
	t.check("(b) as far at every rate", ends.max() - ends.min() < 2.0 and ends.min() > 60.0, str(ends))


func _ball() -> void:
	var made := _stand()
	_go(made[0], 2.0)
	var pig = made[0].rolling()[0]
	made[2].player.at = pig.at + Vector3(0.3, 0.0, -2.0)
	made[2].player.state.velocity = Vector3(0, 0, 22)
	_go(made[0], 0.05)
	t.check("(c) the pig goes on ahead of the ball", pig.velocity.z > 25.0 and facts.has("pig_struck"), str(pig.velocity))
	t.eq("(c) nothing touched the ball", made[2].player.state.velocity, Vector3(0, 0, 22))
	t.check("(c) no pig is a wall", made[0].find_children("*", "CollisionObject3D", true, false).size() == 1)
	_drop(made)


func _rack() -> void:
	var made := _stand()
	made[2].player.at = Vector3(5, 1, 60)
	_go(made[0], 0.5)
	t.check("(d) they wait", made[0].pigs.slice(0, 5).all(func(p): return p.phase == Roller.RESTING))
	made[2].player.state.velocity = Vector3(0, 0, 20)
	for i in 60:
		made[2].player.at.z += 20.0 / Engine.physics_ticks_per_second
		_go(made[0], 1.0 / Engine.physics_ticks_per_second)
	var five: Array = made[0].pigs.slice(0, 5)
	t.check("(d) and leave together, ahead of the ball", five.all(func(p): return p.phase == Roller.ROLLING and p.at.z > made[2].player.at.z + 2.0),
		str(five.map(func(p): return p.at.z)))
	t.eq("(d) once", facts.count("pigs_loose"), 1)
	_drop(made)


func _ends() -> void:
	for pond: bool in [true, false]:
		var made := _stand()
		made[2].terrain.pond = pond
		made[2].player.at = Vector3(40, 1, 60)
		_go(made[0], 1.0)
		var pig = made[0].rolling()[0]
		var far := 0.0
		for i in 14 * Engine.physics_ticks_per_second:
			_go(made[0], 1.0 / Engine.physics_ticks_per_second)
			if pig.phase == Roller.SINKING:
				far = maxf(far, pig.at.z)
		t.check("(e) taken by the %s" % ("pond" if pond else "end of the run"), far > (POND_Z if pond else 198.0) and far < (POND_Z + 15.0 if pond else 215.0), "%.1f" % far)
		_drop(made)
