extends MultiMeshInstance3D

# The steam hose of the Dam's Warden. It shoots out from under the drum, arches over and points down into the place that
# blows next, and a bulge of pressure runs along it. A picture only: it stays high over the yard and stops no ball.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Fx := preload("res://src/presentation/fx_library.gd")

const IRON := "res://assets/textures/pbr/nb3_w1_sluice_iron"
const FLIES := 0.28
const STAYS := 0.2
const RIBS := 60
const WIDE := 0.48
# So many ribs between two clamps, which are wider and paler.
const CLAMPS := 6
const NOZZLE := 1.45
const ARCH_M := 4.5
# It hangs out of the drum by so much before it rises.
const HANGS_M := 6.0
# The nozzle stops this high over the ground, clear of a ball in the place it points at.
const OVER_M := 5.0
const BULGE := 0.35
const RUNS := 1.7
# The nozzle is one funnel, so many ribs long.
const FUNNEL := 2.6
# Steam leaks from it this often before it blows.
const LEAKS_S := 0.28
const RIB := Color(0.42, 0.50, 0.56)
const CLAMP := Color(1.0, 1.05, 1.1)

var _to := Vector3.ZERO
var _from := Vector3.ZERO
var _age := 0.0
var _left := 0.0
var _leaked := 0.0


func _init() -> void:
	name = "SteamHose"
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rib := CylinderMesh.new()
	rib.height = 1.0
	rib.top_radius = 0.62
	rib.bottom_radius = 1.0
	rib.radial_segments = 16
	# Open at both ends, so the nozzle has a mouth.
	rib.cap_top = false
	rib.cap_bottom = false
	rib.rings = 1
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.albedo_texture = load(IRON + "_albedo.png")
	skin.normal_enabled = true
	skin.normal_texture = load(IRON + "_normal.png")
	skin.roughness_texture = load(IRON + "_roughness.png")
	skin.metallic = 0.3
	skin.cull_mode = BaseMaterial3D.CULL_DISABLED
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
	_leaked = -FLIES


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
		var last := i == RIBS - 1
		var clamped := last or i % CLAMPS == 0
		var wide := WIDE * (NOZZLE if last else 1.25 if clamped else 1.0) * (1.0 + BULGE * exp(-pow((float(i) / RIBS - pressed) * 14.0, 2.0)))
		var side := way.cross(Vector3.RIGHT if absf(way.normalized().y) > 0.9 else Vector3.UP).normalized()
		# A rib narrows on its way. The nozzle widens.
		var on := way * (-FUNNEL if last else 1.15)
		multimesh.set_instance_transform(i, Transform3D(Basis(side * wide, on, side.cross(on.normalized()) * wide), here + way * (FUNNEL * 0.5 if last else 0.5)))
		multimesh.set_instance_color(i, CLAMP if clamped else RIB)
	_leaked += dt
	if _leaked >= LEAKS_S and _left > STAYS:
		_leaked = 0.0
		Fx.burst(get_parent(), "steam_puff", ends()[1], 4, Color.TRANSPARENT, Vector3.DOWN, true)


## The steam goes down from the nozzle to the ground.
func blow() -> void:
	for i in 4:
		Fx.burst(get_parent(), "steam_jet", _to + Vector3.DOWN * OVER_M * i * 0.25, 10, Color.TRANSPARENT, Vector3.DOWN, true)


## Where the hose begins and where its nozzle is.
func ends() -> Array[Vector3]:
	return [_from, _along(maxf(0.02, smoothstep(0.0, FLIES, _age) * smoothstep(0.0, STAYS, _left)))]


func _along(u: float) -> Vector3:
	var out := _from.lerp(_to, 0.12)
	out.y = _from.y - HANGS_M
	var over := _from.lerp(_to, 0.8)
	over.y = maxf(_from.y, _to.y) + ARCH_M
	return _from.bezier_interpolate(out, over, _to, u)
