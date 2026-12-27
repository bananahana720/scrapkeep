extends SceneTree

# The cracks of a blow are fitted to the ground bit by bit while its warning runs. They must be the ones a single fit in the
# step of the blow gives, on every park's ground, also where the blow comes early, the mark moves or the ground changes.

const T := preload("res://tests/support/t.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const GroundMark := preload("res://src/combat/ground_mark.gd")
const LandingFit := preload("res://src/combat/landing_fit.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Palette := preload("res://src/core/palette.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const SPOTS := 25
const LIFT := 0.2

var _t := T.new("landing_fit_test")
# Leaves the ground as it was where it should have changed.
var _plant := T.plant_active("--plant-stale-ground")
var _world := Node3D.new()
var _raised := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Threat.reset_for_tests()
	SimClock.ticks = true
	root.add_child(_world)
	# The ground asks for a camera in its first step.
	_world.add_child(Camera3D.new())
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var terrain := Terrain.new(Parks)
	terrain.build(_world)
	var one := func(p: Vector3) -> float: return terrain.height(p.x, p.z) + _raised * sin(p.x)
	var many := func(points: PackedVector2Array) -> PackedFloat64Array:
		var out: PackedFloat64Array = terrain.heights(points)
		for i in out.size():
			out[i] += _raised * sin(points[i].x)
		return out
	var bent := 0
	for row in Parks.DEFS:
		terrain.use(row.stage)
		var from: Vector3 = terrain.landmark_point(row.stage)
		var to: Vector3 = terrain.beacon_point(row.stage)
		var wrong := []
		for i in SPOTS:
			var at := from.lerp(to, rng.randf()) + Vector3(rng.randf_range(-40.0, 40.0), 0.0, rng.randf_range(-40.0, 40.0))
			at.y = terrain.height(at.x, at.z)
			for zone in _zones(at, rng):
				var plain: PackedVector3Array = Threat.landing(zone)[0].tris
				var want := _whole(zone, one, many)
				bent += int(want != plain)
				var stepped := LandingFit.new(zone, one, many, LIFT)
				for turn in [0, 7, 40][i % 3]:
					stepped.step()
				var got := stepped.take(zone)
				if got.is_empty() or got[0].tris != want:
					wrong.append([at, zone.form])
		_t.eq("%s: the cracks are those of a single fit" % row.map, wrong, [])
	_t.check("cracks were bent over uneven ground", bent > 0, "%d" % bent)
	var zone: Dictionary = _zones(terrain.beacon_point(1), rng)[0]
	var moved := zone.duplicate()
	moved.centre += Vector3.RIGHT
	var ready := LandingFit.new(zone, one, many, LIFT)
	_t.check("a mark that moved takes nothing prepared", ready.take(moved).is_empty())
	_raised = 0.0 if _plant else 0.5
	_t.check("ground that changed takes nothing prepared", ready.take(zone).is_empty())
	_raised = 0.0
	await _strike(terrain)
	_world.free()
	SimClock.ticks = false
	Threat.reset_for_tests()
	quit(_t.verdict())


# A real warning: its cracks are ready before the blow, and are there in the step it lands.
func _strike(terrain) -> void:
	var at: Vector3 = terrain.beacon_point(1)
	var tele = Telegraph.ring(_world, terrain, Threat.Type.INSTANT, at, 6.0)
	for i in 30:
		tele.set_progress(i / 30.0)
		await physics_frame
	_t.check("a warning has its cracks ready before the blow", tele.landing_ready())
	var before := _world.get_child_count()
	tele.set_progress(1.0)
	_t.check("the cracks are there in the step of the blow", _world.get_child_count() > before)
	tele.queue_free()
	await physics_frame


func _whole(zone: Dictionary, one: Callable, many: Callable) -> PackedVector3Array:
	return GroundMark.new().fit([Threat.landing(zone)[0]], one, many, LIFT)[0].tris


func _zones(at: Vector3, rng: RandomNumberGenerator) -> Array:
	var angle := rng.randf_range(0.0, TAU)
	var out := []
	for zone: Dictionary in [
		{"form": "radial", "r_in": 0.0, "r_out": rng.randf_range(2.0, 14.0), "a0": 0.0, "a1": TAU},
		{"form": "radial", "r_in": 0.0, "r_out": rng.randf_range(6.0, 20.0), "a0": angle, "a1": angle + 1.2},
		{"form": "lane", "dir": Vector3(cos(angle), 0.0, sin(angle)), "back": 0.0, "length": rng.randf_range(1.0, 30.0), "half_width": 1.5},
	]:
		zone.merge({"type": Threat.Type.PROJECTILE, "tone": Palette.HAZARD, "centre": at, "reach": 2.0, "progress": 0.0, "live": false})
		out.append(zone)
	return out
