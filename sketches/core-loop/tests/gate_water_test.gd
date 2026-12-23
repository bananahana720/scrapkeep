extends SceneTree

# PLANT --plant-late-front -> [the front is at the foot when the sheet starts to carry]
# PLANT --plant-brown-ride -> [the first opening is never brown]
# PLANT --plant-dry-outlet -> [the water begins in the outlet]
# PLANT --plant-snap-shut -> [the wave still stands a third of the way through its fall]

# The water out of the first Warden's gate is drawn as it plays: it reaches the foot with the moment it carries, is brown
# only while the breakout hurts, and its face is the slope the ball rides on.

const Water := preload("res://src/presentation/gate_water.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Ground := preload("res://src/presentation/dam_ground.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]


func _initialize() -> void:
	var t := T.new("gate_water_test")
	var args := OS.get_cmdline_user_args()
	var late := 0.2 if "--plant-late-front" in args else 0.0
	var brown := 1 if "--plant-brown-ride" in args else 0
	t.near("the front is at the foot when the sheet starts to carry", Water.front_m(Count.COUNT - late), Count.RUN, 0.01)
	t.check("the gate has cracked open before the front comes", Water.gate_open(Count.COUNT - Water.RUNS_S + 0.1) > 0.1)
	t.near("the gate is all the way down soon after", Water.gate_open(Count.COUNT + 0.4), 1.0, 0.01)
	for rate: int in RATES:
		var count := Count.new()
		count.phase = 1 + brown
		var worst := 0.0
		var now := Water.Pour.new()
		var early := false
		var left := 0.0
		for i in 9 * rate:
			count.advance(1.0 / rate, 0.0)
			now.step(count.time, Water.runs(count), 1.0 / rate)
			if Water.runs(count):
				worst = maxf(worst, Water.hurts(count))
			early = early or (count.live() and now.dry > 0.0)
			left = maxf(left, now.dry)
		t.check("the first opening is never brown at %d Hz" % rate, worst == 0.0, str(worst))
		t.check("the water stands as long as it carries at %d Hz" % rate, not early)
		t.check("it has run dry before the next one at %d Hz" % rate, left > Water.YARD_DRIES_S, str(left))
	var hurting := Count.new()
	hurting.phase = 2
	hurting.time = Count.COUNT
	t.near("a breakout that hurts is brown", Water.hurts(hurting), 1.0, 0.01)
	hurting.time = Count.COUNT + Water.HURTS_S
	t.near("and clear again when it no longer does", Water.hurts(hurting), 0.0, 0.01)
	_sags(t, 0.4 if "--plant-snap-shut" in args else 1.0)
	_face(t)
	_outlet(t, 8.0 if "--plant-dry-outlet" in args else 0.0)
	quit(t.verdict())


# When the gate shuts, the wave hangs and then drops. It holds nobody then, so it is drawn round the ball the whole time.
func _sags(t, lasts: float) -> void:
	var water := Water.sheet_material()
	var count := Count.new()
	count.time = Count.COUNT + count.duration - 0.01
	var now := Water.Pour.new()
	now.step(count.time, true, 0.0)
	Water.pour(water, count, now)
	t.eq("a wave that carries is drawn whole", water.get_shader_parameter("spares"), 0.0)
	var stood: float = water.get_shader_parameter("upright")
	count.time += 0.02
	now.step(count.time, false, Water.DRIES_S / 3.0 / lasts)
	t.check("it is still drawn a third of the way through its fall", Water.pour(water, count, now))
	t.check("the wave still stands a third of the way through its fall", water.get_shader_parameter("upright") > stood * 0.8, str(water.get_shader_parameter("upright")))
	t.eq("a falling wave leaves the ball dry", water.get_shader_parameter("spares"), 1.0)
	now.step(count.time, false, Water.DRIES_S)
	t.check("then it is gone", not Water.pour(water, count, now) and water.get_shader_parameter("upright") <= 0.0)


# The rider is held on `top * u * u`. Only the last metres, where the yard's water lies over it, go lower.
func _face(t) -> void:
	var top := Count.RISE - 1.0
	var drawn: Array = Water.sheet(top, Count.SPAN * 2.0).surface_get_arrays(0)
	var off := 0.0
	var seen := 0
	var lowest_rim := -INF
	for i in drawn[Mesh.ARRAY_VERTEX].size():
		var p: Vector3 = drawn[Mesh.ARRAY_VERTEX][i]
		var u := p.z / Count.RUN
		if absf(p.x) <= Count.SPAN and p.z >= 6.0 and p.z <= Count.RUN:
			off = maxf(off, absf(p.y - top * u * u))
			seen += 1
		if absf(p.x) >= Count.SPAN + Water.FLANK_M - 0.01 or p.z >= Count.RUN + Water.BACK_M - 0.01:
			lowest_rim = maxf(lowest_rim, p.y)
	t.check("the drawn face is the slope that carries", seen > 100 and off < 0.02, "%d points, off by %.3f m" % [seen, off])
	t.check("its back and its sides reach under the ground", lowest_rim <= -1.0, str(lowest_rim))


# The gates stand at z 19. Behind them the outlet is 32 m wide and the dam's wall is dry.
func _outlet(t, short: float) -> void:
	var area := Ground.YARD
	area.size.y -= short
	var bed: Array = Water.yard(area, func(at: Vector3) -> Vector3: return at).surface_get_arrays(0)
	var wet_from := -INF
	var spilt := 0
	for i in bed[Mesh.ARRAY_VERTEX].size():
		var p: Vector3 = bed[Mesh.ARRAY_VERTEX][i]
		if (bed[Mesh.ARRAY_TEX_UV2][i] as Vector2).x > 0.1:
			wet_from = maxf(wet_from, p.z)
			spilt += int(p.z > 18.5 and absf(p.x) > 16.5)
	t.check("the water begins in the outlet", wet_from >= 22.0, str(wet_from))
	t.eq("and not beside it", spilt, 0)
