extends SceneTree

# Run: godot --headless --path sketches/core-loop --script res://tests/horde_crowd_test.gd
# The light half of the horde on flat ground, with no scene: how many pour in and are mown down at three clock rates,
# who is nipped, what a shot and a blow fell, what is paid, the escort, the rest, stragglers, the edge of the sky, and
# the called horde's own room in the director, who is sent off when something else holds the crowd, and how far a
# nip wears the ball down.
# guards: src/world/horde_crowd.gd step
# guards: src/world/horde_crowd.gd begin
# guards: src/world/horde_crowd.gd leave
# guards: src/world/horde_crowd.gd escort
# guards: src/world/horde_crowd.gd shot
# guards: src/world/horde_crowd.gd struck
# guards: src/world/horde_crowd.gd _on_mown
# guards: src/world/horde_crowd.gd _on_touched
# guards: src/combat/light_crowd.gd step
# guards: src/combat/light_crowd.gd shot
# guards: src/combat/light_crowd.gd blast
# guards: src/world/director.gd _timer_pack
# guards: src/world/horde_crowd.gd mind
# guards: src/combat/combat.gd crowd_nips

const T := preload("res://tests/support/t.gd")
const HordeCrowd := preload("res://src/world/horde_crowd.gd")
const LightCrowd := preload("res://src/combat/light_crowd.gd")
const Rows := preload("res://src/world/light_crowd_rows.gd")
const Director := preload("res://src/world/director.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")
const Combat := preload("res://src/combat/combat.gd")
const ChallengeDials := preload("res://src/core/challenge_dials.gd")

const ROW_STAGE := 2
# All the surges of one horde have come in by then.
const POURED_S := 14.0
const ROLL_S := 5.0
const ROLL_MPS := 20.0
const ROLL_M := 10.0
const EDGE_X := 20.0

var _t := T.new("horde_crowd_test")
var told := true
var _paid := 0
var _nips: Array[float] = []
# Seconds stepped with the ball standing, which is where the gaps between nips are measured.
var _now := 0.0


class Ground:
	var edge := INF
	# The farthest east it was asked about. Every machine asks about the ground under itself as it goes.
	var farthest := -INF

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		var _sized := out.resize(points.size())
		for i in points.size():
			farthest = maxf(farthest, points[i].x)
			out[i] = -200.0 if points[i].x > edge else 0.0
		return out

	func drop_point(x: float, z: float, up: float) -> Vector3:
		return Vector3(x, up, z)


var _ground := Ground.new()


# As much of a run, a flow and the context as a nip reads.
class Run:
	var max_hp := 100.0
	var hp := 100.0

	func shielded() -> bool:
		return false

	func damage(amount: float, _source: String, _blow := {}) -> void:
		hp -= amount


class Flow:
	func in_play() -> bool:
		return true


class Ctx:
	var run := Run.new()
	var flow := Flow.new()


func _initialize() -> void:
	_t.eq("no light crowd pours in a run unless a dial asks for it", float(ChallengeDials.value("mobs.light_crowd")), 0.0)
	# It is off by default, and everything below is about the crowd itself.
	ChallengeDials.set_overrides({"mobs.light_crowd": 1.0})
	_rates()
	_nipping()
	_blows()
	_escort()
	_rest()
	_strays()
	_sky()
	_room()
	_held()
	_nip_floor()
	quit(_t.verdict())


func _crowd(stage := ROW_STAGE, sky_below := -INF) -> HordeCrowd:
	var crowd := HordeCrowd.new()
	crowd.enter(Rows.row(stage), _ground, null, 1.0, 11, sky_below)
	_paid = 0
	_nips.clear()
	crowd.pay = func(_at: Vector3, cogs: int) -> void: _paid += cogs
	crowd.nip = func(_health: float, _from: Vector3) -> void: _nips.append(_now)
	return crowd


func _horde(asked: bool, stage := ROW_STAGE) -> HordeCrowd:
	var crowd := _crowd(stage)
	crowd.told([Vector3(40.0, 0.0, 0.0), Vector3(-40.0, 0.0, 0.0)] as Array[Vector3])
	crowd.begin(asked)
	return crowd


func _stand(crowd: HordeCrowd, hz: int, seconds: float, at := Vector3(0.0, 1.0, 0.0)) -> void:
	for _i in roundi(seconds * hz):
		_now += 1.0 / hz
		crowd.step(1.0 / hz, at, Vector3.ZERO)


