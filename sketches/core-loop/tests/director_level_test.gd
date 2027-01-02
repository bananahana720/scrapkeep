extends SceneTree

# Run: godot --headless --path sketches/core-loop --script res://tests/director_level_test.gd
# A group is not set down high over the ball, which would not meet it there, unless no other place is found. Asked on
# made-up ground, so that only the height decides, at balls along a park's pilot lines. A called horde is the exception:
# its first groups keep to the side it was called to, also where all the ground there is high. Its later groups do not.
# guards: src/world/director.gd spawn_spot _line_spot _out_of_reach _horde_spot

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")

# As high over the ball as a group may be set down: CLIMB_MOST_M of director.gd.
const CLIMB_M := 10.0
const ROLL_MS := 20.0

var t := T.new("director_level_test")


# Level ground that stands `rise` higher from `from_m` before the ball on, or everywhere further than that off it.
class Step:
	var base := 0.0
	var rise := 0.0
	var around := false
	var ball := Vector2.ZERO
	var heading := Vector2.RIGHT
	var from_m := 15.0

	func height(x: float, z: float) -> float:
		var off := Vector2(x, z) - ball
		var far := off.length() if around else off.dot(heading)
		return base + (rise if far > from_m else 0.0)


func _initialize() -> void:
	_high_ground()
	_called_horde()
	_later_groups()
	quit(t.verdict())


# The same draw at the same ball on level ground and with ground that rises: by `rise`, ahead of it or all around.
func _draw_on(row: Dictionary, ground: Step, ball: Vector2, seed_value: int, rise: float, around: bool) -> Vector2:
	var d := Director.new(seed_value)
	d.use_row(row)
	d.homes.clear()
	d.breathers = []
	d.play_rect = Rect2(-800.0, -800.0, 1600.0, 1600.0)
	d.terrain = ground
	ground.rise = rise
	ground.around = around
	return d.spawn_spot(ball, ground.heading * 20.0, ground.heading)


func _high_ground() -> void:
	var row: Dictionary = ParkDefs.DEFS.filter(func(r: Dictionary) -> bool: return String(r.map) == "park_pit")[0]
	var park: Dictionary = Director.read_park("park_pit")
	var map: RefCounted = park.map
	var corridors: Object = park.corridors
	var lines: Array = corridors.call(&"pilot_lines")
	var ground := Step.new()
	var below: float = map.call(&"sky_below")
	ground.base = maxf(below, 0.0) + 100.0
	var high := CLIMB_M + 5.0
	var balls := 0
	var found := 0
	var up := 0
	var low := 0
	var kept := 0
	for line: Array in lines:
		for i in range(1, line.size()):
			var a: Vector2 = line[i - 1]
			var b: Vector2 = line[i]
			for k in maxi(1, int(a.distance_to(b) / 40.0)):
				ground.ball = a.move_toward(b, k * 40.0)
				ground.heading = (b - a).normalized()
				balls += 1
				var level := _draw_on(row, ground, ground.ball, balls, 0.0, false)
				var spot := _draw_on(row, ground, ground.ball, balls, high, false)
				if spot != Vector2.INF:
					found += 1
					up += int(ground.height(spot.x, spot.y) > ground.base)
				low += int(level.is_finite() and _draw_on(row, ground, ground.ball, balls, CLIMB_M - 2.0, false) == level)
				kept += int(level.is_finite() and _draw_on(row, ground, ground.ball, balls, high, true) == level)
	var _a := t.check("high ground ahead: a group comes on the ball's level instead", balls > 50 and found * 10 >= balls * 9 and up * 50 <= found,
		"%d of %d found, %d of them up there" % [found, balls, up])
	var _b := t.check("ground a little higher is as good as level", low == balls, "%d of %d the same place" % [low, balls])
	var _c := t.check("with everything higher a group still comes, where it would have", kept == balls, "%d of %d the same place" % [kept, balls])


# Where the machines of a horde stand that a rolling ball called to a place ahead of it, on ground that rises by `rise`
# ahead of where the ball will be when they land. Empty when the call was not taken.
func _call_on(row: Dictionary, ground: Step, ball: Vector2, seed_value: int, rise: float) -> Array[Vector2]:
	var d := Director.new(seed_value)
	d.author(row, ParkDefs)
	d.use_row(row)
	d.homes.clear()
	d.breathers = []
	d.play_rect = Rect2(-800.0, -800.0, 1600.0, 1600.0)
	d.terrain = ground
	ground.rise = rise
	ground.around = false
	var spots: Array[Vector2] = []
	if not d.call_horde(ball + ground.heading * 400.0):
		return spots
	var _due := d.advance(1.0 / 60.0, 0, ball, ground.heading * ROLL_MS, ground.heading)
	for arrival: Dictionary in d.arrivals:
		var at: Vector2 = arrival.at
		spots.append(at)
	return spots


