extends SceneTree

# The round bank in the Flume's drum, read from the park's own row.
#   floor   level out to where the bank starts, also where the boarded gate's ramp lands a ball
#   ride    a ball that rolls round freely at swing speed finds a height on the bank that carries it, inside the walls
#   smooth  no step or crease on the way up, and never steeper than the row says
#   stay    thrown up the bank at 35 m/s in any direction but the way out, a ball meets the wall below its edge
#   in      a ball that comes straight from the park drops onto the bank, well short of the drum's whole depth
#   out     the floor where the gate's leaves lie stays level, and the bank runs out softly beside it
#   others  a pit without a bank keeps its flat floor

const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const T := preload("res://tests/support/t.gd")

const GRAVITY := 26.0
const SWING_SPEED := 24.0
const WALL_M := 40.0
const FASTEST := 35.0
const BALL_M := 1.0
const LANDINGS := [Vector2(217, 457), Vector2(214, 471)]
const ARRIVAL := [Vector2(145, 342), Vector2(230, 480)]

var _t := T.new("flume_drum_bank_test")


func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))
	var row: Dictionary = data["park_rows"].filter(func(r: Dictionary) -> bool: return r["id"] == "head_house_drum")[0]
	var drum := ParkStamps.frame(row)
	var bank: Dictionary = row["bank"]
	var middle: Vector2 = drum["at"]
	var depth: float = drum["height"]
	for degrees in range(0, 360, 5):
		var edge := middle + Vector2.from_angle(deg_to_rad(degrees)) * float(bank["flat_m"])
		_t.near("level floor at %d degrees" % degrees, ParkStamps.offset(drum, edge.x, edge.y), -depth, 0.001)
	for at: Vector2 in LANDINGS:
		_t.near("level where the ramp lands a ball, %s" % at, ParkStamps.offset(drum, at.x, at.y), -depth, 0.001)

	# West, away from the way out.
	var carried := false
	var before := -depth
	var tilt := 0.0
	var radius := float(bank["flat_m"])
	while radius < WALL_M - 1.0:
		radius += 0.5
		var here := ParkStamps.offset(drum, middle.x - radius, middle.y)
		var slope := (here - before) / 0.5
		_t.check("the bank only climbs, %.1f m out" % radius, slope >= tilt - 0.001 and slope <= float(bank["slope"]) + 0.001,
				"slope %.3f after %.3f" % [slope, tilt])
		_t.check("no crease %.1f m out" % radius, slope - tilt < 0.06, "slope %.3f after %.3f" % [slope, tilt])
		if slope * GRAVITY >= SWING_SPEED * SWING_SPEED / radius:
			carried = true
		before = here
		tilt = slope
	_t.check("a free ball at %.0f m/s is carried round inside the walls" % SWING_SPEED, carried)

	for degrees in range(28, 312, 4):
		var heading := Vector2.from_angle(deg_to_rad(degrees))
		var high := _height_at_wall(drum, middle, heading)
		_t.check("thrown up the bank at %d degrees, the ball stays in" % degrees, high + BALL_M < 0.0, "%.2f m from the edge" % high)

	var way: Vector2 = (ARRIVAL[1] - ARRIVAL[0]).normalized()
	var at: Vector2 = ARRIVAL[0]
	while not ParkStamps.inside(drum, at.x, at.y):
		at += way * 0.25
	var drop := -ParkStamps.offset(drum, at.x, at.y)
	_t.check("the straight way in rolls onto the bank", drop > 0.0 and drop < depth * 0.65, "%.2f m down at %s" % [drop, at])

	for z in range(445, 497, 3):
		for x: float in [264.0, 269.5]:
			_t.near("level where the gate's leaves lie, x %.1f z %d" % [x, z], ParkStamps.offset(drum, x, z), -depth, 0.05)
	var last := NAN
	for degrees in range(-75, 55):
		var side := middle + Vector2.from_angle(deg_to_rad(degrees)) * 38.0
		var here := ParkStamps.offset(drum, side.x, side.y)
		if not is_nan(last):
			_t.check("the bank runs out softly at %d degrees" % degrees, absf(here - last) / (38.0 * deg_to_rad(1.0)) < 0.35,
					"%.2f after %.2f" % [here, last])
		last = here

	var plain: Dictionary = row.duplicate()
	plain.erase("bank")
	_t.near("a pit without a bank stays flat", ParkStamps.offset(ParkStamps.frame(plain), middle.x - 38.0, middle.y), -depth, 0.0)
	quit(_t.verdict())


# How high above the drum's edge a ball is when it meets the wall. It rolls out from the foot of the bank at FASTEST
# without any loss and leaves the ground wherever the slope falls away under it.
func _height_at_wall(drum: Dictionary, middle: Vector2, heading: Vector2) -> float:
	const STEP := 0.05
	var out := 28.0
	var y := -float(drum["height"])
	var foot := y
	var slope := 0.0
	var speed_out := FASTEST
	var rise := 0.0
	while true:
		var next := middle + heading * (out + STEP)
		if not ParkStamps.inside(drum, next.x, next.y):
			return y
		var ground := ParkStamps.offset(drum, next.x, next.y)
		var dt := STEP / speed_out
		var flying := y + rise * dt - 0.5 * GRAVITY * dt * dt
		if flying > ground:
			y = flying
			rise -= GRAVITY * dt
		else:
			slope = maxf(0.0, (ground - y) / STEP)
			y = ground
			var left := sqrt(maxf(1.0, FASTEST * FASTEST - 2.0 * GRAVITY * (y - foot)))
			speed_out = left / sqrt(1.0 + slope * slope)
			rise = speed_out * slope
		out += STEP
	return y
