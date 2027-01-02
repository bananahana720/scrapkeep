extends SceneTree

# Run: godot --headless --path sketches/core-loop --script res://tests/horde_call_test.gd
# The player's shots call the next horde: it keeps its sign, cuts a rest short unless the ball is badly hurt, comes from the side it was called to, and
# everybody hears when it is called, begins and ends.
# The table that calls it: its posts, lamps and rails share their meshes, so that the engine draws them in a few goes.
# guards: src/world/horde.gd step
# guards: src/world/director.gd advance needs_room
# guards: src/world/park_table.gd _targets

const T := preload("res://tests/support/t.gd")
const World := preload("res://src/world/world.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Director := preload("res://src/world/director.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")
const Horde := preload("res://src/world/horde.gd")

const Context := preload("res://src/core/context.gd")
const ParkTable := preload("res://src/world/park_table.gd")
const TableRules := preload("res://src/world/table_rules.gd")

const STEP := 1.0 / 60.0

# What a table that is only drawn asks of its world.
class Flat extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Yard extends Node3D:
	var horde := Horde.new()


class WorldHolder extends Node3D:
	var world: Node3D


var _t := T.new("horde_call_test")
var _director: Director
var _horde: Horde
var _bus := GameEvents.new()
var _heard := []
var told := true


func _initialize() -> void:
	_called()
	_from_its_side()
	_before_a_rolling_ball()
	_refused()
	_near_a_sleeping_warden()
	_by_the_clock()
	_at_a_gate()
	_called_though_hurt()
	_cuts_a_rest_short()
	_hurt_waits_in_the_rest()
	_not_from_a_quiet_place()
	_drawn_in_few_goes()
	var step := (World as GDScript).source_code.get_slice("func _step_director(", 1).get_slice("\nfunc ", 0)
	told = _t.check("no horde while the player picks a gate or flies", step.contains('away = stands in ["gates", "launch"]'), "")
	var kill := (World as GDScript).source_code.get_slice("func _on_enemy_killed(", 1).get_slice("\nfunc ", 0)
	told = _t.check("each machine that falls counts for the horde", kill.contains("horde.count_fallen(1)"), "")
	_bus.free()
	quit(_t.verdict())


func _fresh() -> void:
	_director = Director.new(5)
	_director.rhythm = Rhythm.new(5)
	_horde = Horde.new()
	_heard.clear()
	var _a := _horde.horde_called.connect(func(_at: Vector3, asked: bool) -> void: _heard.append(["called", asked]))
	var _b := _horde.horde_begun.connect(func(asked: bool) -> void: _heard.append(["begun", asked]))
	var _c := _horde.horde_ended.connect(func(asked: bool, mown: int, left: bool) -> void: _heard.append(["ended", asked, mown, left]))
	_go(1)


func _go(steps: int) -> void:
	for _i in steps:
		var _due := _director.advance(STEP, 0)
		_horde.step(_director, Vector2.ZERO, func(x: float, z: float, up: float) -> Vector3: return Vector3(x, up, z), _bus, null, false)


func _until(phase: int) -> int:
	var steps := 0
	while _director.rhythm.phase != phase and steps < 60 * 60:
		_go(1)
		steps += 1
	return steps


func _called() -> void:
	_fresh()
	told = _t.check("a fresh park is open to a call", _horde.horde_open(), "")
	told = _t.check("the call is taken", _horde.call_horde(Vector3(200.0, 0.0, 0.0)), "")
	told = _t.check("and a second one is not", not _horde.call_horde(Vector3.ZERO), "")
	_go(2)
	told = _t.eq("its siren starts at once", _heard, [["called", true]])
	told = _t.check("it is no small one", _director.arrivals.size() >= Rhythm.ASKED_GROUPS, "%d machines" % _director.arrivals.size())
	told = _t.near("and its sign takes the full three seconds", _until(Rhythm.Phase.HORDE) * STEP, Rhythm.SIGN_S, 0.1)
	_go(1)
	_horde.count_fallen(900)
	# The rest counts from the last of the fight: here that is the last landing.
	var steps := 0
	var quiet := 0
	while _director.rhythm.phase != Rhythm.Phase.REST and steps < 60 * 60:
		quiet = 0 if not _director.arrivals.is_empty() else quiet + 1
		_go(1)
		steps += 1
	_go(1)
	told = _t.eq("everybody hears it begin and end", _heard, [["called", true], ["begun", true], ["ended", true, 900, false]])
	var rest := (quiet + 1 + _until(Rhythm.Phase.BUILD)) * STEP
	told = _t.near("the quiet after it is as long as after any horde", rest, Rhythm.REST_S.x, 0.1)
	_go(1)
	told = _t.check("after it the next one can be called", _horde.horde_open(), "")


func _from_its_side() -> void:
	for side: float in [1.0, -1.0]:
		_fresh()
		_director.play_rect = Rect2(-300.0, -300.0, 600.0, 600.0)
		var _taken := _horde.call_horde(Vector3(200.0 * side, 0.0, 0.0))
		_go(2)
		var sum := 0.0
		for arrival: Dictionary in _director.arrivals:
			var at: Vector2 = arrival.at
			sum += at.x * side
		told = _t.check("it comes from the side it was called to", sum / maxi(1, _director.arrivals.size()) > 5.0, "%.1f m" % (sum / maxi(1, _director.arrivals.size())))


# The ball rolls on while the sign lasts. What was called to where it rolls lands before it, not behind.
func _before_a_rolling_ball() -> void:
	for mps: float in [18.0, 30.0]:
		var behind := 0
		var all := 0
		var ahead_m := 0.0
		for seed_value in 10:
			_director = Director.new(seed_value)
			_director.rhythm = Rhythm.new(seed_value)
			var x := 0.0
			var spots: Array[Vector2] = []
			var _taken := _director.call_horde(Vector2(ParkTable.AHEAD_M, 0.0))
			while _director.rhythm.phase != Rhythm.Phase.HORDE:
				var _due := _director.advance(STEP, 0, Vector2(x, 0.0), Vector2(mps, 0.0), Vector2(1.0, 0.0))
				if spots.is_empty():
					for arrival: Dictionary in _director.arrivals:
						spots.append(arrival.at)
				x += mps * STEP
			for spot in spots:
				all += 1
				behind += int(spot.x < x)
				ahead_m += spot.x - x
		told = _t.check("at %.0f m/s a horde called to where the ball rolls lands before it" % mps, all > 0 and behind * 5 <= all, "%d of %d behind, mean %.0f m before it" % [behind, all, ahead_m / maxi(1, all)])


func _refused() -> void:
	for reason: String in ["charging", "away", "fighting"]:
		_fresh()
		_director.set(reason, true)
		_go(1)
		told = _t.check("no call at a beacon or a gate: %s" % reason, not _horde.call_horde(Vector3.ZERO), "")
		_go(60 * 60)
		told = _t.eq("and none by the clock: %s" % reason, _heard, [])


# On the approach a Warden's limit on his crowd is already set, 300 m before the ball is there.
func _near_a_sleeping_warden() -> void:
	_fresh()
	_director.near_warden({"crowd": {"large_max": 1}}, 100.0)
	_go(1)
	told = _t.check("a horde comes near a Warden that sleeps", _horde.call_horde(Vector3.ZERO), "")
	var step := (World as GDScript).source_code.get_slice("func _step_director(", 1).get_slice("\nfunc ", 0)
	told = _t.check("and none while he fights", step.contains('fighting = park_flow.call(&"big_fight_on")'), "")


func _by_the_clock() -> void:
	_fresh()
	var _wait := _until(Rhythm.Phase.REST)
	_go(1)
	told = _t.eq("the clock's own horde says so, and that it was left behind", _heard, [["called", false], ["begun", false], ["ended", false, 0, true]])
	_fresh()
	var plain := _until(Rhythm.Phase.SIGN) * STEP
	_fresh()
	_director.rhythm.shots_call()
	var waits := _until(Rhythm.Phase.SIGN) * STEP
	told = _t.check("where shots call the horde the clock leaves time for them", waits >= plain * Rhythm.SHOTS_FIRST - 0.2, "%.0f s, else %.0f" % [waits, plain])
	var after: Array[float] = []
	for shots: bool in [false, true]:
		_fresh()
		if shots:
			_director.rhythm.shots_call()
		var _first := _until(Rhythm.Phase.REST)
		var _rest := _until(Rhythm.Phase.BUILD)
		after.append(_until(Rhythm.Phase.SIGN) * STEP)
	told = _t.check("also for those after the first", after[1] >= after[0] * Rhythm.SHOTS_WAIT - 0.2, "%.0f s, else %.0f" % [after[1], after[0]])


# At a gate the rhythm stands still and the clock sends nobody, whatever phase the win found it in. Only a sign that is up
# runs out. The player may stand there for as long as they like.
func _at_a_gate() -> void:
	for phase: int in Rhythm.Phase.values():
		_fresh()
		var _wait := _until(phase)
		var stays: int = Rhythm.Phase.HORDE if phase == Rhythm.Phase.SIGN else phase
		var sent := _sent_at_a_gate()
		told = _t.check("%s at a gate: nobody is sent for 25 s" % Rhythm.Phase.find_key(phase), _director.rhythm.phase == stays and sent == 0, "%d sent, phase %s" % [sent, Rhythm.Phase.find_key(_director.rhythm.phase)])
	_fresh()
	_director.rhythm = null
	var alone := _sent_at_a_gate()
	told = _t.check("nobody is sent at a gate in a park without hordes either", alone == 0, "%d sent" % alone)
	_what_still_comes_at_a_gate()
	_no_room_made_at_a_gate()
	for rhythm: Rhythm in [Rhythm.new(5), null]:
		_back_from_a_gate(rhythm)


func _sent_at_a_gate() -> int:
	_director.arrivals.clear()
	_director.away = true
	var sent := 0
	for _i in roundi(25.0 / STEP):
		var due := _director.advance(STEP, 0)
		sent += due.size() + _director.arrivals.size()
		_director.arrivals.clear()
	return sent


# Who is on the way already lands, and so does who is asked for by name.
func _what_still_comes_at_a_gate() -> void:
	_fresh()
	while _director.arrivals.is_empty():
		_go(1)
	var coming := _director.arrivals.size()
	_director.away = true
	var asked := _director.request_arrivals("chaser", 1, Vector2.ZERO, Vector2(1.0, 0.0), "", "asked")
	var landed := 0
	var by_name := 0
	for _i in roundi(5.0 / STEP):
		for spawn in _director.advance(STEP, 0):
			landed += 1
			by_name += int(spawn.get("tag", "") == "asked")
	told = _t.check("who was on the way or is asked for still lands at a gate, and nobody else", asked == 1 and by_name == 1 and landed == coming + 1, "%d were coming, %d asked for, %d landed" % [coming, asked, landed])


# With a crowd that no longer grows a far pack goes for the group that is due. At a gate none is due, so nobody goes.
func _no_room_made_at_a_gate() -> void:
	var asked: Array[int] = []
	for away: bool in [false, true]:
		_fresh()
		# So late that the clock asks for more than the crowd may hold.
		_director.stage_time = 1500.0
		_director.away = away
		var full := _director.crowd_stops()
		var steps := 0
		for _i in roundi(25.0 / STEP):
			steps += int(_director.needs_room(full))
			var _due := _director.advance(STEP, full)
		asked.append(steps)
	told = _t.check("a full crowd makes room for the group that is due", asked[0] > 0, "asked in %d steps" % asked[0])
	told = _t.check("and at a gate no far pack is sent away for one that never comes", asked[1] == 0, "asked in %d steps" % asked[1])


# The clock did not run up a debt: one group comes at once, the next a whole gap later.
func _back_from_a_gate(rhythm: Rhythm) -> void:
	_fresh()
	_director.rhythm = rhythm
	var _none := _sent_at_a_gate()
	_director.away = false
	var groups: Array[float] = []
	var gap := _director.interval()
	for i in roundi(gap * 1.5 / STEP):
		var _due := _director.advance(STEP, 0)
		var packs := {}
		for k in _director.arrivals.size():
			var arrival: Dictionary = _director.arrivals[k]
			packs[arrival.get("pack", -2 - k)] = true
		for _pack: int in packs:
			groups.append(i * STEP)
		_director.arrivals.clear()
	told = _t.check("after a gate the groups come one by one again, %s" % ("with hordes" if rhythm != null else "without"), groups.size() == 2 and groups[0] <= STEP and groups[1] - groups[0] >= gap - 0.1, "at %s s, a gap is %.1f s" % [groups, gap])


func _called_though_hurt() -> void:
	_fresh()
	var _taken := _horde.call_horde(Vector3(200.0, 0.0, 0.0))
	_director.rhythm.hurt(1.0)
	var hot := _director.rhythm.heat >= Rhythm.PEAK
	_go(2)
	told = _t.check("a called horde still comes when the ball was hit hard right after", hot and _heard == [["called", true]] and not _director.arrivals.is_empty(), "%s, %d on the way" % [_heard, _director.arrivals.size()])


# The first moment of the rest after a horde, called or by the clock, everybody told of its end.
func _rest_after_a_horde(called: bool) -> void:
	_fresh()
	if called:
		var _taken := _horde.call_horde(Vector3(200.0, 0.0, 0.0))
	var _sign := _until(Rhythm.Phase.HORDE)
	var _fight := _until(Rhythm.Phase.REST)
	_director.arrivals.clear()


# A call cuts the rest short and brings a horde like any other: told, its full sign, and no bigger for what was put aside.
func _cuts_a_rest_short() -> void:
	for row: Array in [[true, 0], [true, 20], [false, 0], [false, 20]]:
		var called: bool = row[0]
		var put_aside: int = row[1]
		_rest_after_a_horde(called)
		var _none := _director.rhythm.let_through(put_aside)
		var label := "in the rest after a %s horde, %d groups put aside: " % ["called" if called else "clock", put_aside]
		told = _t.check(label + "a call is open and taken", _horde.horde_open() and _horde.call_horde(Vector3(200.0, 0.0, 0.0)), "")
		told = _t.check(label + "no second one before the sign", not _horde.horde_open() and not _horde.call_horde(Vector3.ZERO), "")
		_heard.assign(_heard.slice(-1))
		_go(2)
		told = _t.check(label + "the old horde ended, then the siren", _heard.size() == 2 and _heard[0][0] == "ended" and _heard[1] == ["called", true], str(_heard))
		told = _t.check(label + "no second one during the sign", _director.rhythm.phase == Rhythm.Phase.SIGN and not _horde.horde_open() and not _horde.call_horde(Vector3.ZERO), "")
		var groups := {}
		for i in _director.arrivals.size():
			var arrival: Dictionary = _director.arrivals[i]
			groups[arrival.get("pack", -2 - i)] = true
		told = _t.check(label + "neither small nor over the limit", groups.size() >= Rhythm.ASKED_GROUPS and groups.size() <= Rhythm.HORDE_GROUPS.y, "%d groups" % groups.size())
		var steps := 2
		var landed := 0
		var horde_at := 0
		while (landed == 0 or horde_at == 0) and steps < 600:
			var due := _director.advance(STEP, 0)
			_horde.step(_director, Vector2.ZERO, func(x: float, z: float, up: float) -> Vector3: return Vector3(x, up, z), _bus, null, false)
			steps += 1
			if landed == 0 and not due.is_empty():
				landed = steps
			if horde_at == 0 and _director.rhythm.phase == Rhythm.Phase.HORDE:
				horde_at = steps
		told = _t.check(label + "the full sign before the horde, and nothing lands sooner", minf(landed, horde_at) * STEP >= Rhythm.SIGN_S - STEP, "lands after %.2f s, horde after %.2f s" % [landed * STEP, horde_at * STEP])


func _hurt_waits_in_the_rest() -> void:
	for called: bool in [true, false]:
		_rest_after_a_horde(called)
		_director.rhythm.hurt(0.25)
		_go(1)
		told = _t.check("a ball hurt above calm can not cut the rest short (called %s)" % called, _director.rhythm.heat > Rhythm.CALM and not _horde.horde_open() and not _horde.call_horde(Vector3.ZERO), "heat %.2f" % _director.rhythm.heat)
		var steps := 0
		while not _horde.horde_open() and steps < 600:
			_go(1)
			steps += 1
		told = _t.check("and can once it has calmed, still in the rest (called %s)" % called, _director.rhythm.phase == Rhythm.Phase.REST and _director.rhythm.heat <= Rhythm.CALM and _horde.horde_open(), "after %.1f s, heat %.2f" % [steps * STEP, _director.rhythm.heat])


func _not_from_a_quiet_place() -> void:
	for called: bool in [true, false]:
		_rest_after_a_horde(called)
		_director.rhythm.rest_here()
		_go(1)
		told = _t.check("no call from a quiet place in the rest (called %s)" % called, not _horde.horde_open() and not _horde.call_horde(Vector3.ZERO), "")
		_go(1)
		told = _t.check("and one again once the ball has left it (called %s)" % called, _horde.horde_open(), "")


# A chain runs and one shot is made, so every paint is in use. Each pair of mesh and paint costs draw calls of its own.
func _drawn_in_few_goes() -> void:
	var yard := Yard.new()
	var ctx := Context.new()
	ctx.events = _bus
	ctx.terrain = Flat.new()
	ctx.root = WorldHolder.new()
	(ctx.root as WorldHolder).world = yard
	# A park that has dropped all its pieces hangs none up.
	for i in TableRules.PIECES:
		ctx.given.take(ParkTable.PIECE % (i + 1))
	var table := ParkTable.new()
	table.setup(ctx, {"shots": [{"id": "a", "at": Vector2.ZERO}, {"id": "b", "at": Vector2(60.0, 0.0)}, {"id": "c", "at": Vector2(0.0, 60.0)}]}, true)
	told = _t.check("a chain runs on the drawn table", table.rules.shoot("a"), "")
	table.call(&"_show", 0.0)
	var collar := ParkTable.LAMP_M * 1.25
	var pairs := {}
	var wrong: Array[String] = []
	for shot in table.shots():
		for i in ParkTable.TARGETS:
			var want := [["CylinderMesh", Vector3(0.22, ParkTable.TARGET_M + 1.0, 0.22)], ["SphereMesh", Vector3.ONE * ParkTable.LAMP_M],
				["CylinderMesh", Vector3(collar, 0.25, collar)], ["ArrayMesh", Vector3(ParkTable.RAIL_M, ParkTable.RAIL_M, shot.rail_m[i])]]
			for _step in TableRules.MOST:
				want.append(["SphereMesh", Vector3.ONE * ParkTable.STEP_LAMP_M])
			for k in want.size():
				var part: MeshInstance3D = shot.targets[i].get_child(k)
				pairs[[part.mesh, part.material_override]] = true
				var size := part.mesh.get_aabb().size * part.scale
				var asked: Vector3 = want[k][1]
				# A post of ten sides is 5 % narrower one way.
				if part.mesh.get_class() != want[k][0] or (size / asked).distance_to(Vector3.ONE) > 0.06:
					wrong.append("part %d is a %s of %s, not %s" % [k, part.mesh.get_class(), size, want[k]])
	told = _t.check("its posts, lamps and rails are at most six pairs of mesh and paint", pairs.size() <= 6, "%d pairs" % pairs.size())
	told = _t.check("each of them has its form and size", wrong.is_empty(), "%d wrong %s" % [wrong.size(), wrong.slice(0, 1)])
	table.free()
	yard.free()
	ctx.root.free()
