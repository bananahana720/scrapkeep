extends RefCounted

# The water out of the first Warden's gate, and what runs on from it through the yard. It is the way up to the drum, so it
# is the clear river and never looks like a flood. river_shade.gdshader draws both. Its front reaches the foot of the sheet with
# the moment the sheet carries a ball. Where that moment hurts, the front is brown until it no longer does.

const RIVER := preload("res://src/world/park/river_shade.gdshader")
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
# The yard's bed begins this many metres up the outlet, which is this wide to each side.
const OUTLET_M := 8.0
const OUTLET_HALF_M := 16.0
const ROW_M := 1.5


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


static func _face(rise: float, run: float) -> float:
	var u := 1.0 - run / Count.RUN
	# Its last metres slip under the water of the yard.
	return rise * u * u - 0.6 * smoothstep(Count.RUN - 6.0, Count.RUN, run) if run >= 0.0 else cubic_interpolate(rise, -SUNK_M, -SUNK_M - 4.0 * rise * BACK_M / Count.RUN, rise, -run / BACK_M)


static func _flank(x: float, width: float) -> float:
	return 1.0 - smoothstep(0.0, FLANK_M, absf(x) - width * 0.5)


# The yard in front of the gates, `area` in x and z. `drape` gives the place on the ground. UV runs from `area`'s far edge.
static func yard(area: Rect2, drape: Callable) -> ArrayMesh:
	return _grid(ceili(area.size.x / 3.0), ceili(area.size.y / 2.0), func(x: float, down: float) -> Array:
		var z := area.end.y - down * area.size.y
		var at := Vector3(area.position.x + x * area.size.x, 0.0, z)
		var here: Vector3 = drape.call(at)
		var next: Vector3 = drape.call(at + Vector3.FORWARD)
		return [here, (next - here).normalized(), Vector2(down * area.size.y, at.x),
			Vector2(deep_m(area, drape, at.x, z), (0.5 - absf(x - 0.5)) * area.size.x)])


# How deep the water stands at a place of the yard. Below zero the ground is dry.
static func deep_m(area: Rect2, drape: Callable, x: float, z: float) -> float:
	# The lanes of the side gates lie higher than the middle one.
	var level := maxf(drape.call(Vector3(0.0, 0.0, z)).y, drape.call(Vector3(-Count.PITCH, 0.0, z)).y)
	return YARD_DEEP_M - maxf(0.0, drape.call(Vector3(x, 0.0, z)).y - level - MOUND_M) - _off_outlet(x, area.end.y - z)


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
	var _phase := 1

	func step(time: float, running: bool, phase: int, dt: float) -> void:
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


# Whether the whole yard is under water, and not only the lane the gate pours on.
static func stands(count: Count, back: bool) -> bool:
	return count.phase > 1 or back


# The yard's water, from the gates on. `starts_z` is where its bed begins. Says whether there is any.
static func flow(water: ShaderMaterial, count: Count, now: Pour, foot: Vector3, starts_z: float, back: bool) -> bool:
	var full := stands(count, back)
	var out := starts_z - foot.z
	var past := front_m(now.ran) - Count.RUN
	var running := now.dry < YARD_DRIES_S
	# Over standing water the wave runs on until it has left the yard.
	water.set_shader_parameter("wave", out + past + (6.0 * maxf(0.0, now.ran - Count.COUNT) if full else 0.0) if now.dry < INF else -9e2)
	water.set_shader_parameter("front", 1e4 if full else out + past)
	water.set_shader_parameter("hurts", hurts(count) if running else 0.0)
	water.set_shader_parameter("tail", -1e4 if full else (out + YARD_M) * now.dry / YARD_DRIES_S - 5.0)
	# Where the sheet comes down on it, and along its sides, it boils.
	water.set_shader_parameter("beside_m", 42.0 if count.jammed else Count.SPAN if count.phase > 1 else 12.0)
	water.set_shader_parameter("lands", Vector3(out + 1.0, foot.x, 13.0) if count.live() else Vector3(-1e4, 0.0, 1.0))
	water.set_shader_parameter("lane", Vector4(foot.x, 1e4, 0.0, 0.0) if full else Vector4(foot.x, 12.0, 0.12, out))
	return full or running
