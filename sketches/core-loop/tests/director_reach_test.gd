extends SceneTree
# guards: src/world/director.gd _over_a_wall

# No machine is placed where the world would remove it as it lands (director.gd _window_homes, LEAVE_M): on every
# park's pilot lines, ridden either way, each pack and each crew reinforcement lands well inside LEAVE_M of the ball.
# Where the only crew homes ahead by road are too far off, a pack is still placed in the same step.
# PLANT --plant-road-window -> [park_crown: with only far homes ahead, a pack is still placed at once]

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const MARGIN_M := 60.0
const STEP_M := 10.0

var t := T.new("director_reach_test")


class Watched extends "res://src/world/director.gd":
	# The planted fault: a home counts as ahead by road distance alone.
	var road_only := false

	func _init(seed_value: int) -> void:
		super(seed_value)

	func _window_homes(ball: Vector2, heading := Vector2.ZERO) -> Array[Dictionary]:
		if not road_only:
			return super(ball, heading)
		var out: Array[Dictionary] = []
		for home in homes:
			if _awake_ahead(home, ball, heading):
				out.append(home)
		return out

	func _awake_ahead(home: Dictionary, ball: Vector2, heading: Vector2) -> bool:
		var at := _home_at(home)
		return not home.broken and not home.dormant and _ahead(at, ball) and facing(heading, at - ball, HOME_CONE)

	# Whether crew homes are ahead by road from here, all of them further off than a pack is held.
	func only_far_homes(ball: Vector2, heading: Vector2) -> bool:
		var ahead := 0
		for home in homes:
			if not _awake_ahead(home, ball, heading):
				continue
			if _home_at(home).distance_to(ball) <= HOLD_M:
				return false
			ahead += 1
		return ahead > 0


func _initialize() -> void:
	var far_only := {}
	for row: Dictionary in ParkDefs.DEFS:
		far_only[String(row.map)] = _park(row)
	t.check("park_crown: some places have only far crew homes ahead", far_only.get("park_crown", 0) > 0, str(far_only))
	quit(t.verdict())


static func _staged(row: Dictionary) -> Watched:
	var d := Watched.new(3101)
	d.road_only = T.plant_active("--plant-road-window")
	d.author(row, ParkDefs)
	d.use_row(row)
	# The clock's packs alone: a horde and its rest hold them back by rules of their own.
	d.rhythm = null
	d.breathers = []
	# The rhythm of a horde holds packs back at its own times: where a pack lands is asked here, not when.
	d.rhythm = null
	d.play_rect = Rect2(-800.0, -800.0, 1600.0, 1600.0)
	# Every crew home awake, at a tier that reinforces.
	d.spike = true
	for home in d.homes:
		d.activate_home(String(home.id))
	return d


# Returns how many places along the lines had only far crew homes ahead.
func _park(row: Dictionary) -> int:
	var d := _staged(row)
	var map := String(row.map)
	var limit := Director.LEAVE_M - MARGIN_M
	var worst := 0.0
	var where := ""
	var placed := 0
	var housed := 0
	var far_only := 0
	var far_only_placed := 0
	for line: Array in Director.read_park(map).corridors.pilot_lines():
		for i in range(1, line.size()):
			var a: Vector2 = line[i - 1]
			var b: Vector2 = line[i]
			for k in maxi(1, int(a.distance_to(b) / STEP_M)):
				var ball := a.move_toward(b, k * STEP_M)
				for heading: Vector2 in [(b - a).normalized(), (a - b).normalized()]:
					var far := d.only_far_homes(ball, heading)
					d.arrivals.clear()
					for home in d.homes:
						d.set_home_timer(String(home.id), 0.0)
					d.home_reinforce_now(4, ball, heading, {})
					var queued: Array = d.arrivals.duplicate()
					d.arrivals.clear()
					# One whole interval, so the director's own timer sends a pack.
					d.advance(d.interval(), 0, ball, heading * 10.0, heading)
					if far:
						far_only += 1
						far_only_placed += int(not d.arrivals.is_empty())
					for arrival: Dictionary in queued + d.arrivals:
						placed += 1
						housed += int(arrival.has("home"))
						var off: float = (arrival.at as Vector2).distance_to(ball)
						if off > worst:
							worst = off
							where = "ball (%.0f, %.0f), %s at (%.0f, %.0f) home '%s'" % [ball.x, ball.y,
								Director.KIND_NAMES[arrival.kind], arrival.at.x, arrival.at.y, arrival.get("home", "")]
	t.check("%s: machines were placed, some at crew homes" % map, placed > 100 and (d.homes.is_empty() or housed > 0),
		"%d placed, %d at homes" % [placed, housed])
	t.check("%s: every machine lands within %.0f m of the ball" % [map, limit], worst <= limit,
		"furthest %.0f m: %s" % [worst, where])
	if far_only > 0:
		t.check("%s: with only far homes ahead, a pack is still placed at once" % map,
			far_only_placed >= far_only * 9 / 10, "%d of %d" % [far_only_placed, far_only])
	return far_only