# Round and round through the crowd at one speed, the same way at every clock rate.
func _roll(crowd: HordeCrowd, hz: int, seconds: float) -> void:
	for i in roundi(seconds * hz):
		var angle := ROLL_MPS / ROLL_M * (i + 1) / hz
		var at := Vector3((cos(angle) - 1.0) * ROLL_M, 1.0, sin(angle) * ROLL_M)
		crowd.step(1.0 / hz, at, Vector3(-sin(angle), 0.0, cos(angle)) * ROLL_MPS)


func _rates() -> void:
	var most: int = Rows.row(ROW_STAGE).most
	var mown := []
	for hz: int in [60, 90, 120]:
		var called := _horde(true)
		_stand(called, hz, POURED_S)
		told = _t.eq("%d Hz: a called horde pours the row's most" % hz, called.poured, most)
		var before := called.mown
		var paid_before := _paid
		_roll(called, hz, ROLL_S)
		mown.append(called.mown - before)
		@warning_ignore("integer_division")
		var owed := called.mown / HordeCrowd.CALLED_PAY
		told = _t.check("%d Hz: a called horde pays one cog for each %d mown" % [hz, HordeCrowd.CALLED_PAY],
			_paid == owed and owed > 0, "%d cogs for %d mown (%d before the ball rolled)" % [_paid, called.mown, paid_before])
		called.free()
		var clock := _horde(false)
		_stand(clock, hz, POURED_S)
		told = _t.check("%d Hz: the clock's horde pours fewer" % hz, clock.poured > 0 and clock.poured < most, "%d against %d" % [clock.poured, most])
		clock.free()
	var low: int = mown.min()
	var high: int = mown.max()
	told = _t.check("a ball at 20 m/s mows about as many at 60, 90 and 120 Hz", low > 20 and high - low <= 0.15 * high, "%s, 15 %% allowed" % str(mown))


func _nipping() -> void:
	var rolling := _horde(true)
	_stand(rolling, 90, 8.0)
	_nips.clear()
	_roll(rolling, 90, 12.0)
	told = _t.check("a ball at 20 m/s is never nipped", _nips.is_empty() and rolling.mown > 0, "%d nips, %d mown" % [_nips.size(), rolling.mown])
	# The ball throws whoever it meets, so few are ever at a fast one. Told that many are, it is still not nipped.
	_nips.clear()
	rolling.light.touched_ball.emit(Vector3.ZERO, 40)
	rolling.step(1.0 / 90.0, Vector3(0.0, 1.0, 0.0), Vector3(ROLL_MPS, 0.0, 0.0))
	told = _t.eq("nor when many are at a ball that fast", _nips.size(), 0)
	rolling.free()
	var still := _horde(true)
	_stand(still, 120, 20.0)
	var closest := INF
	for i in range(1, _nips.size()):
		closest = minf(closest, _nips[i] - _nips[i - 1])
	told = _t.check("a ball standing still in the crowd is nipped", _nips.size() > 0, "%d nips in 20 s" % _nips.size())
	told = _t.check("no two nips come closer than NIP_S", _nips.size() > 1 and closest >= HordeCrowd.NIP_S - 0.001, "closest %.3f s" % closest)
	still.free()
	# Position and velocity go in by value, so what could move the ball is a call on a body. Neither file may hold one.
	var source := (HordeCrowd as GDScript).source_code + (LightCrowd as GDScript).source_code
	var pushes := ["apply_impulse", "apply_central", "apply_force", "linear_velocity", "reset_to", "PlayerBall", "ctx.player"].filter(func(word: String) -> bool: return source.contains(word))
	told = _t.eq("nothing in the crowd's files can push or move the ball", pushes, [])


