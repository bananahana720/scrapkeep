extends RefCounted

# The water out of the first Warden's gate, and what runs on from it through the yard. It is the way up to the drum, so it
# is the clear river and never looks like a flood. river_shade.gdshader draws both. Its front reaches the foot of the sheet with
# the moment the sheet carries a ball. Where that moment hurts, the front is brown until it no longer does.

const RIVER := preload("res://src/world/park/river_shade.gdshader")
const LEAK := preload("res://src/world/trough_fall.gdshader")
const Count := preload("res://src/combat/dam_count.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

# Seconds the front takes down the sheet, and the wave takes to go when the gate shuts on its own. It carries nobody from
# then on, so it may not stand there like a ramp. After a blow the rider is past it, and it hangs before it drops.
const RUNS_S := 0.7
const SHUTS_S := 0.45
const STRUCK_S := 1.2
# After the last blow the wave takes this long to sink.
const SINKS_S := 0.8
const HURTS_S := 0.5
# How far the run-off gets through the yard, and how soon it slows down.
const YARD_M := 60.0
const SLOWS_S := 1.9
const YARD_DRIES_S := 1.6
# It breaks into threads over this much ground, as in river_water.gdshaderinc, and the sand stays dark this long.
const THINS_M := 18.0
const DAMP_S := 2.4
const SHEET_LIP_M := 1.1
const YARD_LIP_M := 0.45
# Behind its crest the wave is a wall of foam that comes down over this much ground, beside its face over this much, and a little way under it.
const BACK_M := 8.0
const FLANK_M := 3.5
const SUNK_M := 1.5
const BREAKS_M := 9.0
# What stands on a surface counts as this deep for its waves.
const SHEET_DEEP_M := 0.65
const YARD_DEEP_M := 0.35
# Ground this much higher than the lanes the gates pour on stays dry.
const MOUND_M := 0.6
# Nothing in the yard's water pushes, so its edge is a picture only. It wanders this far to both sides of a line this far inside
# its bed, round corners this wide, and draws back this many metres from every metre the sand rises.
# Beside it the sand is wet this far, as in river_water.gdshaderinc.
const WET_M := 1.6
const EDGE_IN_M := 7.5
const EDGE_WANDERS_M := 3.5
const EDGE_ROUND_M := 26.0
const EDGE_YIELDS := 12.0
const EDGE_FROM_M := 0.2
# Where a breaking wave hurts, before each of the three gates, the water always reaches: metres to each side, and z from and to.
const HURTS_HALF_M := 31.0
const HURTS_Z := Vector2(-94.0, -34.0)
# The yard's bed begins this many metres up the outlet, which is this wide to each side.
const OUTLET_M := 8.0
const OUTLET_HALF_M := 16.0
const ROW_M := 1.5
# From the first lamp on the river comes through the gaps of the gate and runs down its lane, in this many seconds to
# where a run-up begins: so far before the foot of the wave, past the ball of one who waits there.
const STREAM_S := 0.8
const STREAM_M := 48.0
# It is one width from the gate to its end and never gets wider: it says where to come in, so all of it lies inside what
# will carry, and near the ball it does not fill the picture from side to side. With each lamp more of it is white, it
# runs this much faster than the river, in m/s, a higher swell runs down it, and the spray stands higher. The wave is
# wider, spreads by this much a metre past its foot, and does both only once it is there.
const STREAM_HALF_M := 7.0
const LANE_HALF_M := 12.0
const SPREADS := 0.12
const STREAM_WHITE := [0.2, 0.5, 0.9]
const STREAM_HURRIES := [0.0, 8.0, 16.0]
const SWELLS_M := [0.35, 0.6, 0.95]
const SPRAY_HIGH := [0.5, 0.75, 1.0]
const BEAT_S := 0.3
# What the river throws up along the two sides of the gate that opens next: where it leaves the leaf, how fast it goes out and
# up, and half its width. It stands wide of the ball before a lens 40 m from the wave, and leaves the lit slats free.
const SPRAYS := [
	[Vector2(6.8, 0.4), Vector2(5.4, 15.0), 1.5], [Vector2(7.8, 0.4), Vector2(7.6, 12.0), 1.4],
	[Vector2(7.4, 0.4), Vector2(3.2, 11.5), 1.2], [Vector2(8.4, 0.4), Vector2(9.0, 8.0), 1.3],
]
# Low splashes along both edges of the stream, where it hits what lies there: metres from one to the next, how high, how far
# out and down the stream they throw, and half their width.
const EDGE_EVERY_M := Vector2(2.5, 5.5)
const EDGE_HIGH_M := Vector2(0.45, 1.0)
const EDGE_OUT_MPS := 1.3
const EDGE_ALONG_MPS := 5.0
const EDGE_WIDE_M := 0.55
const EDGE_ROWS := 6
const SPRAY_ROWS := 14
const SPRAY_MPS := 3.0
const GRAVITY := 9.81
# Each jet: where it leaves the leaf, half its width, and the press it needs. They leave the lit slats free.
const LEAKS := [
	[Vector2(0.0, 0.7), 3.4, 0.0], [Vector2(-6.2, 0.9), 1.7, 0.1], [Vector2(6.2, 0.9), 1.7, 0.16],
	[Vector2(-8.7, 5.4), 0.7, 0.22], [Vector2(8.7, 6.0), 0.7, 0.3], [Vector2(-3.4, 4.6), 0.8, 0.36], [Vector2(4.0, 4.6), 0.9, 0.42],
	[Vector2(8.7, 12.5), 0.6, 0.52], [Vector2(-8.7, 13.4), 0.6, 0.58], [Vector2(-1.8, 15.4), 0.9, 0.66], [Vector2(5.6, 15.8), 0.8, 0.74],
]
const LEAK_FALLS_S := 1.6
const LEAK_ROWS := 10
const LEAK_MPS := 6.0
const LEAK_FALLS := 9.0
# The press as trough_fall.gdshader takes it: a height at the gap.
const LEAK_BANK_M := 4.0


static func sheet_material() -> ShaderMaterial:
	var out := _material(SHEET_LIP_M)
	out.set_shader_parameter("flank_m", FLANK_M)
	out.set_shader_parameter("falls_m", BREAKS_M)
	out.set_shader_parameter("airy", 1.0)
	return out


static func yard_material() -> ShaderMaterial:
	var out := _material(YARD_LIP_M)
	out.set_shader_parameter("froths", 0.3)
	out.set_shader_parameter("greens", 1.0)
	out.set_shader_parameter("rough_m", 0.3)
	out.set_shader_parameter("shelves", 1.0)
	# Before everything else one sees through: the thin edges of the wave, the danger marks and the ball's glass lie over it.
	out.render_priority = -1
	return out


static func _material(lip_m: float) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = RIVER
	out.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion or FlashGuard.on else 1.0)
	out.set_shader_parameter("tumbles", 0.35)
	out.set_shader_parameter("lip_m", lip_m)
	return out


