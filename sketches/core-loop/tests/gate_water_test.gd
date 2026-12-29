extends SceneTree

# PLANT --plant-late-front -> [the front is at the foot when the sheet starts to carry]
# PLANT --plant-short-wash -> [stream, wave and wash end at the same place]
# PLANT --plant-dry-outlet -> [the water begins in the outlet]
# PLANT --plant-no-blow -> [after a blow the wave hangs for a moment]
# PLANT --plant-long-shut -> [a gate that shuts on its own leaves no ramp]
# PLANT --plant-straight -> [the yard's water ends in no straight line]
# PLANT --plant-short-shore -> [where the wave washes a ball along there is water]
# PLANT --plant-old-water -> [the stream is drawn from the gate to the run-up in every count]

# The water out of the first Warden's gate is drawn as it plays: it reaches the foot with the moment it carries, runs
# out as far as the stream before it and as far as it washes a ball along, and its face is the slope the ball rides on.

const Water := preload("res://src/presentation/gate_water.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Ground := preload("res://src/presentation/dam_ground.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
# The yard ends here: beyond it the last wave, which breaks 30 m farther out, has no water to wash with.
const RUNS_OUT := -94.0


# On dry ground the stream is drawn in every count, also when waves have gone over the yard before. What the shader draws
# lies between where the water ends and where it has run out. Without its own start the stream would be taken for that
# old water, which has left: --plant-old-water.
func _every_stream(t, rate: int) -> void:
	var water := ShaderMaterial.new()
	var count := Count.new()
	var now := Water.Pour.new()
	var foot := Vector3(0.0, 0.0, -Count.RUN - 12.0)
	var out := Ground.YARD.end.y - foot.z
	var drawn := func(x: float) -> bool:
		return water.get_shader_parameter("front") > x and water.get_shader_parameter("tail") + Water.THINS_M <= x
	var seen := {}
	var too_soon := 0
	for i in 56 * rate:
		count.advance(1.0 / rate, 0.0)
		now.step(count.time, Water.runs(count), count.phase, 1.0 / rate)
		if "--plant-old-water" in OS.get_cmdline_user_args() and count.turns > 0:
			now.flowed = 0.0
		var there: bool = Water.flow(water, count, now, foot, Ground.YARD.end.y, false)
		if count.time > 2.1 and count.time < 2.2:
			seen[count.turns] = seen.get(count.turns, true) and there and drawn.call(1.0) and drawn.call(out) and drawn.call(out + Count.REACH - 2.0)
		too_soon += int(count.time < 0.0 and now.dry >= Water.YARD_DRIES_S and drawn.call(out))
	t.check("the stream is drawn from the gate to the run-up in every count, at %d Hz" % rate, seen.size() >= 4 and seen.values().all(func(one): return one), str(seen))
	t.eq("and none lies there between the counts, at %d Hz" % rate, too_soon, 0)


func _initialize() -> void:
	var t := T.new("gate_water_test")
	var args := OS.get_cmdline_user_args()
	var late := 0.2 if "--plant-late-front" in args else 0.0
	t.near("the front is at the foot when the sheet starts to carry", Water.front_m(Count.COUNT - late), Count.RUN, 0.01)
	t.check("the gate has cracked open before the front comes", Water.gate_open(Count.COUNT - Water.RUNS_S + 0.1) > 0.1)
	t.near("the gate is all the way down soon after", Water.gate_open(Count.COUNT + 0.4), 1.0, 0.01)
	for rate: int in RATES:
		_every_stream(t, rate)
		var count := Count.new()
		var now := Water.Pour.new()
		var early := false
		var left := 0.0
		for i in 9 * rate:
			count.advance(1.0 / rate, 0.0)
			now.step(count.time, Water.runs(count), count.phase, 1.0 / rate)
			early = early or (count.live() and now.dry > 0.0)
			left = maxf(left, now.dry)
		t.check("the water stands as long as it carries at %d Hz" % rate, not early)
		t.check("it has run dry before the next one at %d Hz" % rate, left > Water.YARD_DRIES_S, str(left))
	var beat := Count.new()
	var swells := []
	for time: float in [-0.5, 0.5, 1.5, 2.5, 3.5]:
		beat.time = time
		swells.append(Water.swell(beat, 72.0))
	t.check("a swell runs down the stream with each lamp, higher every time, and none without one", swells[0].y == 0.0 and swells[4].y == 0.0
		and swells[1].y > 0.2 and swells[2].y > swells[1].y + 0.2 and swells[3].y > swells[2].y + 0.2
		and swells.slice(1, 4).all(func(swell: Vector2) -> bool: return is_equal_approx(swell.x, (72.0 + Count.REACH) * 0.5)), str(swells))
	_one_end(t, 6.0 if "--plant-short-wash" in args else 0.0)
	_shuts(t, "--plant-no-blow" in args, "--plant-long-shut" in args)
	_face(t)
	_outlet(t, 8.0 if "--plant-dry-outlet" in args else 0.0)
	_shore(t, "--plant-straight" in args, "--plant-short-shore" in args)
	quit(t.verdict())


# What a player sees run down the lane, what they see break, and what takes a ball along have one end. The wave lies low there.
func _one_end(t, short: float) -> void:
	var foot := Vector3(0.0, 0.0, -Count.RUN - 12.0)
	var out := Ground.YARD.end.y - foot.z
	for rate: int in RATES:
		for phase in [1, 2]:
			var water := ShaderMaterial.new()
			var count := Count.new()
			count.phase = phase
			var now := Water.Pour.new()
			var ends := {"stream": 0.0, "wave": 0.0, "wash": 0.0}
			var tall := []
			for i in 6 * rate - 1:
				count.advance(1.0 / rate, 0.0)
				now.step(count.time, Water.runs(count), count.phase, 1.0 / rate)
				Water.flow(water, count, now, foot, Ground.YARD.end.y, false)
				if count.live():
					ends.wave = water.get_shader_parameter("wave") - out
					tall.append(water.get_shader_parameter("lip_m"))
					for far in range(0, 80):
						if Count.washes(count.time - Count.COUNT, far, Vector3.ZERO, Vector3.ZERO) != Vector3.ZERO:
							ends.wash = maxf(ends.wash, far - short)
				else:
					ends.stream = maxf(ends.stream, Water.stream_m(now, out) - out)
			var label := "%d Hz, part %d: " % [rate, phase]
			t.check(label + "stream, wave and wash end at the same place", ends.values().all(func(end: float) -> bool: return absf(end - Count.REACH) <= 2.0), str(ends))
			t.check(label + "the wave is high while it runs and low where it ends", tall[int(rate * 0.5)] > 0.4 and tall[-1] < 0.1, str([tall[int(rate * 0.5)], tall[-1]]))


# After a blow the wave hangs and then drops, the rider is past it. A gate that shuts on its own takes it down at once: it
# carries nobody any more and may not look as if it did. Both ways it is drawn round the ball.
func _shuts(t, no_blow: bool, long_shut: bool) -> void:
	for rate: int in RATES:
		for blow: bool in [true, false]:
			var water := Water.sheet_material()
			var count := Count.new()
			var now := Water.Pour.new()
			count.time = Count.COUNT + 1.0
			now.step(count.time, Water.runs(count), count.phase, 1.0 / rate)
			Water.pour(water, count, now)
			t.eq("a wave that carries is drawn whole at %d Hz" % rate, water.get_shader_parameter("spares"), 0.0)
			if (blow and not no_blow) or (long_shut and not blow):
				count.lose_chunk()
			else:
				count.time = Count.COUNT + count.duration
				count.advance(1.0 / rate, 0.0)
			t.check("the gate has shut at %d Hz" % rate, not Water.runs(count))
			var stood := {}
			var gone := INF
			for i in 2 * rate:
				count.advance(1.0 / rate, 0.0)
				now.step(count.time, Water.runs(count), count.phase, 1.0 / rate)
				var drawn := Water.pour(water, count, now)
				if drawn and water.get_shader_parameter("spares") != 1.0:
					t.check("a falling wave leaves the ball dry at %d Hz" % rate, false)
				stood[i + 1] = water.get_shader_parameter("upright") if drawn else 0.0
				if not drawn and gone == INF:
					gone = (i + 1.0) / rate
			if blow:
				t.check("after a blow the wave hangs for a moment at %d Hz" % rate, stood[int(0.3 * rate)] > 0.9, str(stood[int(0.3 * rate)]))
				t.near("and is gone after a good second at %d Hz" % rate, gone, 1.2, 0.03)
			else:
				t.check("a gate that shuts on its own leaves no ramp at %d Hz" % rate, stood[int(0.3 * rate)] < 0.35, str(stood[int(0.3 * rate)]))
				t.near("and its wave is gone in half a second at %d Hz" % rate, gone, 0.45, 0.03)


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


# The yard's water ends in a wandering line inside its bed, round at the far end, and it lies wherever the wave takes a ball along.
func _shore(t, straight: bool, short: bool) -> void:
	var bed: Array = Water.yard(Ground.YARD, func(at: Vector3) -> Vector3: return at).surface_get_arrays(0)
	# The shader's fine noise moves the edge by up to 1.9 m more.
	var ends := {}
	var spills := 0
	var dry := 0
	var washed := 0
	for i in bed[Mesh.ARRAY_VERTEX].size():
		var p: Vector3 = bed[Mesh.ARRAY_VERTEX][i]
		var inside: float = (bed[Mesh.ARRAY_TEX_UV2][i] as Vector2).y - (6.0 if short else 0.0)
		if straight:
			inside = Ground.YARD.end.x - absf(p.x) - 2.0
		if inside > 0.0 and p.x > 0.0 and p.z < 0.0:
			ends[snappedf(p.z, 0.1)] = maxf(ends.get(snappedf(p.z, 0.1), 0.0), p.x + inside)
		if (absf(p.x) > Ground.YARD.end.x - 0.1 or p.z < Ground.YARD.position.y + 0.1) and inside > -Water.WET_M - 1.9:
			spills += 1
		for phase in 2:
			var foot := Vector3(0.0, 0.0, -Count.RUN - (12.0 if phase == 0 else 42.0))
			for lane in [-1, 0, 1]:
				var off := foot.z - p.z
				if absf(p.x - Count.PITCH * lane) <= Count.SPAN and off >= 0.0 and off <= Count.REACH and p.z > RUNS_OUT:
					washed += 1
					dry += int(inside < 1.9)
	var shore := Water.Shore.new(Ground.YARD, func(at: Vector3) -> Vector3: return at)
	t.check("whoever asks hears the same edge", shore.wets(Vector3(20.0, 0.0, -50.0)) and not shore.wets(Vector3(41.0, 0.0, -20.0)) and not shore.wets(Vector3(41.0, 0.0, -112.0)))
	var middle: Array = ends.keys().filter(func(z): return z > -90.0 and z < -10.0).map(func(z): return ends[z])
	t.check("the yard's water ends in no straight line", middle.max() - middle.min() > 3.0, "%.1f to %.1f m" % [middle.min(), middle.max()])
	t.eq("it ends before its bed does, wet sand and all", spills, 0)
	t.check("where the wave washes a ball along there is water", washed > 50 and dry == 0, "%d of %d dry" % [dry, washed])
