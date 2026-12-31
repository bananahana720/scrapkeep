extends SceneTree

# Run: godot --headless --path sketches/core-loop --script res://tests/horde_call_test.gd
# The player's shots call the next horde: it keeps its sign and its rest, comes from the side it was called to, and
# everybody hears when it is called, begins and ends.
# guards: src/world/horde.gd step

const T := preload("res://tests/support/t.gd")
const World := preload("res://src/world/world.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Director := preload("res://src/world/director.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")
const Horde := preload("res://src/world/horde.gd")

const STEP := 1.0 / 60.0

var _t := T.new("horde_call_test")
var _director: Director
var _horde: Horde
var _bus := GameEvents.new()
var _heard := []
var told := true


func _initialize() -> void:
	_called()
	_from_its_side()
	_refused()
	_near_a_sleeping_warden()
	_by_the_clock()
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
	var _fight := _until(Rhythm.Phase.REST)
	_go(1)
	told = _t.eq("everybody hears it begin and end", _heard, [["called", true], ["begun", true], ["ended", true, 900, false]])
	told = _t.check("none can be called while the player rests", not _horde.horde_open(), "")
	var rest := _until(Rhythm.Phase.BUILD) * STEP
	told = _t.check("the rest is as long as after any horde", rest >= Rhythm.REST_S.x - 0.1, "%.1f s" % rest)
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
	told = _t.check("and none while he fights", step.contains(".fighting = flow.call(&\"big_fight_on\")"), "")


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
	told = _t.check("where shots call the horde the clock leaves time for them", waits >= plain * Rhythm.SHOTS_WAIT - 0.2, "%.0f s, else %.0f" % [waits, plain])