# The wave the gate throws up, from its foot at the origin to its back. The face is the slope that carries a ball, `width`
# wide. Behind the crest and beside the face the water comes down to the ground. It runs towards -Z.
static func sheet(rise: float, width: float) -> ArrayMesh:
	var wide := width + 2.0 * FLANK_M
	return _grid(ceili(wide / ROW_M), ceili((BACK_M + Count.RUN) / ROW_M), func(x: float, down: float) -> Array:
		var run := lerpf(-BACK_M, Count.RUN, down)
		var at := Vector3((x - 0.5) * wide, _face(rise, run), Count.RUN - run)
		at.y = lerpf(-SUNK_M, at.y, _flank(at.x, width))
		var falls := (_face(rise, run + 0.1) - _face(rise, run - 0.1)) / 0.2 * _flank(at.x, width)
		var leans := (_flank(at.x + 0.1, width) - _flank(at.x - 0.1, width)) / 0.2 * (_face(rise, run) + SUNK_M)
		return [at, Vector3(0.0, falls, -1.0).normalized(), Vector2(run, at.x), Vector2(SHEET_DEEP_M, wide * 0.5 - absf(at.x)),
			Vector3(-leans, 1.0, falls).normalized()])


# What comes through the gaps of one shut gate, for a leaf whose front lies at `front_z`.
static func leaks(front_z: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for jet: Array in LEAKS:
		var spot := func(row: int, side: float) -> void:
			var s := LEAK_FALLS_S * row / LEAK_ROWS
			var fallen := LEAK_FALLS * s * s
			st.set_uv(Vector2(side, fallen))
			st.set_uv2(Vector2(jet[2] * LEAK_BANK_M, 0.0))
			st.set_normal(Vector3(0.0, LEAK_MPS, -2.0 * LEAK_FALLS * s - 1.0).normalized())
			st.add_vertex(Vector3(jet[0].x + side * jet[1] * (1.0 + 0.35 * s), jet[0].y - fallen, front_z - LEAK_MPS * s))
		for row in LEAK_ROWS:
			for corner: Array in [[row, -1.0], [row, 1.0], [row + 1, 1.0], [row + 1, 1.0], [row + 1, -1.0], [row, -1.0]]:
				spot.call(corner[0], corner[1])
	var out := MeshInstance3D.new()
	out.mesh = st.commit()
	var water := ShaderMaterial.new()
	water.shader = LEAK
	water.set_shader_parameter("stirred", 0.0)
	water.set_shader_parameter("bank_m", LEAK_BANK_M)
	water.set_shader_parameter("half_m", 2.0)
	water.set_shader_parameter("fade_m", 14.0)
	out.material_override = water
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


# The spray beside one shut gate, for a leaf whose front lies at `front_z`. It is as high as it gets at a scale of 1.
static func spray(front_z: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv2(Vector2.ZERO)
	st.set_normal(Vector3.FORWARD)
	for jet: Array in SPRAYS:
		var lasts: float = 2.0 * jet[1].y / GRAVITY
		for side: float in [-1.0, 1.0]:
			var spot := func(row: int, edge: float) -> void:
				var s := lasts * row / SPRAY_ROWS
				var at: Vector2 = jet[0] + jet[1] * s - Vector2(0.0, 0.5 * GRAVITY * s * s)
				var way: Vector2 = (jet[1] - Vector2(0.0, GRAVITY * s)).normalized()
				at += Vector2(-way.y, way.x) * edge * jet[2] * (0.5 + 0.8 * s)
				st.set_uv(Vector2(edge, 6.0 * s))
				st.add_vertex(Vector3(at.x * side, at.y, front_z - SPRAY_MPS * s))
			for row in SPRAY_ROWS:
				for corner: Array in [[row, -1.0], [row, 1.0], [row + 1, 1.0], [row + 1, 1.0], [row + 1, -1.0], [row, -1.0]]:
					spot.call(corner[0], corner[1])
	return _thrown(st, 1.6, 22.0)


# The low splashes along the lane whose middle lies `x` metres across, from one place down the yard to another.
static func edges(x: float, from_z: float, to_z: float, drape: Callable) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv2(Vector2.ZERO)
	st.set_normal(Vector3.UP)
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	for side: float in [-1.0, 1.0]:
		var z := from_z - dice.randf_range(0.0, EDGE_EVERY_M.y)
		while z > to_z:
			var up := sqrt(2.0 * GRAVITY * dice.randf_range(EDGE_HIGH_M.x, EDGE_HIGH_M.y))
			var foot: Vector3 = drape.call(Vector3(x + side * (STREAM_HALF_M - 0.4), 0.0, z))
			var spot := func(row: int, edge: float) -> void:
				var s := 2.0 * up / GRAVITY * row / EDGE_ROWS
				var wide := edge * EDGE_WIDE_M * (0.5 + s)
				st.set_uv(Vector2(edge, 4.0 * s))
				st.add_vertex(foot + Vector3(side * EDGE_OUT_MPS * s + wide, up * s - 0.5 * GRAVITY * s * s, -EDGE_ALONG_MPS * s + 0.6 * wide))
			for row in EDGE_ROWS:
				for corner: Array in [[row, -1.0], [row, 1.0], [row + 1, 1.0], [row + 1, 1.0], [row + 1, -1.0], [row, -1.0]]:
					spot.call(corner[0], corner[1])
			z -= dice.randf_range(EDGE_EVERY_M.x, EDGE_EVERY_M.y)
	return _thrown(st, 0.6, 5.0)


static func _thrown(st: SurfaceTool, half_m: float, fade_m: float) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = st.commit()
	var water := ShaderMaterial.new()
	water.shader = LEAK
	water.set_shader_parameter("stirred", 0.0)
	water.set_shader_parameter("flow", 1.0)
	water.set_shader_parameter("half_m", half_m)
	water.set_shader_parameter("fade_m", fade_m)
	out.material_override = water
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


# How high it stands at this moment of the count, 0 for none.
static func spray_high(count: Count) -> float:
	return with_lamps(SPRAY_HIGH, count.time) * smoothstep(0.0, BEAT_S, count.time) if count.counting() else 0.0


# The swell that runs down the stream with each lamp, from the gate to its end before the next one: how far, and how high.
static func swell(count: Count, out: float) -> Vector2:
	if not count.counting() or count.jammed or count.time <= 0.0:
		return Vector2(-1e4, 0.0)
	return Vector2(fmod(count.time, 1.0) * (out + STREAM_M), SWELLS_M[clampi(floori(count.time), 0, 2)])


# How hard the river stands against the gate that opens next, 0 to 1.
static func press(count: Count) -> float:
	return clampf(count.time / Count.COUNT, 0.0, 1.0) if count.counting() else 0.0


# How far the stream has come from the head of the yard, `out` metres from the foot of the wave.
static func stream_m(now: Pour, out: float) -> float:
	return (out + STREAM_M) * sin(clampf(now.flowed / STREAM_S, 0.0, 1.0) * PI * 0.5)


# What a row of three says at this moment of the count: a new value with each lamp.
static func with_lamps(row: Array, time: float) -> float:
	return row[0] + (row[1] - row[0]) * smoothstep(1.0, 1.0 + BEAT_S, time) + (row[2] - row[1]) * smoothstep(2.0, 2.0 + BEAT_S, time)


static func _face(rise: float, run: float) -> float:
	var u := 1.0 - run / Count.RUN
	# Its last metres slip under the water of the yard.
	return rise * u * u - 0.6 * smoothstep(Count.RUN - 6.0, Count.RUN, run) if run >= 0.0 else cubic_interpolate(rise, -SUNK_M, -SUNK_M - 4.0 * rise * BACK_M / Count.RUN, rise, -run / BACK_M)


static func _flank(x: float, width: float) -> float:
	return 1.0 - smoothstep(0.0, FLANK_M, absf(x) - width * 0.5)


# The yard in front of the gates, `area` in x and z. `drape` gives the place on the ground. UV runs from `area`'s far edge.
static func yard(area: Rect2, drape: Callable) -> ArrayMesh:
	var shore := Shore.new(area, drape)
	return _grid(ceili(area.size.x / 3.0), ceili(area.size.y / 2.0), func(x: float, down: float) -> Array:
		var z := area.end.y - down * area.size.y
		var at := Vector3(area.position.x + x * area.size.x, 0.0, z)
		var here: Vector3 = drape.call(at)
		var next: Vector3 = drape.call(at + Vector3.FORWARD)
		var rises := here.y - shore.level(z)
		return [here, (next - here).normalized(), Vector2(down * area.size.y, at.x),
			Vector2(YARD_DEEP_M - maxf(0.0, rises - MOUND_M) - _off_outlet(at.x, down * area.size.y), shore.inside(at, rises))])


# Where the yard's water ends. What the shader adds to it is a fringe of under two metres.
class Shore:
	var _area: Rect2
	var _drape: Callable
	var _wander := FastNoiseLite.new()

	func _init(area: Rect2, drape: Callable) -> void:
		_area = area
		_drape = drape
		_wander.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_wander.seed = 7
		_wander.frequency = 1.0 / 34.0
		_wander.fractal_octaves = 2

	# The lanes of the side gates lie higher than the middle one.
	func level(z: float) -> float:
		return maxf(_drape.call(Vector3(0.0, 0.0, z)).y, _drape.call(Vector3(-Count.PITCH, 0.0, z)).y)

	# Metres to the edge from here, below 0 on dry ground. `rises` is how high the ground is over the lanes.
	func inside(at: Vector3, rises: float) -> float:
		var off := Vector2(_area.size.x * 0.5 - absf(at.x - _area.get_center().x), at.z - _area.position.y)
		var wanders := clampf(_wander.get_noise_2d(at.x, at.z) * 1.8, -1.0, 1.0)
		var open := EDGE_ROUND_M - (Vector2.ONE * EDGE_ROUND_M - off).max(Vector2.ZERO).length() - EDGE_IN_M
		open += EDGE_WANDERS_M * wanders - EDGE_YIELDS * maxf(0.0, rises - EDGE_FROM_M)
		var beside := maxf(maxf(absf(at.x) - HURTS_HALF_M, 0.0), maxf(HURTS_Z.x - at.z, at.z - HURTS_Z.y))
		return maxf(open, 4.0 + 2.0 * wanders - beside)

	func wets(at: Vector3) -> bool:
		if not _area.has_point(Vector2(at.x, at.z)):
			return false
		return inside(at, _drape.call(at).y - level(at.z)) > 0.0


# What the bed lacks in depth up in the outlet: it starts thin, and beside the opening there is none.
static func _off_outlet(x: float, down_m: float) -> float:
	var beside := smoothstep(OUTLET_HALF_M - 1.0, OUTLET_HALF_M + 1.0, absf(x)) * (1.0 - smoothstep(OUTLET_M, OUTLET_M + 1.0, down_m))
	return YARD_DEEP_M * 1.2 * maxf(beside, 1.0 - smoothstep(0.0, 3.0, down_m))


static func _grid(columns: int, rows: int, spot: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rows + 1:
		for j in columns + 1:
			var p: Array = spot.call(float(j) / columns, float(i) / rows)
			st.set_tangent(Plane(p[1], 1.0))
			st.set_normal(p[4] if p.size() > 4 else Vector3.RIGHT.cross(p[1]))
			st.set_uv(p[2])
			st.set_uv2(p[3])
			st.add_vertex(p[0])
			if i > 0 and j > 0:
				var b := i * (columns + 1) + j
				var a := b - columns - 1
				for index in [a - 1, a, b, b, b - 1, a - 1]:
					st.add_index(index)
	return st.commit()


# How far the gate is down, 0 to 1: a crack for the front to come through, then all of it when the count ends.
static func gate_open(time: float) -> float:
	return 0.16 * smoothstep(Count.COUNT - RUNS_S - 0.15, Count.COUNT - RUNS_S + 0.1, time) + 0.84 * smoothstep(Count.COUNT, Count.COUNT + 0.38, time)


# How far the front has come from the crest: from the back of the wave to its foot, and past it.
static func front_m(time: float) -> float:
	if time <= Count.COUNT:
		return Count.RUN + (Count.RUN + BACK_M) * (time - Count.COUNT) / RUNS_S
	return Count.RUN + YARD_M * (1.0 - exp((Count.COUNT - time) / SLOWS_S))


static func hurts(count: Count) -> float:
	return 0.0 if count.phase < 2 else 1.0 - smoothstep(Count.COUNT + HURTS_S * 0.5, Count.COUNT + HURTS_S, count.time)


static func runs(count: Count) -> bool:
	return count.time > Count.COUNT - RUNS_S and count.time < Count.COUNT + count.duration


# Follows one opening of the gate, and what still runs when it is shut again. Nobody rides that rest.
class Pour:
	var ran := -INF
	var dry := INF
	var struck := false
	# Seconds the stream before the next wave has run. It leaves the yard with that wave.
	var flowed := 0.0
	var _phase := 1

	func drains() -> bool:
		return dry > 0.0 and dry < YARD_DRIES_S

	func step(time: float, running: bool, phase: int, dt: float) -> void:
		var drained := drains()
		_step_wave(time, running, phase, dt)
		if drains():
			return
		flowed = (0.0 if drained else flowed) + dt if time > 0.0 else 0.0

	func _step_wave(time: float, running: bool, phase: int, dt: float) -> void:
		if running:
			ran = time
			dry = 0.0
			struck = false
			_phase = phase
		else:
			# Only a blow that ends the opening counts, or the wave would rise again.
			struck = struck or (dry == 0.0 and phase > _phase)
			ran += dt
			dry += dt


static func pour(water: ShaderMaterial, count: Count, now: Pour) -> bool:
	water.set_shader_parameter("front", front_m(now.ran))
	water.set_shader_parameter("hurts", hurts(count))
	# Before it carries and while it sags away it holds nobody, so it leaves the ball dry.
	water.set_shader_parameter("spares", float(not count.live()))
	sink(water, sags(now))
	return now.dry < (STRUCK_S if now.struck else SHUTS_S)


# How far the wave has sagged since the gate shut, 0 to 1.
static func sags(now: Pour) -> float:
	return pow(clampf(now.dry / STRUCK_S, 0.0, 1.0), 1.6) if now.struck else clampf(now.dry / SHUTS_S, 0.0, 1.0)


# Lets the wave down into its bed, `u` from 0 to 1.
static func sink(water: ShaderMaterial, u: float) -> void:
	water.set_shader_parameter("upright", lerpf(1.0, -0.15, smoothstep(0.0, 1.0, u)))


# The yard's water, from the gates on. `starts_z` is where its bed begins. Says whether there is any.
static func flow(water: ShaderMaterial, count: Count, now: Pour, foot: Vector3, starts_z: float, back: bool) -> bool:
	var stands := count.phase > 1 or back
	var out := starts_z - foot.z
	var past := front_m(now.ran) - Count.RUN
	var running := now.dry < YARD_DRIES_S
	# On dry ground the stream runs in the lane, shallow and with no wave of its own.
	var stream := 0.0 if stands else stream_m(now, out)
	var alone := stream > 0.0 and not running
	# Over standing water the wave runs on until it has left the yard.
	water.set_shader_parameter("wave", out + past + (6.0 * maxf(0.0, now.ran - Count.COUNT) if stands else 0.0) if now.dry < INF and not alone else -9e2)
	water.set_shader_parameter("front", 1e4 if stands else stream if alone else maxf(stream, out + past))
	water.set_shader_parameter("hurts", hurts(count) if running else 0.0)
	water.set_shader_parameter("tail", -1e4 if stands else tail_m(0.0 if alone else minf(3.0, now.dry / YARD_DRIES_S), out + YARD_M))
	water.set_shader_parameter("damp", 0.0 if stands else 1.0 - smoothstep(YARD_DRIES_S, YARD_DRIES_S + DAMP_S, now.dry))
	# Where the sheet comes down on it, and along its sides, it boils.
	water.set_shader_parameter("beside_m", 42.0 if count.jammed else Count.SPAN if count.phase > 1 else LANE_HALF_M)
	water.set_shader_parameter("lands", Vector3(out + 1.0, foot.x, 13.0) if count.live() else Vector3(-1e4, 0.0, 1.0))
	var opens := 0.0 if alone else smoothstep(Count.COUNT, Count.COUNT + 0.6, now.ran)
	water.set_shader_parameter("lane", Vector4(foot.x, 1e4, 0.0, 0.0) if stands else Vector4(foot.x, lerpf(STREAM_HALF_M, LANE_HALF_M, opens), SPREADS * opens, out))
	return stands or stream > 0.0 or now.dry < YARD_DRIES_S + DAMP_S


# Upstream of here the yard has run out, `u` from 0 to 1 over `long_m`.
static func tail_m(u: float, long_m: float) -> float:
	return lerpf(-THINS_M, long_m, u)