func _blows() -> void:
	# Heaps as high as they get, and shots through them low down and high up.
	var worst := 0
	var per := {}
	var shots := 0
	var fired := 0
	var tallest := 0.0
	var away := Vector3(0.0, 1.0, -500.0)
	for most: int in [1, 2, 5]:
		for height: float in [0.5, 1.5, 3.0]:
			var heap := _crowd()
			var _came := heap.light.pour(Vector3(12.0, 0.0, 0.0), 150, "chaser")
			heap.light.draw_to(Vector3.ZERO, 1.0)
			_stand(heap, 60, 5.0, away)
			tallest = maxf(tallest, heap.light.pile_at(Vector3.ZERO, 4.0).y)
			for side: float in [-1.0, 0.0, 1.0]:
				var before := heap.light.alive()
				var said := heap.shot(Vector3(-8.0, height, side), Vector3(8.0, height, side), 0.3, most)
				shots += said
				fired += 1
				worst = maxi(worst, said - most)
				per[most] = maxi(int(per.get(most, 0)), before - heap.light.alive())
				heap.step(1.0 / 60.0, away, Vector3.ZERO)
			heap.free()
	told = _t.check("a shot meets at most `most`, also in a heap", worst <= 0 and shots > fired, "%d met by %d shots, heaps %.1f m high" % [shots, fired, tallest])
	told = _t.check("who stood on the back of one it met falls too", int(per[2]) > 2, "most -> felled at best %s" % per)
	var flat := _crowd()
	var _row_of := flat.light.pour(Vector3.ZERO, 12, "chaser", Vector3(40.0, 0.0, 0.0))
	flat.step(1.0 / 60.0, away, Vector3.ZERO)
	var up := flat.light.alive()
	var hit := flat.shot(Vector3(-45.0, 0.5, 0.0), Vector3(45.0, 0.5, 0.0), 0.8, 2)
	told = _t.check("where nobody stands on another, no more fall than it met", hit == 2 and up - flat.light.alive() == 2, "%d met, %d down" % [hit, up - flat.light.alive()])
	flat.free()
	var crowd := _crowd()
	var _near := crowd.light.pour(Vector3.ZERO, 40, "chaser")
	var _far := crowd.light.pour(Vector3(60.0, 0.0, 0.0), 40, "chaser")
	crowd.step(1.0 / 60.0, away, Vector3.ZERO)
	var at := Vector3(0.0, 0.5, 0.0)
	var inside := crowd.light.near(at, 4.0)
	var far_before := crowd.light.near(Vector3(60.0, 0.0, 0.0), 20.0)
	crowd.struck(at, 4.0)
	var left := crowd.light.near(at, 4.0)
	told = _t.check("a blow fells everybody within its reach", inside > 5 and left == 0, "%d inside, %d still up" % [inside, left])
	told = _t.eq("and nobody far away", crowd.light.near(Vector3(60.0, 0.0, 0.0), 20.0), far_before)
	crowd.free()


func _escort() -> void:
	var crowd := _crowd()
	crowd.way_in = func() -> Vector3: return Vector3(34.0, 0.0, 0.0)
	crowd.escort(true)
	var most := 0
	for i in 60 * 30:
		if i < 60 * 10 or i % (60 * 5) < 60 * 2:
			crowd.step(1.0 / 60.0, Vector3(0.0, 1.0, 0.0), Vector3.ZERO)
		else:
			var angle := ROLL_MPS / ROLL_M * i / 60.0
			crowd.step(1.0 / 60.0, Vector3((cos(angle) - 1.0) * ROLL_M, 1.0, sin(angle) * ROLL_M), Vector3(-sin(angle), 0.0, cos(angle)) * ROLL_MPS)
		most = maxi(most, crowd.light.alive())
	told = _t.check("the escort keeps coming and never holds more than ESCORT + ESCORT_SURGE", crowd.poured > HordeCrowd.ESCORT + HordeCrowd.ESCORT_SURGE and most >= HordeCrowd.ESCORT and most <= HordeCrowd.ESCORT + HordeCrowd.ESCORT_SURGE, "%d poured, %d at most" % [crowd.poured, most])
	told = _t.check("the escort pays nothing", crowd.mown >= HordeCrowd.CALLED_PAY and _paid == 0, "%d cogs for %d mown" % [_paid, crowd.mown])
	crowd.free()


func _rest() -> void:
	var crowd := _horde(true)
	_stand(crowd, 60, 6.0)
	var poured := crowd.poured
	crowd.leave()
	_stand(crowd, 60, 7.0)
	var drawn := 0
	for view: MultiMeshInstance3D in crowd.light.get_children():
		drawn += view.multimesh.visible_instance_count
	told = _t.check("leave() empties the crowd within 7 s", poured > 0 and crowd.light.alive() == 0 and drawn == 0, "%d poured, %d alive, %d drawn" % [poured, crowd.light.alive(), drawn])
	_stand(crowd, 60, 5.0)
	told = _t.eq("and nobody pours after it", crowd.poured, poured)
	crowd.free()


