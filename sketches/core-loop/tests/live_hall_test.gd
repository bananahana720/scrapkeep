extends SceneTree

# The Dam's powerhouse hall on the real park, driven with real inputs only (tools/support/hall_drive.gd):
#  - lanes: from three lanes at four speeds, a hands-off ball at cruise speed or better leaves the wide wall no slower
#    than it came in, and the table is printed;
#  - slow: a ball that enters too slow for the wall and only holds forward still leaves the hall, whether or not the
#    driver turns the view, and a low wall beside the way out keeps such a ball inside;
#  - dead corners: a ball that starts beside the door's post, or comes in from the yard, also gets in and out;
#  - hands: on both walls the same entry with different hands gives different exits, and the narrow wall pays the driver
#    who steers to stay on its strip;
#  - contact: with its surface standing still the same wall gives no speed, so the carry comes from touching it;
#  - boiler: only a ball at 27 m/s or more bursts it, and the burst throws the ball out over the tailrace;
#  - glass: a ball rolling onto the skylight drops through it;
#  - jet: it hurts a slow ball once per blast and never a fast one.
#  - sight: a part of the wheel between the lens and the ball thins out, the others stay solid, and it comes back;
# Planted: a band out of order, an unknown wall and a boiler with no piece must each fail the park schema.

