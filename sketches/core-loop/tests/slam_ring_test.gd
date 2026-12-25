extends SceneTree

# A blow's own effects. The slam throws one smooth ring and grit that stays low, never a circle of teeth, and the same
# is true of the ring round a machine that breaks. The ring is there however few chips fly, and it lies round the blow.
# Nothing of it is amber, which means the goal, or red, which means danger. The dust keeps its body for most of its life
# and is pale above and dark at the foot, so it stands off pale sand and dark rock.
# Evidence limit: read from the shaders' text, the specs and a fired emitter. Nothing is drawn here.
# PLANT --plant-teeth -> [the slam's ring is smooth]
# PLANT --plant-crown -> [the ring round a breaking machine is smooth]
# PLANT --plant-lot -> [the ring is never the card left out]
# PLANT --plant-middle -> [the ring lies round the blow, also when it is moved]
# PLANT --plant-high -> [the grit stays under half a metre]
# PLANT --plant-amber -> [no caller paints the ring in a colour that means something]
# PLANT --plant-brief -> [the dust keeps its body past the middle of its life]
# PLANT --plant-pale -> [the dust is pale above and dark at the foot]

const T := preload("res://tests/support/t.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const Palette := preload("res://src/core/palette.gd")
const SHELL := "res://assets/shaders/shell_burst.gdshader"
const HOP_M := 0.5
# How much brighter the lit side of the dust is than its foot. Pale sand lies between the two.
const RELIEF := 6.0

var t := T.new("slam_ring_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var front := FxLibrary.look_material(FxLibrary.look("slam_ring"), "mix").shader.code
	if T.plant_active("--plant-teeth"):
		front += "\nfloat ring = texture(wind_mask, UV).b;"
	t.check("the slam's ring is smooth", _smooth(front) and "smoothstep(1.0 - aa, 1.0, r)" in front)
	var shell := FileAccess.get_file_as_string(SHELL)
	var crown := _part(shell, "family > 3.5) {", "} else if")
	if T.plant_active("--plant-crown"):
		crown += "float a = atan(p.y, p.x);"
	t.check("the ring round a breaking machine is smooth", crown.length() > 100 and _smooth(crown))
	_fired()
	var spec := FxLibrary.spec("slam_ring")
	var up: float = spec.speed[1] * (3.0 if T.plant_active("--plant-high") else 1.0)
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


func _smooth(code: String) -> bool:
	return not "texture" in code and not "atan(" in code and not "sin(a" in code and not "fract(a" in code


func _part(code: String, from: String, to: String) -> String:
	var at := code.find(from)
	return code.substr(at, code.find(to, at) - at) if at >= 0 else ""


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
	ring.free()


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