func _called_horde() -> void:
	var row: Dictionary = ParkDefs.DEFS.filter(func(r: Dictionary) -> bool: return String(r.map) == "park_pit")[0]
	var park: Dictionary = Director.read_park("park_pit")
	var map: RefCounted = park.map
	var corridors: Object = park.corridors
	var lines: Array = corridors.call(&"pilot_lines")
	var ground := Step.new()
	var below: float = map.call(&"sky_below")
	ground.base = maxf(below, 0.0) + 100.0
	# The cone ahead, and what a spot beside a pilot line and the spread of a group add to it at the nearest range.
	var widest := Director.AHEAD_CONE + atan2(Director.LINE_SIDE.y + 2.0 * Director.PACK_SPREAD, Director.LINE_AHEAD.x)
	var seeds := 0
	var asked := 0
	var ahead_of_all := 0
	var came := 0
	var up := 0
	var aside := 0
	for line: Array in lines:
		for i in range(1, line.size()):
			var a: Vector2 = line[i - 1]
			var b: Vector2 = line[i]
			for k in maxi(1, int(a.distance_to(b) / 40.0)):
				var ball := a.move_toward(b, k * 40.0)
				ground.heading = (b - a).normalized()
				var then := ball + ground.heading * ROLL_MS * (Rhythm.SIGN_S - Director.ARRIVAL)
				ground.ball = then
				seeds += 1
				var level := _call_on(row, ground, ball, seeds, 0.0)
				# Where level ground has room ahead for all of it; a wall or the sky may send a horde round anyway.
				if level.is_empty() or level.any(func(at: Vector2) -> bool: return absf(ground.heading.angle_to(at - then)) > widest):
					continue
				asked += 1
				ahead_of_all += level.size()
				for at: Vector2 in _call_on(row, ground, ball, seeds, CLIMB_M + 5.0):
					came += 1
					up += int(ground.height(at.x, at.y) > ground.base)
					aside += int(absf(ground.heading.angle_to(at - then)) > widest)
	var _a := t.check("a called horde with high ground ahead still comes from ahead", asked > 50 and came * 10 >= ahead_of_all * 9 and up * 10 >= came * 9 and aside * 50 <= came,
		"%d calls, %d machines of %d, %d up there, %d from beside or behind" % [asked, came, ahead_of_all, up, aside])


# Where the first machine of the next group of a horde stands, after its first groups came on level ground: at a ball that
# stays where it is, on ground that then rises by `rise`, ahead of it or all around. INF when no group came.
func _later_on(row: Dictionary, ground: Step, ball: Vector2, seed_value: int, rise: float, around: bool) -> Vector2:
	var d := Director.new(seed_value)
	d.author(row, ParkDefs)
	d.use_row(row)
	d.homes.clear()
	d.breathers = []
	d.play_rect = Rect2(-800.0, -800.0, 1600.0, 1600.0)
	d.terrain = ground
	ground.rise = 0.0
	ground.around = around
	if not d.call_horde(ball + ground.heading * 400.0):
		return Vector2.INF
	var _first := d.advance(1.0 / 60.0, 0, ball, ground.heading * ROLL_MS, ground.heading)
	ground.rise = rise
	for i in 30:
		d.arrivals.clear()
		var _due := d.advance(0.5, 0, ball, ground.heading * ROLL_MS, ground.heading)
		if not d.arrivals.is_empty():
			var at: Vector2 = d.arrivals[0].at
			return at
	return Vector2.INF


func _later_groups() -> void:
	var row: Dictionary = ParkDefs.DEFS.filter(func(r: Dictionary) -> bool: return String(r.map) == "park_pit")[0]
	var park: Dictionary = Director.read_park("park_pit")
	var map: RefCounted = park.map
	var corridors: Object = park.corridors
	var lines: Array = corridors.call(&"pilot_lines")
	var ground := Step.new()
	var below: float = map.call(&"sky_below")
	ground.base = maxf(below, 0.0) + 100.0
	var high := CLIMB_M + 5.0
	var asked := 0
	var came := 0
	var up := 0
	var seeds := 0
	var anyway := 0
	for line: Array in lines:
		for i in range(1, line.size()):
			var a: Vector2 = line[i - 1]
			var b: Vector2 = line[i]
			for k in maxi(1, int(a.distance_to(b) / 80.0)):
				ground.ball = a.move_toward(b, k * 80.0)
				ground.heading = (b - a).normalized()
				seeds += 1
				if not _later_on(row, ground, ground.ball, seeds, 0.0, false).is_finite():
					continue
				asked += 1
				var spot := _later_on(row, ground, ground.ball, seeds, high, false)
				if spot.is_finite():
					came += 1
					up += int(ground.height(spot.x, spot.y) > ground.base)
				anyway += int(_later_on(row, ground, ground.ball, seeds, high, true).is_finite())
	var _a := t.check("a later group of a horde comes on the ball's level, not high ahead of it", asked > 30 and came * 10 >= asked * 9 and up * 50 <= came,
		"%d of %d came, %d of them up there" % [came, asked, up])
	var _b := t.check("with everything higher a later group still comes", asked > 30 and anyway * 10 >= asked * 9, "%d of %d came" % [anyway, asked])
