# smoke: solo timeout=600s fixed-fps=360
extends SceneTree

# Ground that is kept free (WaitingPlaces.keep_free), in the real game on the Dam.
# In the Warden's fight ("crowd": {"lane": true}) it is the way from the ball to the foot of the water and the ramp
# behind it, while the water stands: whoever is on it walks off, nobody waits or begins a blow there, and a small
# turn of the ball sends nobody back. Without the field they stand where they like. In the open park a sector
# round a fixed point is kept free in the same way.
# --hz=60, 90 or 120 runs one rate alone.
# PLANT --plant-no-lane -> [nobody stands in the way to the water]
# PLANT --plant-no-sector -> [nobody stands in the sector]
# With "lunge_s" few throw themselves at a standing ball while the water stands, and the others go on.
# PLANT --plant-many-lunges -> [bodies lie in the way for 3 s at most]

const HandsOff := preload("res://tests/support/hands_off.gd")
const FreeGround := preload("res://src/combat/free_ground.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const BEFORE_FOOT_M := 26.0
const WALK_OFF_S := 3.0
const WATCH_S := 4.0
# One that has struck the ball lies in the way where its lunge ended. Once it can walk it is off within this time.
const GET_UP_S := 1.0
const RAMP_HALF_M := 9.0
const STANDS_S := 10.0
const LIES_S := 3.0
const BESIDE_M := 3.5
const PACK := ["chaser", "chaser", "chaser", "chaser", "ramp_flipper", "boom_tender", "plated_brute", "mag_trapper", "splitter_pod"]
const SECTOR := {"angle_deg": 90.0, "reach": 60.0}
# Right beside a sector's centre its two edges are closer together than a machine is wide.
const NEAR_CENTRE_M := 4.0

var _t := T.new("warden_lane_test")
var _yard := HandsOff.new()
var _hz := 60


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_shapes()
	await _yard.boot(self)
	var hz_before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		_hz = hz
		if not Array(OS.get_cmdline_user_args()).any(func(arg: String) -> bool: return arg.begins_with("--hz=")) \
				or T.plant_active("--hz=%d" % hz):
			await _lane()
			await _lunges()
			await _sector()
	Engine.physics_ticks_per_second = hz_before
	_yard.game.free()
	quit(_t.verdict())


func _shapes() -> void:
	var strip := {"points": [Vector3.ZERO, Vector3(0, 0, 20), Vector3(20, 0, 20)], "half": 5.0}
	for case: Array in [[Vector3(0, 9, 10), -5.0], [Vector3(7, 0, 10), 2.0], [Vector3(0, 0, -3), 3.0], [Vector3(10, 0, 21), -4.0], [Vector3(27, 0, 20), 2.0]]:
		_t.check("strip: %s is %.0f m outside" % case, is_equal_approx(FreeGround.outside(strip, case[0]), case[1]), str(FreeGround.outside(strip, case[0])))
	var way: Dictionary = FreeGround.ways_out(strip, Vector3(2, 0, 10))[0]
	_t.check("strip: the shorter side first", way.way.is_equal_approx(Vector3.RIGHT) and is_equal_approx(way.metres, 3.0), str(way))
	var sector := {"centre": Vector3.ZERO, "toward": Vector3.BACK, "angle_deg": 90.0, "reach": 60.0}
	_t.check("sector: inside, beside, behind and past its reach", FreeGround.outside(sector, Vector3(0, 0, 10)) < 0.0 and FreeGround.outside(sector, Vector3(10, 0, 5)) > 0.0
		and FreeGround.outside(sector, Vector3(0, 0, -10)) > 9.0 and is_equal_approx(FreeGround.outside(sector, Vector3(0, 0, 62)), 2.0))
	for from: Vector3 in [Vector3(4, 0, 12), Vector3(-4, 0, 12), Vector3(1, 0, 57)]:
		way = FreeGround.ways_out(sector, from)[0]
		_t.check("sector: the shortest way from %s leads to its edge" % from, absf(FreeGround.outside(sector, from + way.way * way.metres)) < 0.1, str(way))


func _hold_water() -> void:
	var count = _yard.game.flow.warden.mount_driver.count
	count.lane = 0
	count.time = Count.COUNT + 0.5
	count.duration = 5.0


# The free ground as the test sees it, from the ball and the Warden and not from the code that keeps it.
func _blocks(enemy: Node3D, ball: Vector3, foot: Vector3) -> bool:
	var at := enemy.global_position
	var to := Vector2(foot.x - ball.x, foot.z - ball.z)
	var off := Vector2(at.x - ball.x, at.z - ball.z)
	var along := off.dot(to.normalized())
	if along > 0.5 and along < to.length() and absf(off.cross(to.normalized())) < 5.0:
		return true
	return absf(at.x - foot.x) < RAMP_HALF_M and at.z >= foot.z and at.z < foot.z + Count.RUN


func _lane() -> void:
	_yard.held = true
	await _yard.begin(_hz, true, PACK)
	var rule := {"attackers": 1} if T.plant_active("--plant-no-lane") else {"attackers": 1, "lane": true, "lane_on": [0, 34, 9]}
	_yard.game.world.director.near_warden({"crowd": rule}, 0.0)
	var warden = _yard.game.flow.warden
	_hold_water()
	var foot: Vector3 = warden.mount_driver.foot(warden)
	_yard.move_to(foot + Vector3.FORWARD * BEFORE_FOOT_M)
	# Two start on the ramp itself.
	for i in 2:
		_yard.put_at(_yard.pack[i], foot + Vector3(3.0 - 6.0 * i, 0.0, 10.0))
	var ball: Vector3 = _yard.game.player.shown_position()
	var nearest := INF
	var struck := {}
	var who := ""
	var started := []
	var before := _yard.attackers()
	for i in roundi(WALK_OFF_S * _hz):
		_hold_water()
		await _yard.tick()
		_note_starts(before, ball, foot, started)
		before = _yard.attackers()
		for enemy in _standing():
			# One that has struck may lie at the ball, where its lunge took it.
			if before.has(enemy.get_instance_id()) or enemy.is_knocked():
				struck[enemy] = true
			var gap: float = _yard.metres_off(enemy) - enemy.radius - Tuning.RADIUS
			if not struck.has(enemy) and gap < nearest:
				nearest = gap
				who = enemy.kind
	var since := {}
	var longest := {}
	for i in roundi(WATCH_S * _hz):
		_hold_water()
		# The ball leans a little to either side and the way with it.
		var leans := ball + Vector3.RIGHT * 0.6 * sin(TAU * i / _hz)
		_yard.hold_at(leans)
		await _yard.tick()
		_note_starts(before, ball, foot, started)
		before = _yard.attackers()
		for enemy in _standing():
			var stays: bool = _blocks(enemy, leans, foot) and _yard.free_to_go(enemy)
			since[enemy.get_instance_id()] = int(since.get(enemy.get_instance_id(), 0)) + 1 if stays else 0
			var name_of := "%s %d" % [enemy.kind, _yard.pack.find(enemy)]
			longest[name_of] = maxf(longest.get(name_of, 0.0), float(since[enemy.get_instance_id()]) / _hz)
	_t.check("%d Hz: nobody stands in the way to the water" % _hz, longest.values().max() <= GET_UP_S, "seconds in it: %s" % longest)
	_t.check("%d Hz: nobody on it begins a blow" % _hz, started.is_empty(), str(started))
	_t.check("%d Hz: nobody walks into the ball on the way off" % _hz, nearest > 0.5, "%.2f m from a %s" % [nearest, who])


# A splitter pod is gone once it has blown up.
func _standing() -> Array:
	return _yard.pack.filter(func(enemy) -> bool: return is_instance_valid(enemy) and not enemy.is_dead())


func _note_starts(before: Dictionary, ball: Vector3, foot: Vector3, started: Array) -> void:
	for id in _yard.attackers():
		if not before.has(id) and is_instance_id_valid(id) and _blocks(instance_from_id(id), ball, foot):
			started.append(_yard.why(id))


func _lunges() -> void:
	_yard.held = true
	await _yard.begin(_hz, true)
	var rule := {"attackers": 1, "lane": true, "lane_on": [0, 34, 9], "lunge_s": 6.0}
	if T.plant_active("--plant-many-lunges"):
		rule.erase("lunge_s")
	_yard.game.world.director.near_warden({"crowd": rule}, 0.0)
	var warden = _yard.game.flow.warden
	_hold_water()
	var foot: Vector3 = warden.mount_driver.foot(warden)
	_yard.move_to(foot + Vector3.FORWARD * BEFORE_FOOT_M)
	var ball: Vector3 = _yard.game.player.shown_position()
	for i in roundi(WALK_OFF_S * _hz):
		_hold_water()
		await _yard.tick()
	var before := _yard.attackers()
	var begun := []
	var lies := 0
	for i in roundi(STANDS_S * _hz):
		_hold_water()
		await _yard.tick()
		var now := _yard.attackers()
		for id in now:
			if not before.has(id):
				begun.append("%s at %.1f s" % [now[id], float(i) / _hz])
		before = now
		lies += int(_standing().any(func(enemy) -> bool: return enemy.kind == "chaser" and _near_way(enemy, ball, foot)))
	_t.check("%d Hz: bodies lie in the way for 3 s at most" % _hz, float(lies) / _hz <= LIES_S, "%.1f s of %.0f: %s" % [float(lies) / _hz, STANDS_S, begun])
	_t.check("%d Hz: and the fight goes on meanwhile" % _hz, not begun.is_empty(), str(begun))


func _near_way(enemy: Node3D, ball: Vector3, foot: Vector3) -> bool:
	var at := Vector2(enemy.global_position.x, enemy.global_position.z)
	return at.distance_to(Geometry2D.get_closest_point_to_segment(at, Vector2(ball.x, ball.z), Vector2(foot.x, foot.z))) < BESIDE_M


func _sector() -> void:
	_yard.held = true
	await _yard.begin(_hz, false, ["chaser", "chaser", "chaser", "chaser", "boom_tender", "ramp_flipper"])
	var ball: Vector3 = _yard.game.player.shown_position()
	var toward: Vector3 = _yard.pack[0].global_position - ball
	var shape := {"centre": ball, "toward": toward}.merged(SECTOR)
	if not T.plant_active("--plant-no-sector"):
		WaitingPlaces.keep_free("yard", shape)
	for i in roundi(WALK_OFF_S * _hz):
		await _yard.tick()
	var inside := {}
	for i in roundi(WATCH_S * _hz):
		await _yard.tick()
		var busy := _yard.attackers()
		for enemy in _standing():
			if FreeGround.outside(shape, enemy.global_position) < 0.0 and _yard.metres_off(enemy) > NEAR_CENTRE_M \
					and not busy.has(enemy.get_instance_id()) and _yard.free_to_go(enemy):
				inside[enemy] = "%s %.1f m off" % [enemy.kind, _yard.metres_off(enemy)]
	_t.check("%d Hz: nobody stands in the sector" % _hz, inside.is_empty(), str(inside.values()))
	WaitingPlaces.keep_free("yard", {})
	var middle: Vector3 = ball + toward.normalized() * 8.0
	_yard.put_at(_yard.pack[0], middle)
	_t.check("%d Hz: given back, it is ground like any other" % _hz, WaitingPlaces.step_aside(_yard.pack[0], Vector3.RIGHT, 5.0) == Vector3.RIGHT)
