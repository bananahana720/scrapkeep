extends Node3D

# What the flipper looks like: a cream bat as long as a bus, thick at the hinge and slim at the tip, with a black rubber
# band round it, a brass cap on the hinge and over it a drum to shoot at. In the road before it a round plate.
# Key frames: at rest it lies low along the road; the strike sweeps it flat across in STRIKE_S; it swings on and lifts;
# high up it goes back over the road; it drops to rest with one small bounce. The plate glows while a swing is ready
# and goes flat under the ball.

const Craft := preload("res://src/core/craft_prop_meshes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")

const VIEW_END_M := 500.0
const LONG := 16.0
const ROOT_R := 1.5
const TIP_R := 0.75
const TALL := 1.9
const PLATE := Vector3(-8.0, 0.0, -18.0)
const PLATE_R := 3.6
const DRUM_Y := 4.9
const DRUM_R := 1.5
const REST := deg_to_rad(-80.0)
const APEX := deg_to_rad(18.0)
const STRIKE_S := 0.13
const LIFTED_S := 0.34
const BACK_S := 0.85
const CYCLE_S := 1.1
const LIFT := deg_to_rad(26.0)
const ROUND := 9

var _bat: Node3D
var _plate: Node3D
var _drum: Node3D
var _glow: StandardMaterial3D


# The bat's turn and how steeply it is lifted, `t` seconds after it was set off.
static func turn_at(t: float) -> float:
	if t < STRIKE_S:
		return lerpf(REST, APEX, 1.0 - pow(1.0 - maxf(0.0, t) / STRIKE_S, 2.0))
	if t < LIFTED_S:
		return APEX
	return lerpf(APEX, REST, smoothstep(LIFTED_S, BACK_S, t))


static func lift_at(t: float) -> float:
	if t < STRIKE_S or t >= CYCLE_S:
		return 0.0
	if t < BACK_S:
		return LIFT * smoothstep(STRIKE_S, LIFTED_S, t)
	var down := (t - BACK_S) / (CYCLE_S - BACK_S)
	return LIFT * (1.0 - pow(down / 0.6, 2.0)) if down < 0.6 else LIFT * 0.12 * sin(PI * (down - 0.6) / 0.4)


func build(dress: Callable) -> void:
	name = "FlipperView"
	var iron: Material = dress.call("penstock_iron")
	var cream := Craft.weathered_material(Palette.LEDGER_CREAM, 0.5, 0.15, 0.0, "flipper_cream")
	var rubber := Craft.weathered_material(Palette.CHARCOAL, 0.9, 0.0, 0.0, "flipper_rubber", false)
	var brass := Craft.weathered_material(Palette.BRASS, 0.35, 0.75, 0.0, "flipper_brass")
	_part(self, "post", iron, func(st: SurfaceTool) -> void:
		Craft.bevel_cyl(st, Vector3(0.0, 0.15, 0.0), ROOT_R + 1.3, ROOT_R + 1.0, 0.4, 24, 0.08)
		Craft.bolt_ring(st, Vector3(0.0, 0.38, 0.0), ROOT_R + 0.75, 10, 0.17, 0.16)
		Craft.bevel_cyl(st, Vector3(0.0, 1.9, 0.0), 0.55, 0.45, 3.6, 12, 0.05)
		for side: float in [-1.0, 1.0]:
			Craft.bevel_box(st, Vector3(side * 0.5, 3.9, 0.0), Vector3(0.25, 1.6, 0.6), 0.05))
	_bat = Node3D.new()
	_bat.name = "Bat"
	add_child(_bat)
	_part(_bat, "bat", cream, func(st: SurfaceTool) -> void: _slab(st, 0.0, 0.25, TALL))
	_part(_bat, "band", rubber, func(st: SurfaceTool) -> void: _slab(st, 0.17, 0.7, 1.4))
	_part(_bat, "cap", brass, func(st: SurfaceTool) -> void:
		Craft.bevel_cyl(st, Vector3(0.0, TALL + 0.12, 0.0), ROOT_R * 0.8, ROOT_R * 0.66, 0.34, 20, 0.06)
		Craft.bolt_ring(st, Vector3(0.0, TALL + 0.3, 0.0), ROOT_R * 0.5, 6, 0.13, 0.12)
		for k in 3:
			var out := 4.0 + k * 2.6
			Craft.bevel_box(st, Vector3(-out, TALL + 0.03, 0.0), Vector3(0.5, 0.14, _half(out / LONG) * 1.3), 0.03))
	_drum = Node3D.new()
	_drum.name = "Drum"
	_drum.position.y = DRUM_Y
	add_child(_drum)
	var upright := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	_part(_drum, "drum", cream, func(st: SurfaceTool) -> void: Craft.bevel_cyl(st, Vector3.ZERO, DRUM_R, DRUM_R, 0.7, 28, 0.08, 0.5, upright))
	_part(_drum, "drum_rings", rubber, func(st: SurfaceTool) -> void:
		Craft.bevel_ring(st, Vector3.ZERO, DRUM_R * 0.66, DRUM_R * 0.9, 0.84, 28, 0.04, 0.5, upright)
		Craft.bevel_cyl(st, Vector3.ZERO, DRUM_R * 0.34, DRUM_R * 0.34, 0.9, 18, 0.04, 0.5, upright))
	_part(self, "curb", iron, func(st: SurfaceTool) -> void:
		Craft.bevel_ring(st, PLATE + Vector3.UP * 0.04, PLATE_R - 0.35, PLATE_R, 0.16, 32, 0.04)
		Craft.bevel_box(st, PLATE * 0.5 + Vector3(1.4, 0.03, -1.6), Vector3(0.7, 0.12, (PLATE.length() - PLATE_R - ROOT_R) * 0.9), 0.03, 0.5,
			Transform3D.IDENTITY))
	_glow = Craft.weathered_material(Palette.LEDGER_CREAM, 0.5, 0.2, 0.6, "flipper_plate").duplicate() as StandardMaterial3D
	_glow.emission_enabled = true
	_glow.emission = Palette.LEDGER_CREAM
	_plate = Node3D.new()
	_plate.name = "Plate"
	_plate.position = PLATE
	add_child(_plate)
	_part(_plate, "plate", _glow, func(st: SurfaceTool) -> void:
		for k in 3:
			for side: float in [-1.0, 1.0]:
				Craft.bevel_box(st, Vector3.ZERO, Vector3(2.3, 0.12, 0.55), 0.03, 0.5,
					Transform3D(Basis(Vector3.UP, side * 0.6), Vector3(side * 0.9, 0.1, -1.5 + k * 1.4))))
	pose(INF, false)


