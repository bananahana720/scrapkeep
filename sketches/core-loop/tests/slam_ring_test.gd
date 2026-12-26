extends SceneTree

# A blow's own effects. The slam throws one smooth ring and grit that stays low, never a circle of teeth, and the same
# is true of the ring round a machine that breaks. The ring is there however few chips fly, and it lies round the blow.
# Nothing of it is amber, which means the goal, or red, which means danger. The dust keeps its body for most of its life
# and is pale above and dark at the foot, so it stands off pale sand and dark rock.
# Both rings are worked out point by point from the shaders as they are, all the way round and at five ages: what they show
# there, in which colour, and where the ring lies on level and on sloping ground.
# Evidence limit: no picture is drawn, so it does not tell how the ring reads in the middle of a fight.
# PLANT --plant-teeth -> [the slam's ring is as wide on every side]
# PLANT --plant-red -> [the slam's ring is cream over sand, and nothing of it is red or amber]
# PLANT --plant-hollow -> [the slam's ring has a lip that can be seen]
# PLANT --plant-gone -> [the slam's ring has a lip that can be seen]
# PLANT --plant-crown -> [the ring round a breaking machine is as wide on every side]
# PLANT --plant-crown-red -> [the ring round a breaking machine is cream over dust, and nothing of it is red or amber]
# PLANT --plant-level -> [the ring lies on the ground, also on a slope]
# PLANT --plant-unasked -> [the ring asks which way the ground faces]
# PLANT --plant-lot -> [the ring is never the card left out]
# PLANT --plant-middle -> [the ring lies round the blow, also when it is moved]
# PLANT --plant-floats -> [the grit comes down again within its life]
# PLANT --plant-high -> [the grit stays under half a metre]
# PLANT --plant-amber -> [no caller paints the ring in a colour that means something]
# PLANT --plant-brief -> [the dust keeps its body past the middle of its life]
# PLANT --plant-pale -> [the dust is pale above and dark at the foot]

