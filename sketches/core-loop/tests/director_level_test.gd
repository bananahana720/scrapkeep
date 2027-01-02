extends SceneTree

# Run: godot --headless --path sketches/core-loop --script res://tests/director_level_test.gd
# A group is not set down high over the ball, which would not meet it there, unless no other place is found. Asked on
# made-up ground, so that only the height decides, at balls along a park's pilot lines.
# guards: src/world/director.gd spawn_spot _line_spot _out_of_reach

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

# As high over the ball as a group may be set down: CLIMB_MOST_M of director.gd.
const CLIMB_M := 10.0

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
				low += int(_draw_on(row, ground, ground.ball, balls, CLIMB_M - 2.0, false) == level)
				kept += int(_draw_on(row, ground, ground.ball, balls, high, true) == level)
	var _a := t.check("high ground ahead: a group comes on the ball's level instead", balls > 50 and found * 10 >= balls * 9 and up * 50 <= found,
		"%d of %d found, %d of them up there" % [found, balls, up])
	var _b := t.check("ground a little higher is as good as level", low == balls, "%d of %d the same place" % [low, balls])
	var _c := t.check("with everything higher a group still comes, where it would have", kept == balls, "%d of %d the same place" % [kept, balls])
