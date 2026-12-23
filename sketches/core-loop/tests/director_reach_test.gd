extends SceneTree

# No machine is placed where the world would remove it as it lands (director.gd _window_homes, LEAVE_M): on every
# park's pilot lines, ridden either way, each pack and each crew reinforcement lands well inside LEAVE_M of the ball.
# Where the only crew homes ahead by road are too far off, the line or flank places the pack in the same call.
# PLANT --plant-road-window -> [park_crown: every machine lands within 200 m of the ball]

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const MARGIN_M := 60.0
const STEP_M := 10.0

var t := T.new("director_reach_test")


# The planted fault: a home counts as ahead by road distance alone.
class RoadWindow extends "res://src/world/director.gd":
	func _init(seed_value: int) -> void:
		super(seed_value)

	func _window_homes(ball: Vector2, heading := Vector2.ZERO) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for home in homes:
			var at := _home_at(home)
			if not home.broken and not home.dormant and _ahead(at, ball) and facing(heading, at - ball, HOME_CONE):
				out.append(home)
		return out


func _initialize() -> void:
	var far_only := {}
	for row: Dictionary in ParkDefs.DEFS:
		far_only[String(row.map)] = _park(row)
	t.check("park_crown: some places have only far crew homes ahead", far_only.get("park_crown", 0) > 0, str(far_only))
	quit(t.verdict())


static func _staged(row: Dictionary) -> Director:
	var d: Director = RoadWindow.new(3101) if T.plant_active("--plant-road-window") else Director.new(3101)
	d.author(row, ParkDefs)
	d.use_row(row)
	d.breathers = []
	d.play_rect = Rect2(-800.0, -800.0, 1600.0, 1600.0)
	# Every crew home awake and due, at a tier that reinforces.
	d.spike = true
	for home in d.homes:
		d.activate_home(String(home.id))
	return d


# Whether crew homes are ahead by road from here, all of them further off than a pack is held.
static func _only_far_homes(d: Director, ball: Vector2, heading: Vector2) -> bool:
	var ahead := 0
	for home in d.homes:
		var at: Vector2 = d._home_at(home)
		if home.broken or home.dormant or not d._ahead(at, ball) or not Director.facing(heading, at - ball, Director.HOME_CONE):
			continue
		if at.distance_to(ball) <= Director.HOLD_M:
			return false
		ahead += 1
	return ahead > 0


# Returns how many places along the lines had only far homes ahead.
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
	for line: Array in d._corridors.pilot_lines():
		for i in range(1, line.size()):
			var a: Vector2 = line[i - 1]
			var b: Vector2 = line[i]
			for k in maxi(1, int(a.distance_to(b) / STEP_M)):
				var ball := a.move_toward(b, k * STEP_M)
				for heading: Vector2 in [(b - a).normalized(), (a - b).normalized()]:
					d.arrivals.clear()
					var far := _only_far_homes(d, ball, heading)
					var at := d.spawn_spot(ball, heading * 10.0, heading)
					if at != Vector2.INF:
						d._place_pack(at, ["chaser", "lobber"], ball, false, 8)
					if far:
						far_only += 1
						far_only_placed += int(not d.arrivals.is_empty())
					for home in d.homes:
						d.set_home_timer(String(home.id), 0.0)
					d.home_reinforce_now(4, ball, heading, {})
					for arrival: Dictionary in d.arrivals:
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
		t.check("%s: with only far homes ahead, the pack is placed at once elsewhere" % map,
			far_only_placed >= far_only * 9 / 10, "%d of %d" % [far_only_placed, far_only])
	return far_only