func _strays() -> void:
	var crowd := _horde(true)
	var ball := [Vector3(0.0, 1.0, 0.0)]
	crowd.way_in = func() -> Vector3: return Vector3(ball[0].x + 40.0, 0.0, ball[0].z)
	_stand(crowd, 60, 4.0, ball[0])
	var there := crowd.light.alive()
	var poured := crowd.poured
	ball[0] = Vector3(600.0, 1.0, 0.0)
	_stand(crowd, 60, 3.0, ball[0])
	var near := crowd.light.near(ball[0], HordeCrowd.STRAY_M)
	var lost := crowd.light.alive() - near
	told = _t.check("machines left behind come in again near the ball", there > 0 and lost == 0 and near >= there and crowd.poured == poured, "%d left behind, then %d near the ball and %d still far" % [there, near, lost])
	_stand(crowd, 60, 12.0, ball[0])
	told = _t.eq("and the whole horde arrives all the same", crowd.light.alive(), int(Rows.row(ROW_STAGE).most))
	crowd.free()


func _sky() -> void:
	_ground.edge = EDGE_X
	var worst := [0.0, 0.0]
	for hz: int in [60, 120]:
		var crowd := _crowd(ROW_STAGE, -50.0)
		var gates: Array[Vector3] = [Vector3(-25.0, 0.0, 0.0)]
		crowd.told(gates)
		crowd.way_in = func() -> Vector3: return Vector3(-25.0, 0.0, 0.0)
		crowd.begin(true)
		# First they run at a ball out over the sky, then they run off from one behind them.
		_ground.farthest = -INF
		_stand(crowd, hz, POURED_S, Vector3(EDGE_X + 12.0, 1.0, 0.0))
		worst[0] = maxf(worst[0], _ground.farthest - EDGE_X)
		_stand(crowd, hz, 2.0, Vector3(-30.0, 1.0, 0.0))
		_ground.farthest = -INF
		crowd.leave()
		_stand(crowd, hz, 5.0, Vector3(-30.0, 1.0, 0.0))
		worst[1] = maxf(worst[1], _ground.farthest - EDGE_X)
		crowd.free()
	_ground.edge = INF
	# A step of the look (three ticks) and the turn back take under 2 m at full pace.
	told = _t.check("nobody who runs at the ball steps out over the open sky", worst[0] <= 2.0, "%.1f m past the edge at worst" % worst[0])
	told = _t.check("nobody who runs off steps out over the open sky", worst[1] <= 2.0, "%.1f m past the edge at worst" % worst[1])


func _room() -> void:
	var director := Director.new(5)
	director.rhythm = Rhythm.new(5)
	var full := director.cap()
	var _asked := director.call_horde(Vector2(100.0, 0.0))
	for _i in 2:
		var _due := director.advance(1.0 / 60.0, full)
	told = _t.check("a called horde sends full machines into a park whose own limit is full", full < Director.HORDE_ROOM and director.arrivals.size() > 0, "limit %d, %d alive, %d on the way" % [full, full, director.arrivals.size()])


# A gate, a flight or another fight: the last few go too. And who came for a beacon stays unpaid for after it.
func _held() -> void:
	var few := _crowd()
	var _came := few.light.pour(Vector3(3.0, 0.0, 0.0), 5, "chaser")
	_stand(few, 60, 3.0)
	for i in 60 * 12:
		if i == 60 * 7:
			_nips.clear()
		few.mind(false, true)
		_stand(few, 60, 1.0 / 60.0)
	told = _t.check("held by something else, the last five are sent off", _came == 5 and few.light.alive() == 0, "%d of %d still there" % [few.light.alive(), _came])
	told = _t.eq("and a still ball is not nipped after 7 s", _nips.size(), 0)
	few.free()
	var escort := _crowd()
	escort.way_in = func() -> Vector3: return Vector3(34.0, 0.0, 0.0)
	for _i in 60 * 10:
		escort.mind(true, true)
		_stand(escort, 60, 1.0 / 60.0)
	escort.mind(false, false)
	_stand(escort, 60, 1.0 / 60.0)
	escort.struck(Vector3.ZERO, 1000.0)
	told = _t.check("who came for a beacon pays nothing when it is over", escort.mown >= HordeCrowd.CLOCK_PAY and _paid == 0, "%d cogs for %d mown" % [_paid, escort.mown])
	escort.free()


func _nip_floor() -> void:
	var combat := Combat.new()
	var ctx := Ctx.new()
	combat.ctx = ctx
	for _i in 100:
		combat.crowd_nips(HordeCrowd.NIP_HEALTH, Vector3.ZERO)
	var floor_hp: float = ctx.run.max_hp * Combat.NIP_LEAVES
	# The nip that crosses the line is still a whole one.
	told = _t.check("nips wear the ball down to NIP_LEAVES of its health and no further", ctx.run.hp <= floor_hp and ctx.run.hp > floor_hp - HordeCrowd.NIP_HEALTH, "%.0f of %.0f left" % [ctx.run.hp, ctx.run.max_hp])
	combat.free()
