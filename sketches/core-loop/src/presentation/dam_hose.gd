extends MultiMeshInstance3D

# The steam hose of the Dam's Warden. It shoots out from under the drum, arches over and points down into the place that
# blows next, and a bulge of pressure runs along it. A picture only: it stays high over the yard and stops no ball.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const FLIES := 0.28
const STAYS := 0.2
const RIBS := 44
const WIDE := 0.5
# So many ribs between two clamps, which are wider and paler.
const CLAMPS := 6
const NOZZLE := 1.7
const ARCH_M := 9.0
# The nozzle stops this high over the ground.
const OVER_M := 1.6
const BULGE := 0.35
const RUNS := 1.7
const RIB := Color("35434d")
const CLAMP := Color("9aa3a6")

var _to := Vector3.ZERO
var _from := Vector3.ZERO
var _age := 0.0
var _left := 0.0


func _init() -> void:
	name = "SteamHose"
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rib := CylinderMesh.new()
	rib.height = 1.0
	rib.top_radius = 0.78
	rib.bottom_radius = 1.0
	rib.radial_segments = 12
	rib.rings = 1
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.roughness = 0.55
	skin.metallic = 0.3
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = rib
	multimesh.instance_count = RIBS
	material_override = skin


func _ready() -> void:
	global_transform = Transform3D.IDENTITY


## The place `at` blows in `seconds`.
func reach(at: Vector3, seconds: float) -> void:
	_to = at + Vector3.UP * OVER_M
	_age = 0.0
	_left = seconds + STAYS


func pose(from: Vector3, dt: float, works: bool) -> void:
	_left = maxf(0.0, _left - dt)
	_age += dt
	visible = _left > 0.0 and works
	if not visible:
		return
	_from = from
	var out := maxf(0.02, smoothstep(0.0, FLIES, _age) * smoothstep(0.0, STAYS, _left))
	var pressed := -1.0 if MotionPrefs.reduced_motion else fmod(_age * RUNS, 1.0)
	for i in RIBS:
		var u := out * i / RIBS
		var here := _along(u)
		var way := _along(u + out / RIBS) - here
		var last := i >= RIBS - 2
		var clamped := last or i % CLAMPS == 0
		var wide := WIDE * (NOZZLE if last else 1.25 if clamped else 1.0) * (1.0 + BULGE * exp(-pow((float(i) / RIBS - pressed) * 14.0, 2.0)))
		var side := way.cross(Vector3.RIGHT if absf(way.normalized().y) > 0.9 else Vector3.UP).normalized()
		multimesh.set_instance_transform(i, Transform3D(Basis(side * wide, way * 1.15, side.cross(way.normalized()) * wide), here + way * 0.5))
		multimesh.set_instance_color(i, CLAMP if clamped else RIB)


## Where the hose begins and where its nozzle is.
func ends() -> Array[Vector3]:
	return [_from, _along(maxf(0.02, smoothstep(0.0, FLIES, _age) * smoothstep(0.0, STAYS, _left)))]


func _along(u: float) -> Vector3:
	var over := _from.lerp(_to, 0.72)
	over.y = maxf(_from.y, _to.y) + ARCH_M * 0.5
	return _from.lerp(over, u).lerp(over.lerp(_to, u), u)
