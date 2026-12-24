extends SceneTree

# While a crew machine's bar is up the player always has exactly one direction: the machine itself in plain view and
# near, else its number, at its place or at the edge of the picture. Where the number has no room, or the bar is gone,
# the goal's lamp leads. Nothing flickers between them, and "Find the Warden" is not said beside another machine's bar.
# A blow that comes from outside the picture has its red sign in every one of these cases.

const Game := preload("res://src/game.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const Objectives := preload("res://src/core/objectives.gd")

const SIZE := Vector2(1280.0, 720.0)
const NEAR := Vector3(0.0, 0.0, -16.0)
const FAR := Vector3(14.0, 0.0, -90.0)
const GOAL := Vector3(-60.0, 0.0, -150.0)
const HALF := EdgeMarkers.LEAD_STAY_S

var _t := preload("res://tests/support/t.gd").new("one_direction_test")
var _cam := Camera3D.new()
var _marks := Marks.new()
var _crew := Crew.new()
var _wall := StaticBody3D.new()
var _hz := 60


class Marks:
	extends EdgeMarkers
	var covered: Array[Rect2] = []

	func avoid_rects() -> Array[Rect2]:
		return covered

	func step_clock(delta: float) -> void:
		_clock_s += delta


class Crew:
	extends Node3D
	var row := {"crew": "31", "hp": 700.0}
	var hp := 700.0
	var max_hp := 700.0

	func is_dead() -> bool:
		return false

	func is_weak() -> bool:
		return false


class Flow:
	var warden: Node3D
	var sealed := true
	var state := "beacon"

	func in_play() -> bool:
		return true

	func state_name() -> String:
		return state


class Boss:
	extends Node3D
	var blow := {}

	func coming_blow() -> Dictionary:
		return blow


class Ball:
	func shown_position() -> Vector3:
		return Vector3(0.0, 1.0, 0.0)


func _initialize() -> void:
	root.size = Vector2i(SIZE)
	root.add_child(_cam)
	_cam.far = 1000.0
	_cam.look_at_from_position(Vector3(0.0, 8.0, 14.0), Vector3(0.0, 1.0, 0.0))
	_cam.make_current()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(30.0, 30.0, 1.0)
	_wall.collision_layer = Hitscan.WORLD
	_wall.add_child(shape)
	root.add_child(_wall)
	root.add_child(_crew)
	var goal := Node3D.new()
	root.add_child(goal)
	goal.global_position = GOAL
	var flow := Flow.new()
	flow.warden = goal
	_marks.game = {"flow": flow, "player": Ball.new(), "camera": {"cam": _cam}, "world": null, "beacon": null, "ctx": null, "hud": null}
	_marks.objective_id = "find_warden"
	_run.call_deferred()


# What leads in one frame: "itself", a machine's number, "lamp", or several of them.
func _lead() -> String:
	_marks.step_clock(1.0 / _hz)
	var marks := _marks.markers(SIZE)
	if marks.is_empty():
		return "itself"
	return " and ".join(marks.map(func(m): return String(m.get("head", "")) if m.has("head") else "ring" if m.has("box") else "lamp"))


# The leads of so many seconds, each named once for as long as it stays.
func _leads(seconds: float, each := Callable()) -> Array:
	var out := []
	for i in int(round(seconds * _hz)):
		if each.is_valid():
			each.call(i)
		var now := _lead()
		if out.is_empty() or out[-1] != now:
			out.append(now)
	return out


# How long the lead of this frame stays, in seconds.
func _stays() -> float:
	var first := _lead()
	var frames := 1
	while frames < 4 * _hz and _lead() == first:
		frames += 1
	return float(frames) / _hz


func _put(at: Vector3, walled := false) -> void:
	_crew.global_position = at
	_wall.position = Vector3(0.0, 5.0, -7.0 if walled else 500.0)
	await physics_frame
	await physics_frame


func _begin(at: Vector3, walled := false) -> void:
	_marks.foe = null
	_marks.foe_barred = false
	_leads(1.0)
	await _put(at, walled)
	_marks.foe = _crew
	_marks.foe_barred = true


func _run() -> void:
	for hz: int in [60, 90, 120]:
		_hz = hz
		await _places()
		await _limits()
		await _no_room()
		await _blow_leads()
	_warden_as_before()
	_marks.free()
	await _goal_line()
	quit(_t.verdict())


func _places() -> void:
	await _begin(NEAR)
	_t.eq("%d Hz: near and in plain view it leads to itself" % _hz, _leads(1.0), ["itself"])
	await _begin(FAR)
	_t.eq("%d Hz: far off in the picture its number leads to it" % _hz, _leads(1.0), ["31"])
	var mark: Dictionary = _marks.markers(SIZE)[0]
	var there := _cam.unproject_position(FAR + Vector3.UP * EdgeMarkers.HEAD_LIFT_M)
	_t.check("%d Hz: and stands at its place, pointing at it" % _hz, mark.at.distance_to(there) < 120.0 and mark.at.direction_to(there).dot(mark.dir) > 0.99, str([mark, there]))
	await _begin(NEAR, true)
	_t.eq("%d Hz: behind rock its number leads to it through the rock" % _hz, _leads(1.0), ["31"])
	mark = _marks.markers(SIZE)[0]
	_t.check("%d Hz: from above, like a pin" % _hz, mark.dir.y > 0.95, str(mark))
	await _begin(Vector3(-200.0, 20.0, 30.0))
	_t.eq("%d Hz: out of the picture its number stands at the edge" % _hz, _leads(1.0), ["31"])
	mark = _marks.markers(SIZE)[0]
	_t.check("%d Hz: toward it" % _hz, mark.at.x < SIZE.x * 0.2 and mark.dir.x < -0.5, str(mark))
	await _begin(FAR)
	var crossing := _leads(4.0, func(i: int): _crew.global_position = FAR + Vector3.RIGHT * 110.0 * sin(TAU * i / (4.0 * _hz)))
	_t.eq("%d Hz: over the border of the picture and back it is one number all the time" % _hz, crossing, ["31"])
	await _begin(Vector3(0.0, 0.0, -60.0))
	_t.eq("%d Hz: right behind the ball too" % _hz, _leads(1.0), ["31"])
	mark = _marks.markers(SIZE)[0]
	var disc: Vector2 = mark.at - mark.dir * (EdgeMarkers.HEAD_DISC + EdgeMarkers.HEAD_POINT)
	var ball := _cam.unproject_position(Vector3(0.0, 1.0, 0.0))
	_t.check("%d Hz: and off the ball" % _hz, disc.distance_to(ball) > EdgeMarkers.HEAD_DISC + 40.0, str([disc, ball]))
	await _begin(NEAR, true)
	_marks.foe = null
	_t.eq("%d Hz: out of the fight with its bar still up the goal's lamp leads" % _hz, _leads(1.0), ["lamp"])
	await _begin(NEAR, true)
	_marks.foe_barred = false
	_t.eq("%d Hz: hidden and its bar gone the goal's lamp leads" % _hz, _leads(1.0), ["lamp"])


# It comes at once, and leaves only after a moment of plain view.
func _limits() -> void:
	await _begin(NEAR)
	_leads(1.0)
	await _put(NEAR, true)
	_t.eq("%d Hz: gone behind rock, the number is there in the same frame" % _hz, _lead(), "31")
	await _put(NEAR)
	var stay := _stays()
	_t.check("%d Hz: in plain view again it stays half a second" % _hz, absf(stay - HALF) <= 2.0 / _hz, "%.3f s" % stay)
	await _begin(NEAR, true)
	var ways := []
	for i in 2 * _hz:
		_crew.global_position = NEAR if i % 2 == 0 else NEAR + Vector3.RIGHT * 55.0
		var now := _lead()
		if ways.is_empty() or ways[-1] != now:
			ways.append(now)
	_t.eq("%d Hz: hidden and not from frame to frame, it does not flicker" % _hz, ways, ["31"])
	var sway := func(i: int): _crew.global_position = Vector3(0.0, -1.0, -44.0 + 2.5 * sin(TAU * i / _hz))
	await _begin(NEAR)
	_leads(1.0)
	_t.eq("%d Hz: a near one swaying at the limit does not get the number" % _hz, _leads(3.0, sway), ["itself"])
	await _begin(FAR)
	_leads(1.0)
	_t.eq("%d Hz: a far one swaying at the limit keeps it" % _hz, _leads(3.0, sway), ["31"])


func _no_room() -> void:
	await _begin(FAR)
	_leads(1.0)
	_marks.covered = [Rect2(Vector2.ZERO, SIZE)]
	_t.eq("%d Hz: with no room for the number the goal's lamp leads, from the same frame on" % _hz, _leads(1.0), ["lamp"])
	_marks.covered = []
	var stay := _stays()
	_t.check("%d Hz: the lamp stays half a second" % _hz, absf(stay - HALF) <= 2.0 / _hz, "%.3f s" % stay)
	_t.eq("%d Hz: then the number is back" % _hz, _leads(1.0), ["31"])
	var blink := func(i: int): _marks.covered.assign([Rect2(Vector2.ZERO, SIZE)] if i % 3 == 0 else [])
	_t.eq("%d Hz: room that comes and goes brings no flicker" % _hz, _leads(2.0, blink), ["lamp"])
	_marks.covered = []


# A boss hidden and without room for its number has no mark at all, for its fight has no goal with a lamp. Its blow from
# outside the picture has the red sign all the same.
func _blow_leads() -> void:
	var boss := Boss.new()
	root.add_child(boss)
	_marks.game.flow.state = "boss"
	_marks.game.ctx = {"boss": boss}
	await _begin(NEAR, true)
	_marks.covered = [Rect2(Vector2.ZERO, SIZE)]
	_t.eq("%d Hz: premise: a boss hidden and without room has no mark" % _hz, _marks.markers(SIZE), [])
	boss.blow = {"at": Vector3(-200.0, 0.0, 30.0), "share": 0.5}
	_t.eq("%d Hz: a blow from outside the picture has its red sign from the same frame on" % _hz, _leads(1.0), [EdgeMarkers.BLOW])
	boss.blow = {"at": NEAR, "share": 0.5}
	_leads(1.0)
	_t.eq("%d Hz: a blow in the picture needs no sign" % _hz, _marks.markers(SIZE), [])
	boss.blow = {}
	_marks.covered = []
	_leads(1.0)
	boss.blow = {"at": Vector3(-200.0, 0.0, 30.0), "share": 0.5}
	_t.eq("%d Hz: beside the machine's number the red sign stands too" % _hz, _leads(1.0), ["31 and " + EdgeMarkers.BLOW])
	_marks.game.flow.state = "beacon"
	_marks.game.ctx = null
	boss.free()


# A Warden's own rule stands: his head at the edge once he has left the picture, nothing inside it.
func _warden_as_before() -> void:
	_marks.engaged = true
	var warden := Node3D.new()
	root.add_child(warden)
	_marks.game.flow.warden = warden
	_marks.foe = warden
	warden.global_position = Vector3(-200.0, 20.0, 30.0)
	var shown := _marks.markers(SIZE)
	_t.check("a Warden out of the picture has his head at the edge", shown.size() == 1 and shown[0].get("head", "") != "", str(shown))
	warden.global_position = FAR
	_t.eq("a Warden in the picture has nothing pointing at him", _marks.markers(SIZE), [])
	_marks.engaged = false


func _goal_line() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 60:
		game.player.set_velocity_now(Vector3.ZERO)
		await physics_frame
	var hud = game.hud
	var goal := Objectives.words("find_warden")
	_t.eq("without a machine's bar the goal line names the goal", hud.objective_reading().words, goal)
	hud.boss_plate = BossPlate.new()
	hud.mount_plate(hud.boss_plate)
	hud.boss_plate.bind(_crew)
	_t.eq("a machine not seen yet does not silence it", hud.objective_reading().words, goal)
	hud.boss_plate.watch(true, 0.0)
	_t.eq("beside a crew machine's bar it is silent", hud.objective_reading().words, "")
	game.world.activities.set_physics_process(false)
	var site = hud.edge_markers.unfinished_sites().filter(func(s): return s.rule.finishes != "trade")[0]
	site.started = true
	site.surge_live = true
	game.player.reset_to(site.global_position + Vector3.UP * 4.0)
	await physics_frame
	hud._process(0.2)
	hud.boss_plate.watch(true, 0.0)
	var said: Dictionary = hud.objective_reading()
	_t.check("a job that is running keeps its line", said.id == "find_activity" and said.words != "", str(said))
	site.done = true
	game.player.reset_to(Vector3(0.0, 40.0, 0.0))
	await physics_frame
	hud._process(0.2)
	hud.boss_plate.watch(true, 0.0)
	_t.eq("the job over, it is silent again", hud.objective_reading().words, "")
	hud.boss_plate.watch(false, BossPlate.SEEN_SECONDS + 0.1)
	_t.eq("with the bar gone it is back", hud.objective_reading().words, goal)