const T := preload("res://tests/support/t.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const ShaderRun := preload("res://tests/support/shader_run.gd")
const Palette := preload("res://src/core/palette.gd")
const SHELL := "res://assets/shaders/shell_burst.gdshader"
const HOP_M := 0.5
# How much brighter the lit side of the dust is than its foot. Pale sand lies between the two.
const RELIEF := 6.0
const AGES: Array[float] = [0.02, 0.15, 0.3, 0.45, 0.6]
# Up to this age the lip has to be seen, not only on the first picture.
const LIP_LASTS := 0.3
const SIDES := 72
const STEPS := 160
# The outer edge may differ by this share of the radius from one side to another.
const EVEN := 0.012
# Fresh, the brightest line of a ring hides at least this much of the ground, and is at least this bright in linear light.
const LIP_HIDES := 0.6
const LIP_BRIGHT := 0.5
# Cream and dust: red over green is 1.5 at most in what is bright enough to be told as a colour. Amber has 2.1 and more, red far more.
const RED_OVER_GREEN := 1.55
const TOLD := 0.06

var t := T.new("slam_ring_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var code := FxLibrary.look_material(FxLibrary.look("slam_ring"), "mix").shader.code
	var ring := _part(code, "if (v_ring > 0.5) {\n		float r ", "} else {", "float r ")
	if T.plant_active("--plant-teeth"):
		ring = ring.replace("length(p);", "length(p) * (1.0 + 0.14 * cos(13.0 * acos(p.x / max(length(p), 0.001))));")
	if T.plant_active("--plant-hollow"):
		ring = ring.replace("0.92, on_lip)", "0.0, on_lip)")
	if T.plant_active("--plant-gone"):
		ring = ring.replace("smoothstep(0.45, 1.0, age)", "smoothstep(0.03, 0.08, age)")
	if T.plant_active("--plant-red"):
		ring = ring.replace("vec3(0.93, 0.86, 0.70), 0.7)", "vec3(0.90, 0.10, 0.02), 1.0)")
	var sand := Palette.SAND.srgb_to_linear()
	var gone: float = _number(code, "RING_GONE = ")
	_ring("the slam's ring", "cream over sand", ShaderRun.of(ring, {"p": 0, "v_life": 0, "base": 0, "RING_GONE": 0}, ["ALBEDO", "ALPHA"]), func(at: Vector2, age: float) -> Dictionary:
		return {"p": at, "v_life": age * gone, "base": Vector3(sand.r, sand.g, sand.b), "RING_GONE": gone}, "ALBEDO", "ALPHA")
	var crown := _part(FileAccess.get_file_as_string(SHELL), "} else if (family > 3.5) {", "} else if", "// One")
	if T.plant_active("--plant-crown"):
		crown = crown.replace("length(p);", "length(p) * (1.0 + 0.14 * cos(13.0 * acos(p.x / max(length(p), 0.001))));")
	if T.plant_active("--plant-crown-red"):
		crown = crown.replace("vec3(0.93, 0.86, 0.70)", "vec3(0.90, 0.10, 0.02)")
	_ring("the ring round a breaking machine", "cream over dust", ShaderRun.of(crown, {"p": 0, "age": 0, "ink": 0, "color": 0, "alpha": 0}, ["color", "alpha"]), func(at: Vector2, age: float) -> Dictionary:
		var ink := Palette.CHARCOAL.srgb_to_linear()
		return {"p": at, "age": age, "ink": Vector3(ink.r, ink.g, ink.b), "color": Vector3.ZERO, "alpha": 1.0}, "color", "alpha")
	_lies(code)
	await _fired()
	var spec := FxLibrary.spec("slam_ring")
	var up: float = spec.speed[1] * (3.0 if T.plant_active("--plant-high") else 1.0)
	var falls: float = absf(spec.gravity) * (0.1 if T.plant_active("--plant-floats") else 1.0)
	t.check("the grit comes down again within its life", spec.gravity < 0.0 and 2.0 * up / falls < spec.life * 1.5, "%.2f s" % (2.0 * up / falls))
	var hop := up * up / (2.0 * absf(spec.gravity))
	t.check("the grit stays under half a metre", spec.gravity < 0.0 and hop < HOP_M, "%.2f m" % hop)
	var own := FxLibrary.colour("slam_ring", "slammed")
	t.check("the ring has a sand colour of its own", own == Palette.SAND, str(own))
	var painted := _painted("res://src")
	if T.plant_active("--plant-amber"):
		if _paints('FxLibrary.burst(_arena, "slam_ring", floor_hit, 48, Palette.AMBER)'):
			painted.append("planted")
	t.check("no caller paints the ring in a colour that means something", painted.is_empty(), str(painted))
	_dust()
	quit(t.verdict())


# The ring is looked at along rays from its middle to its edge.
func _ring(name: String, tones: String, at: Callable, given: Callable, tone_key: String, hides_key: String) -> void:
	if not t.check(name + " can be worked out", at.is_valid()):
		return
	var uneven := 0.0
	var worst := ""
	var least_lip := INF
	var bright := INF
	for age in AGES:
		var edges: Array[float] = []
		var lips: Array[float] = []
		for side in SIDES:
			var ray := Vector2.from_angle(TAU * side / SIDES)
			var edge := 0.0
			var lip := 0.0
			var lit := 0.0
			for step in STEPS:
				var out := float(step) / (STEPS - 1)
				var drawn: Dictionary = at.call(given.call(ray * out, age))
				if drawn.has("discard") or drawn[hides_key] < 0.02:
					continue
				edge = out
				var tone: Vector3 = drawn[tone_key]
				var here := 0.2126 * tone.x + 0.7152 * tone.y + 0.0722 * tone.z
				if here * drawn[hides_key] > lit * lip:
					lit = here
					lip = drawn[hides_key]
				if here > TOLD and (tone.x > tone.y * RED_OVER_GREEN or tone.x > tone.z * 4.0):
					worst = "%s at %.2f of the way out, age %.2f" % [tone, out, age]
			edges.append(edge)
			lips.append(lip)
			if age <= LIP_LASTS:
				least_lip = minf(least_lip, lip)
				bright = minf(bright, lit)
		uneven = maxf(uneven, edges.max() - edges.min())
	t.check(name + " is as wide on every side", uneven <= EVEN, "its edge differs by %.3f of its radius" % uneven)
	t.check(name + " has a lip that can be seen", least_lip > LIP_HIDES and bright > LIP_BRIGHT, "hides %.2f, %.2f bright" % [least_lip, bright])
	t.check(name + " is " + tones + ", and nothing of it is red or amber", worst.is_empty(), worst)


# The corners of the ring's card, on level ground and on slopes.
func _lies(code: String) -> void:
	var piece := _part(code, "v_ring > 0.5) {\n		float open", "vec3 lies", "float open")
	var place := ShaderRun.of(piece, {"v_life": 0, "RING_GONE": 0, "RING_M": 0, "VERTEX": 0, "ground": 0}, ["on"])
	if not t.check("the place of the ring can be worked out", place.is_valid()):
		return
	var off := 0.0
	var wide := INF
	for up: Vector3 in [Vector3.UP, Vector3(0.5, 0.85, 0.1).normalized(), Vector3(-0.2, 0.9, 0.4).normalized()]:
		for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			var on: Vector3 = place.call({"v_life": 0.5, "RING_GONE": _number(code, "RING_GONE = "), "RING_M": _number(code, "RING_M = "),
				"VERTEX": corner, "ground": Vector3.UP if T.plant_active("--plant-level") else up}).on
			off = maxf(off, absf(on.dot(up) - 0.05))
			wide = minf(wide, Vector2(on.x, on.z).length())
	t.check("the ring lies on the ground, also on a slope", off < 0.06 and wide > 2.0, "%.2f m off it, %.1f m wide" % [off, wide])


func _number(code: String, name: String) -> float:
	var at := code.find(name)
	return code.substr(at + name.length(), 8).to_float() if at >= 0 else NAN


func _part(code: String, from: String, to: String, begins := "") -> String:
	var at := code.find(from)
	if at < 0:
		return ""
	at += from.length() if begins == "" else from.find(begins) if begins in from else from.length()
	return code.substr(at, code.find(to, at) - at)


func _fired() -> void:
	var ring := FxLibrary.build("slam_ring")
	root.add_child(ring)
	var at := Vector3(3.0, 2.0, -5.0)
	FxLibrary.fire(ring, "slam_ring", "slammed", 12, at)
	if T.plant_active("--plant-lot"):
		ring.amount_ratio = 0.25
	t.check("the ring is never the card left out", ring.amount_ratio == 1.0 and is_equal_approx(ring.get_instance_shader_parameter("grit"), 12.0 / ring.amount))
	var first: Vector3 = ring.get_instance_shader_parameter("middle")
	var moved := at + Vector3(0.0, -1.0, 0.5)
	if T.plant_active("--plant-middle"):
		ring.global_position = moved
	else:
		FxLibrary.place(ring, moved)
	t.check("the ring lies round the blow, also when it is moved", first == at and ring.get_instance_shader_parameter("middle") == moved and ring.global_position == moved)
	await _asks(ring)
	ring.free()


# Over a slab that leans, also with a pipe on it, over none, and on a wall.
func _asks(ring: GPUParticles3D) -> void:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(20.0, 1.0, 20.0)
	slab.add_child(shape)
	slab.rotation = Vector3(0.3, 0.0, 0.2)
	root.add_child(slab)
	for i in 3:
		await physics_frame
	var up := slab.global_basis.y
	var over := slab.global_position + up * 0.5
	if not T.plant_active("--plant-unasked"):
		FxLibrary.place(ring, over)
	var asked: Vector3 = ring.get_instance_shader_parameter("ground")
	var pipe := StaticBody3D.new()
	var round_ := CollisionShape3D.new()
	round_.shape = BoxShape3D.new()
	round_.shape.size = Vector3(1.0, 3.0, 8.0)
	pipe.add_child(round_)
	pipe.position = over + Vector3(2.0, 0.0, 0.0)
	root.add_child(pipe)
	for i in 3:
		await physics_frame
	FxLibrary.place(ring, over)
	var beside: Vector3 = ring.get_instance_shader_parameter("ground")
	pipe.free()
	FxLibrary.place(ring, over + Vector3.UP * 40.0)
	var none: Vector3 = ring.get_instance_shader_parameter("ground")
	slab.rotation = Vector3(1.3, 0.0, 0.0)
	for i in 3:
		await physics_frame
	FxLibrary.place(ring, slab.global_position + slab.global_basis.y * 0.5)
	var wall: Vector3 = ring.get_instance_shader_parameter("ground")
	t.check("the ring asks which way the ground faces", asked.distance_to(up) < 0.01 and beside.distance_to(up) < 0.05 and none == Vector3.UP and wall == Vector3.UP, "%s for %s, %s beside a pipe, %s in the air, %s on a wall" % [asked, up, beside, none, wall])
	slab.free()


# Every line of the game that throws the ring with a colour in the call.
func _painted(folder: String) -> Array[String]:
	var found: Array[String] = []
	for name in DirAccess.get_directories_at(folder):
		found.append_array(_painted(folder.path_join(name)))
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".gd"):
			for line in FileAccess.get_file_as_string(folder.path_join(name)).split("\n"):
				if _paints(line):
					found.append(name + ": " + line.strip_edges())
	return found


func _paints(line: String) -> bool:
	return '"slam_ring", ' in line and ("Palette." in line or "Color(" in line)


func _dust() -> void:
	var code := FxLibrary.look_material("puff").shader.code
	var own := _part(code, "if (fx_style > 3.5) {", "} else if")
	var half := _worth(own, "thin = ", {"age": 0.2 if T.plant_active("--plant-brief") else 0.6})
	var fresh := _worth(own, "thin = ", {"age": 0.0})
	if T.plant_active("--plant-brief"):
		half *= 0.5
	t.check("the dust keeps its body past the middle of its life", FxLibrary.style_of("slam_dust") == 4.0 and fresh > 0.5 and half > fresh * 0.6 and _worth(own, "thin = ", {"age": 1.0}) == 0.0,
		"%.2f fresh, %.2f at 0.6 of its life" % [fresh, half])
	var base := Palette.SANDSTONE.srgb_to_linear()
	var sand := Palette.SAND.srgb_to_linear().get_luminance()
	var foot := _tone(own, "col_sh = base * vec3(", base)
	var lit := (base.get_luminance() * 1.25 + _tone(own, "vec3(0.90", Color.WHITE, "vec3(")) * 0.5
	if T.plant_active("--plant-pale"):
		foot = lit * 0.5
	t.check("the dust is pale above and dark at the foot", lit > foot * RELIEF and foot < sand * 0.3 and "smoothstep(0.22, 0.66, light)" in own, "%.3f above, %.3f below, sand %.3f" % [lit, foot, sand])


func _tone(code: String, start: String, by: Color, skip := "") -> float:
	var at := code.find(start) + (start.length() if skip == "" else skip.length())
	var parts := code.substr(at, code.find(")", at) - at).split_floats(",")
	return Color(parts[0] * by.r, parts[1] * by.g, parts[2] * by.b).get_luminance()


func _worth(code: String, start: String, names: Dictionary) -> float:
	var at := code.find(start)
	var text := code.substr(at + start.length(), code.find(";", at) - at - start.length())
	var sum := Expression.new()
	if at < 0 or sum.parse(text, PackedStringArray(names.keys())) != OK:
		return NAN
	return sum.execute(names.values())