const HallDrive := preload("res://tools/support/hall_drive.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const LiveHall := preload("res://src/world/park/live_hall.gd")
const LiveHallView := preload("res://src/world/park/live_hall_view.gd")
const ReliefJet := preload("res://src/world/park/relief_jet.gd")
const T := preload("res://tests/support/t.gd")

const PARK := "res://src/world/park/park_dam.json"
const LANES := [131.0, 133.5, 136.0]
const LANE_SLACK := 1.0
const SPEEDS := [32.0, 36.0, 40.0, 46.0]
# Slow entries by either door: x, m/s and degrees west of straight in.
const SLOW := [[132.0, 18.0, 0.0], [136.0, 22.0, 0.0], [135.5, 16.0, 25.0], [105.0, 16.0, 0.0], [107.0, 22.0, 0.0]]
# Each of these ends in the corner behind the boiler when a wall stands beside the way out.
const TRAPPED := [[130.0, 18.0, 0.0], [132.0, 18.0, 0.0], [132.0, 12.0, 0.0]]
const OUTSIDE_X := 92.0
const NARROW_LANES := [131.0, 132.0, 133.0, 133.5, 134.0, 134.5, 135.0, 136.0, 137.0]
const BY_THE_POST := [[129.0, 14.0, 0.0], [129.5, 14.0, 12.0], [137.5, 14.0, 0.0]]
# Start, aim and m/s: along the tailrace from the west and from the Warden's side.
const FROM_THE_YARD := [[Vector2(40, 535), Vector2(100, 530), 14.0], [Vector2(20, 552), Vector2(100, 543), 14.0], [Vector2(20, 560), Vector2(100, 547), 24.0]]

var _t := T.new("live_hall_test")
var _drive := HallDrive.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_schema()
	_jet()
	_sight()
	await _drive.boot(self)
	await _lanes()
	await _slow()
	await _dead_corners()
	await _hands()
	await _contact()
	await _boiler()
	await _glass()
	HallDrive.StageLocks.active = true
	quit(_t.verdict())


func _schema() -> void:
	var park: Dictionary = ParkSchema.read_file(PARK).data
	_t.check("the hall row passes the park schema", _hall_errors(park).is_empty(), str(_hall_errors(park)))
	var planted: Dictionary = park.duplicate(true)
	planted.hall_rows[0].live_wall = "none_such"
	_t.check("planted: an unknown live wall fails", not _hall_errors(planted).is_empty())
	planted = park.duplicate(true)
	(planted.hall_rows[0].live_walls[0].bands as Array).reverse()
	_t.check("planted: bands out of order fail", not _hall_errors(planted).is_empty())
	planted = park.duplicate(true)
	planted.hall_rows[0].boiler.piece = "none_such"
	_t.check("planted: a boiler with no breakable piece fails", not _hall_errors(planted).is_empty())
	planted = park.duplicate(true)
	planted.hall_rows[0].shell[0].carry = [0, 24]
	_t.check("planted: a wall that carries with no grip fails", not _hall_errors(planted).is_empty())
	planted = park.duplicate(true)
	planted.hall_rows[0].open_ground = [[95, 490, 0, 10]]
	_t.check("planted: open ground with no width fails", not _hall_errors(planted).is_empty())
	var before_the_way_out := Vector2(95.0, 495.0)
	_t.check("no tree may stand before the west way out", LiveHall.covers(park.hall_rows[0], before_the_way_out))
	planted.hall_rows[0].open_ground = []
	_t.check("planted: without open ground one may", not LiveHall.covers(planted.hall_rows[0], before_the_way_out))


static func _hall_errors(park: Dictionary) -> Array:
	return ParkSchema.validate(park).filter(func(e: Dictionary) -> bool: return e.id == park.hall_rows[0].id)


class Purse extends RefCounted:
	var stage := 1
	var lost := 0

	func lose_scrap(amount: int, _at: Vector3, _cause: String) -> int:
		lost += amount
		return amount


func _jet() -> void:
	var ticks := float(Engine.physics_ticks_per_second)
	var row: Dictionary = (ParkSchema.read_file(PARK).data as Dictionary).hall_rows[0].jet
	for case in [[float(row.harmless_mps) - 1.0, 2], [float(row.harmless_mps), 0]]:
		var jet := ReliefJet.new()
		root.add_child(jet)
		jet.build(row)
		var purse := Purse.new()
		var at := jet.box.get_center()
		var warned := 0.0
		for i in int(float(row.every_s) * 2.0 * ticks):
			jet.step(1.0 / ticks, at, Vector3(0.0, 0.0, case[0]), purse)
			if jet.phase() == ReliefJet.WARN and purse.lost == 0:
				warned += 1.0 / ticks
		_t.eq("a ball at %d m/s in the jet for two beats is hurt %d times" % [case[0], case[1]], purse.lost, int(row.damage) * int(case[1]))
		_t.check("the whistle comes first, for its full length", warned >= float(row.warn_s) - 0.05, "%.2f s" % warned)
		jet.free()


# The lens stands above and before the wheel's rim, the ball under it, as on the way in from the roof.
func _sight() -> void:
	var row: Dictionary = (ParkSchema.read_file(PARK).data as Dictionary).hall_rows[0]
	var jet := ReliefJet.new()
	var view := LiveHallView.new()
	root.add_child(jet)
	root.add_child(view)
	jet.build(row.jet)
	view.build(row, jet)
	var rim := Vector3(float(row.turbine.at[0]) + float(row.turbine.across_m) * 0.4, float(row.turbine.floor_m), float(row.turbine.at[1]))
	var ball := rim + Vector3(0.0, -2.0, 1.5)
	_t.eq("a blade between the lens and the ball thins out, and only that blade", view.clear_sight(rim + Vector3(0.0, 9.0, -1.5), ball), 1)
	_t.eq("a lens on the ball's own side thins nothing", view.clear_sight(ball + Vector3(4.0, 0.0, 6.0), ball), 0)
	view.free()
	jet.free()


func _lanes() -> void:
	for x: float in LANES:
		for v: float in SPEEDS:
			var r := await _door("wide", x, v, "forward")
			_t.check("wide wall, lane x %.1f at %d m/s, hands off: leaves the hall no slower than it came in" % [x, v],
				r.mouth >= r["in"] - LANE_SLACK, _line(r))


func _slow() -> void:
	for lane: Array in SLOW:
		for still_view in [false, true]:
			await _drive.fresh(self, "wide")
			var r := await _slow_door(lane, still_view)
			_t.check("lane x %.1f at %d m/s and %d degrees west, forward only%s: gets out of the hall" % (lane + [", view never turned" if still_view else ""]),
				r.end.x <= OUTSIDE_X, "%s, end %s" % [_line(r), r.end.round()])
	var kept := []
	for lane: Array in TRAPPED:
		await _drive.fresh(self, "wide")
		_wall_beside_the_way_out()
		var r := await _slow_door(lane, false)
		if r.end.x > OUTSIDE_X:
			kept.append(r.end.round())
	_t.check("planted: a low wall north of the shutters keeps such a ball inside", not kept.is_empty(), str(kept))


func _wall_beside_the_way_out() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1.2, 4.0, 22.0)
	wall.add_child(shape)
	_drive.hall.add_child(wall)
	wall.position = Vector3(99.4, 2.0, 530.0)
	wall.physics_material_override = PhysicsMaterial.new()
	wall.physics_material_override.friction = 0.05


func _slow_door(lane: Array, still_view: bool) -> Dictionary:
	return await _drive.from_door(self, lane[0], lane[1], "forward",
		{"west_deg": lane[2], "stop_x": OUTSIDE_X, "limit_s": 14.0, "still_view": still_view})


