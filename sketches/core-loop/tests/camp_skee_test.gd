extends SceneTree

# Rule: the ring lane plays by rolling. A ball that flies off the lip starts a game of nine, each flight
# counts once with the value of the ring it went through (30, 50, 100) or nothing, the lane never moves the
# ball, leaving ends the game, and the best total is kept. Flights are real physics at 90 ticks on the
# lane Camp stands on, turned as it stands there. No judgement of feel.
const T := preload("res://tests/support/t.gd")
const FakeHub := preload("res://tests/support/camp_fake_hub.gd")
const Grounds := preload("res://tests/support/camp_grounds.gd")
const Skee := preload("res://src/world/camp_skee.gd")
const Records := preload("res://src/world/camp_records.gd")
const Profile := preload("res://src/core/profile.gd")
const GRAVITY := 26.0

var _t := T.new("camp_skee_test")
var _hub
var _lane


func _initialize() -> void:
	Engine.physics_ticks_per_second = 90
	_run.call_deferred()


func _run() -> void:
	_scoring()
	await _flights()
	quit(_t.verdict())


func _scoring() -> void:
	var m := Skee.Match.new()
	_t.eq("nine balls to a game", m.balls_left, 9)
	for id: String in {"ring_30": 30, "ring_50": 50, "ring_100": 100}:
		_t.eq("%s value" % id, Skee.points_for(id), int(id.trim_prefix("ring_")))
	_t.eq("a miss is worth nothing", Skee.points_for(""), 0)
	for p in [30, 0, 100, 50, 30, 30, 30, 0, 30]:
		m.roll(p)
	_t.eq("running total", m.score, 300)
	_t.check("nine flights end the game", m.over())
	m.roll(100)
	_t.eq("a tenth flight books nothing", m.score, 300)
	_t.eq("the list keeps its order", m.rolls[2], 100)
	var n := Skee.Match.new()
	n.roll(30)
	_t.eq("board text", n.board(), "SCORE 30   BALLS 8")


func _flights() -> void:
	_hub = FakeHub.new()
	root.add_child(_hub)
	await physics_frame
	var grounds = Grounds.stand(_hub.root, ["_lane"])
	_hub.pieces["camp_skee_lane"] = grounds.yard.places["lane"]
	var profile := Profile.new("user://test-camp-skee-%d.json" % OS.get_process_id())
	_lane = Skee.new()
	_hub.root.add_child(_lane)
	_lane.setup(_hub, Records.new(profile))
	_t.check("the board waits without a best", _lane.score_label.text == "9 BALLS", _lane.score_label.text)
	_t.check("nothing plays before a ball flies", not _lane.playing)

	var lip: Vector3 = _hub.socket("camp_skee_lane", "lip").origin
	for id: String in ["ring_30", "ring_50", "ring_100"]:
		var from := lip + Vector3.UP * 1.2 + _way() * -0.6
		await _throw(from, _aimed(from, _hub.socket("camp_skee_lane", id).origin, 0.55 if id == "ring_30" else 0.75))
		_t.eq("a ball through %s is booked once" % id, _lane.match_state.rolls, [int(id.trim_prefix("ring_"))])
		_lane.end_game(true)
	var wide := lip + Vector3.UP * 1.2 + _way() * -0.6
	await _throw(wide, _way() * 6.0 + Vector3.UP * 5.0)
	_t.eq("a ball that falls short books a zero", _lane.match_state.rolls, [0])
	_t.eq("and is spent", _lane.match_state.balls_left, 8)
	_t.check("the game goes on", _lane.playing)

	# Rolled from the mouth, straight, without a push on the way.
	_lane.end_game(true)
	var mouth: Vector3 = _hub.socket("camp_skee_lane", "mouth").origin
	var heard := []
	for speed: float in [18.0, 21.0, 24.0, 27.0, 30.0]:
		await _throw(mouth + Vector3.UP * 1.1 + _way() * 1.0, _way() * speed)
		heard.append(_lane.match_state.rolls.duplicate())
		_t.check("%d m/s up the lane books at most one flight" % speed, _lane.match_state.rolls.size() <= 1 or not _lane.playing, str(_lane.match_state.rolls))
		_lane.end_game(true)
	_t.check("some honest speed goes straight through the big ring", [30] in heard, str(heard))

	# Rolling away ends it, and the total stays.
	await _throw(wide, _way() * 6.0 + Vector3.UP * 5.0)
	_t.check("a game is running before the ball leaves", _lane.playing)
	_hub.ball.reset_to(mouth - _way() * 60.0 + Vector3.UP * 3.0)
	for i in 4:
		await physics_frame
	_t.check("leaving the lane ends the game", not _lane.playing)
	_t.check("the board says so", _lane.score_label.text.begins_with("GAME OVER"), _lane.score_label.text)
	var records := Records.new(profile)
	_t.eq("an abandoned game still keeps its best total", records.skee_best(), 100)
	_t.check("a lower total is not a new best", not records.submit_skee(50))
	_t.eq("best stays", records.skee_best(), 100)
	_hub.queue_free()


func _way() -> Vector3:
	return -_hub.piece("camp_skee_lane").global_basis.z.normalized()


# The throw that passes through a point after so many seconds of free fall.
func _aimed(from: Vector3, to: Vector3, seconds: float) -> Vector3:
	return (to - from) / seconds + Vector3.UP * GRAVITY * 0.5 * seconds


# Lets a ball go and follows it until the lane counts it or it has long come to rest, watching that nothing carries it off.
func _throw(from: Vector3, velocity: Vector3) -> void:
	_hub.ball.reset_to(from, velocity)
	_lane._last = Vector3.INF
	var last := from
	var jumped := 0.0
	var rolls: int = _lane.match_state.rolls.size() if _lane.playing else 0
	for i in 270:
		await physics_frame
		var at: Vector3 = _hub.ball.shown_position()
		jumped = maxf(jumped, at.distance_to(last))
		last = at
		if _lane.playing and _lane.match_state.rolls.size() > rolls:
			break
	_t.check("the lane leaves the ball alone", jumped < 1.2, "%.2f m in one step" % jumped)
