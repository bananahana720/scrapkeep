extends SceneTree
# guards: src/combat/telegraph.gd _shine
# guards: src/combat/ground_light.gd fill_to

const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const LandingFit := preload("res://src/combat/landing_fit.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

# A warning that only runs on writes only the light's "fill". This checks three things.
# - After every step and every change, the mark's light is the same as a fresh light that is
#   shown the whole descriptor.
# - A mark that stands still does not write the rest of its light again.
# - A still mark gets its landing ready, and a mark that moved drops it.
# Evidence limit: headless geometry and shader parameters, not a rendered still.

const STEPS := [0.0, 0.013, 0.031, 0.032, 0.07, 0.11, 0.118, 0.19, 0.23, 0.31, 0.33, 0.41, 0.47, 0.52, 0.6, 0.66, 0.71,
	0.78, 0.83, 0.9, 0.94, 0.971, 0.99, 1.0, 1.0]

class FlatGround:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		for p in points:
			var _more := out.append(height(p.x, p.y))
		return out


class Slope extends FlatGround:
	func height(x: float, z: float) -> float:
		return x * 0.2 + z * 0.05


var t := T.new("mark_light_fill_test")
var _world: Node3D
var _ok := false
var _parameters: Array[StringName] = []


func _initialize() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	_run.call_deferred()


func _run() -> void:
	var found := RegEx.create_from_string("instance uniform \\w+ (\\w+)")
	var code: String = GroundLight.shared_material().shader.code
	for hit in found.search_all(code):
		_parameters.append(StringName(hit.get_string(1)))
	_ok = t.check("shader parameters found", &"fill" in _parameters and &"tone" in _parameters and &"extent" in _parameters, str(_parameters))
	_check_same_picture()
	_check_less_work()
	_check_landing()
	quit(t.verdict())


func _marks(ground: FlatGround) -> Dictionary:
	var at := Vector3(3.0, 0.0, -2.0)
	var heading := Vector3(1.0, 0.0, 0.4)
	var out := {}
	var types := {"instant": Threat.Type.INSTANT, "lane": Threat.Type.LANE, "projectile": Threat.Type.PROJECTILE}
	for kind: String in types:
		var type: int = types[kind]
		out["ring " + kind] = func() -> Telegraph: return Telegraph.ring(_world, ground, type, at, 5.0)
		# The grammar draws no shot along a lane.
		if type != Threat.Type.PROJECTILE:
			out["lane " + kind] = func() -> Telegraph: return Telegraph.lane(_world, ground, type, at, heading, 12.0, 3.0)
		out["wedge " + kind] = func() -> Telegraph: return Telegraph.wedge(_world, ground, type, at, heading, 7.0, 35.0)
	out["wave ring"] = func() -> Telegraph: return Telegraph.wave(_world, ground, at, 8.0, 6.0, 1.0)
	out["wave wedge"] = func() -> Telegraph: return Telegraph.wedge(_world, ground, Threat.Type.WAVE, at, heading, 7.0, 35.0, 3.5, 1.0)
	out["own ring"] = func() -> Telegraph: return Telegraph.own_ring(_world, ground, at, 4.0, 3.5, Palette.AMBER)
	out["lamplit lane"] = func() -> Telegraph:
		var lane: Telegraph = Telegraph.lane(_world, ground, Threat.Type.LANE, at, heading, 12.0, 3.0)
		lane.set_lamplit()
		return lane
	out["run lane"] = func() -> Telegraph:
		var lane: Telegraph = Telegraph.lane(_world, ground, Threat.Type.LANE, at, heading, 12.0, 3.0, 3.5, 1.0)
		lane.run_body(0.0, 1.5)
		return lane
	out["ground strike"] = func() -> Telegraph:
		return Telegraph.ring(_world, ground, Threat.Type.INSTANT, at, 4.0, 3.5, Palette.HAZARD, true)
	return out


func _make(marks: Dictionary, name: String) -> Telegraph:
	var make: Callable = marks[name]
	return make.call()


# What differs between the mark's light and a fresh light shown all of the mark, "" when nothing.
func _differs(mark: Telegraph, dark: bool) -> String:
	var light: GroundLight = mark.light()
	var fresh := GroundLight.new()
	fresh.strength = light.strength
	fresh.from_m = light.from_m
	fresh.low_m = light.low_m
	fresh.hollow = light.hollow
	fresh.visible = not dark and (not mark.descriptor().has("ground_strike") or mark.progress < 1.0)
	fresh.show_zone(mark.descriptor(), mark.painter().ground)
	var out := PackedStringArray()
	for parameter in _parameters:
		var got: Variant = light.get_instance_shader_parameter(parameter)
		var want: Variant = fresh.get_instance_shader_parameter(parameter)
		if typeof(got) != typeof(want) or got != want:
			_ok = out.append("%s %s, want %s" % [parameter, got, want])
	if light.mesh != fresh.mesh:
		_ok = out.append("mesh")
	if not light.transform.is_equal_approx(fresh.transform):
		_ok = out.append("transform %s, want %s" % [light.transform, fresh.transform])
	if light.visible != fresh.visible:
		_ok = out.append("visible %s, want %s" % [light.visible, fresh.visible])
	fresh.free()
	return "; ".join(out)


# What is changed before the step of this number. Each change has quiet steps round it.
func _changes(mark: Telegraph) -> Dictionary:
	return {
		2: ["moved", func() -> void: mark.center += Vector3(0.7, 0.0, 0.4)],
		4: ["turned", func() -> void: mark.dir = mark.dir.rotated(Vector3.UP, 0.3)],
		6: ["grown", func() -> void: mark.radius *= 1.25],
		7: ["lengthened", func() -> void: mark.length *= 1.25],
		8: ["softened", func() -> void: mark.soften(0.6)],
		10: ["begun further on", func() -> void: mark.begin_at(2.0)],
		12: ["kept low", func() -> void: mark.keep_low(0.4)],
		14: ["thrown", func() -> void: mark.set_flight(mark.center + Vector3(-6.0, 2.0, 0.0), 3.0)],
		16: ["run on", func() -> void:
			if mark.shape == Telegraph.Shape.LANE:
				mark.run_body(3.0, 1.5)],
		18: ["recoloured", func() -> void: mark.color = Palette.SAND],
		20: ["recoloured back", func() -> void: mark.color = Palette.HAZARD],
		22: ["put out", func() -> void: mark.put_out()],
	}


func _check_same_picture() -> void:
	for ground: FlatGround in [FlatGround.new(), Slope.new()]:
		var floor_name := "slope" if ground is Slope else "flat"
		var marks := _marks(ground)
		for name: String in marks:
			var mark: Telegraph = _make(marks, name)
			if not t.check("%s on %s has a light" % [name, floor_name], mark.light() != null):
				continue
			var changes := _changes(mark)
			var wrong := _differs(mark, false)
			var where := "when built" if wrong != "" else ""
			var dark := false
			# Twice: the second run is the same mark laid ahead and shown again.
			for run in 2:
				if run == 1:
					mark.stand_by()
					if wrong == "":
						wrong = _differs(mark, dark)
						where = "stood by"
					mark.appear()
				for i in STEPS.size():
					var what := ""
					if run == 0 and changes.has(i):
						what = changes[i][0]
						var change: Callable = changes[i][1]
						change.call()
						dark = dark or what == "put out"
						# A call shows at once; a changed field shows with the next step.
						if wrong == "" and what not in ["moved", "turned", "grown", "lengthened", "recoloured", "recoloured back"]:
							wrong = _differs(mark, dark)
							where = what
					if mark.type == Threat.Type.WAVE:
						mark.age = STEPS[i] * mark.warn_seconds + maxf(0.0, i - 20) * 0.1
					mark.set_progress(STEPS[i])
					if wrong == "":
						wrong = _differs(mark, dark)
						where = "run %d, step %d %s" % [run, i, what]
			_ok = t.check("%s on %s looks as if shown whole" % [name, floor_name], wrong == "", "" if wrong == "" else "%s: %s" % [where, wrong])
			mark.free()


# A mark that stands still: something planted in its light stays, because only "fill" is written.
func _check_less_work() -> void:
	var ground := Slope.new()
	var marks := _marks(ground)
	for name: String in ["ring instant", "lane lane", "wedge projectile", "run lane"]:
		var mark: Telegraph = _make(marks, name)
		mark.set_progress(0.1)
		var light: GroundLight = mark.light()
		light.set_instance_shader_parameter("tone", Color.MAGENTA)
		var transform_before := light.transform
		light.transform = Transform3D.IDENTITY
		for p: float in [0.2, 0.37, 0.5]:
			mark.set_progress(p)
		var kept: bool = light.get_instance_shader_parameter("tone") == Color.MAGENTA
		var fill: Vector4 = light.get_instance_shader_parameter("fill")
		_ok = t.check("%s standing still writes only its fill" % name, kept and is_equal_approx(fill.x, 0.5),
			"planted tone kept: %s, fill %.2f" % [kept, fill.x])
		light.transform = transform_before
		mark.free()


func _check_landing() -> void:
	var ground := Slope.new()
	var marks := _marks(ground)
	for name: String in ["ring instant", "lane lane", "wedge instant", "ring projectile", "run lane"]:
		var mark: Telegraph = _make(marks, name)
		mark.set_progress(0.01)
		var early: bool = mark.landing_ready()
		for i in LandingFit.TURNS + 1:
			# A body running down the street changes nothing of where the cracks lie.
			if name == "run lane" and i == 5:
				mark.run_body(2.0, 1.5)
			mark.set_progress(0.02 + i * 0.01)
		_ok = t.check("%s gets its landing ready" % name, not early and mark.landing_ready(),
			"ready after one step: %s, after %d: %s" % [early, LandingFit.TURNS + 2, mark.landing_ready()])
		mark.center += Vector3(0.5, 0.0, 0.0)
		mark.set_progress(0.5)
		var dropped: bool = not mark.landing_ready()
		for i in LandingFit.TURNS + 2:
			mark.set_progress(0.5 + i * 0.01)
		_ok = t.check("%s moved drops its landing" % name, dropped and not mark.landing_ready(),
			"dropped: %s, ready again: %s" % [dropped, mark.landing_ready()])
		mark.free()