func _hands() -> void:
	var wide := {}
	for hands in ["forward", "late climb", "brake"]:
		wide[hands] = await _door("wide", 134.0, 40.0, hands)
		_t.check("wide wall, hands %s: drive finished" % hands, wide[hands]["in"] > 30.0, _line(wide[hands]))
	_t.check("riding higher on the wide wall leaves it faster", wide["late climb"].mouth >= wide.forward.mouth + 5.0)
	_t.check("the brake works on the wall", wide.brake.mouth < wide.forward.mouth - 15.0)
	# With no steering the ball leaves the strip on a knife edge, at one speed or another some 15 m/s apart, so the whole
	# door counts.
	var loose := 0.0
	var steered := 0.0
	var lines := []
	for x: float in NARROW_LANES:
		for hands in ["forward", "follow"]:
			var r := await _door("narrow", x, 40.0, hands)
			lines.append(_line(r))
			if hands == "follow":
				steered += r.mouth / NARROW_LANES.size()
			else:
				loose += r.mouth / NARROW_LANES.size()
	_t.check("steering to stay on the narrow strip pays 10 m/s or more over the whole door", steered >= loose + 10.0,
		"steered %.1f, loose %.1f: %s" % [steered, loose, " | ".join(lines)])


# Places where a ball that only holds forward used to stop dead: the front wall beside the east door, the corner behind
# the boiler and the gap behind the live wall.
func _dead_corners() -> void:
	for lane: Array in BY_THE_POST:
		await _drive.fresh(self, "wide")
		var r := await _slow_door(lane, false)
		_t.check("lane x %.1f at %d m/s and %d degrees west, beside the door's post: goes in and gets out" % lane, r.end.x <= OUTSIDE_X,
			"%s, end %s" % [_line(r), r.end.round()])
	for start: Array in FROM_THE_YARD:
		await _drive.fresh(self, "wide")
		var r := await _drive.through(self, start[0], start[1], start[2], "forward", {"limit_s": 16.0})
		_t.check("from the yard at %s towards %s at %d m/s: goes in and gets out" % start, r.left > 0.0,
			"in %.0f left %.0f end %s" % [r.went_in, r.left, r.end.round()])


func _contact() -> void:
	var moving := await _door("wide", 134.0, 40.0, "late climb")
	await _drive.fresh(self, "wide")
	for body in _drive.hall.wall().find_children("*", "StaticBody3D", true, false):
		body.constant_linear_velocity = Vector3.ZERO
		body.constant_angular_velocity = Vector3.ZERO
	var still := await _drive.from_door(self, 134.0, 40.0, "late climb", {"stop_x": 55.0, "limit_s": 5.0})
	_t.check("the same wall standing still adds no speed", still.top_mps <= still["in"] + 2.0 and moving.mouth > still.mouth + 10.0,
		"%s | %s" % [_line(moving), _line(still)])


func _boiler() -> void:
	var slow := await _door("wide", 105.0, 24.0, "forward")
	_t.check("a ball at 24 m/s bounces off the boiler", not _broke("hall_boiler"), _line(slow))
	for v: float in [34.0, 40.0, 46.0]:
		var r := await _door("wide", 105.0, v, "forward")
		_t.check("a ball at %d m/s bursts it and flies out over the tailrace at 40 m/s or more" % v,
			_broke("hall_boiler") and r.way_out >= 40.0 and r.way_out_m >= 15.0, _line(r))


func _glass() -> void:
	for lane: Array in [[117.0, 37.0], [117.0, 47.0], [121.0, 42.0], [125.0, 37.0], [125.0, 47.0]]:
		await _drive.fresh(self, "wide")
		var r := await _drive.from_stair(self, lane[0], lane[1], "forward", {"stop_x": 98.0, "limit_s": 9.0})
		_t.check("a ball up the stair at x %d and %d m/s falls through the skylight and leaves no slower than it reached the roof" % lane,
			r["in"] > 0.0 and r.mouth >= r["in"], _line(r))


func _door(wall: String, x: float, v: float, hands: String) -> Dictionary:
	await _drive.fresh(self, wall)
	return await _drive.from_door(self, x, v, hands, {"stop_x": 55.0, "limit_s": 5.0})


func _broke(id: String) -> bool:
	return _drive.game.ctx.destructibles.state_of(id) == "shattered"


static func _line(r: Dictionary) -> String:
	return "in %.0f turn %.0f mouth %.0f at %.1f m, x60 %.0f, centre %.0f, %.1f s" % [r["in"], r.turn, r.mouth, r.mouth_m, r.way_out, r.centre, r.seconds]