func _part(parent: Node3D, key: String, mat: Material, draw: Callable) -> void:
	var part := MeshInstance3D.new()
	part.mesh = Craft.cached_mesh("flipper_" + key, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		draw.call(st)
		st.generate_tangents()
		return st.commit())
	part.material_override = mat
	part.visibility_range_end = VIEW_END_M
	parent.add_child(part)


static func _half(out: float) -> float:
	return lerpf(ROOT_R, TIP_R, clampf(out, 0.0, 1.0))


# The outline of a flipper bat, two round ends and two straight sides, `wider` than the bat and from `low` to `high`.
static func _slab(st: SurfaceTool, wider: float, low: float, high: float) -> void:
	var rim := PackedVector2Array()
	var lean := asin((ROOT_R - TIP_R) / LONG)
	for end in 2:
		var middle := Vector2(0.0, 0.0) if end == 0 else Vector2(-LONG + TIP_R, 0.0)
		var wide := (ROOT_R if end == 0 else TIP_R) + wider
		var from := -PI * 0.5 - lean if end == 0 else PI * 0.5 + lean
		var spread := PI + 2.0 * lean if end == 0 else PI - 2.0 * lean
		for i in ROUND + 1:
			var turn := from + spread * i / ROUND
			var _full := rim.append(middle + Vector2(cos(turn), sin(turn)) * wide)
	var bevel := 0.14
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var side := Vector2((b - a).y, -(b - a).x).normalized()
		var out := Vector3(side.x, 0.0, side.y)
		var in_a := Vector3(a.x, high, a.y) - out * bevel
		var in_b := Vector3(b.x, high, b.y) - out * bevel
		Craft.quad(st, Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), Vector3(b.x, high - bevel, b.y), Vector3(a.x, high - bevel, a.y), out)
		Craft.quad(st, Vector3(a.x, high - bevel, a.y), Vector3(b.x, high - bevel, b.y), in_b, in_a, (out + Vector3.UP).normalized())
		var hub_a := Vector3(clampf(a.x, -LONG + TIP_R, 0.0), 0.0, 0.0)
		var hub_b := Vector3(clampf(b.x, -LONG + TIP_R, 0.0), 0.0, 0.0)
		Craft.quad(st, in_a, in_b, hub_b + Vector3.UP * high, hub_a + Vector3.UP * high, Vector3.UP)
		Craft.quad(st, Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), hub_b + Vector3.UP * low, hub_a + Vector3.UP * low, Vector3.DOWN)


func pose(t: float, pressed: bool) -> void:
	var ready_now := t >= CYCLE_S
	_bat.basis = Basis(Vector3.UP, turn_at(t)) * Basis(Vector3.BACK, -lift_at(t))
	_plate.position.y = -0.08 if pressed or not ready_now else 0.0
	_drum.rotation.y = 0.0 if ready_now or MotionPrefs.reduced_motion else TAU * smoothstep(0.0, CYCLE_S, t)
	var _lit := FlashGuard.set_emission(_glow, 1.3 if ready_now else 0.1, 2.2 if ready_now else 0.15)
