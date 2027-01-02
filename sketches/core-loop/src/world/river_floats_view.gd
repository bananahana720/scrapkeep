extends Node3D

# What the river's floats look like: a squat steel mooring drum with a domed top, a black rubber fender and a brass ring.
# Its mooring chain still hangs from it, so the player sees a second ahead where it lies.
# Key frames: it shoots up out of deep water and overshoots a little; it lies and sways; struck, it leaps away with the
# push, turning over; it falls down the dam and is gone.

const Craft := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")

const WIDE := 2.6
const TALL := 2.4
const CHAIN_M := 21.0
const LINK_M := 1.15
const COMES_S := 0.5
const COMES_FROM_M := 14.0
const STAGGER_S := 0.12
const FLIES_S := 1.5
const FALL := 30.0
const KEEPS := 0.45
const TURN_RPS := 1.3
# The pose the floats lie in: the top leans toward whoever comes up from below, so the rings show.
const LEAN := deg_to_rad(38.0)

var moving := false

var _floats: Array[Node3D] = []
var _chains: Array[Node3D] = []
var _spots: Array[Vector3] = []
var _push: Array[Vector3] = []
var _struck_at := PackedFloat32Array()
var _clock := 0.0


func build(dress: Callable, count: int) -> void:
	name = "FloatsView"
	var iron: Material = dress.call("penstock_iron")
	var cream := Craft.weathered_material(Palette.LEDGER_CREAM, 0.5, 0.15, 0.35, "float_cream")
	var rubber := Craft.weathered_material(Palette.CHARCOAL, 0.9, 0.0, 0.0, "float_rubber", false)
	var brass := Craft.weathered_material(Palette.BRASS, 0.35, 0.75, 0.2, "float_brass")
	for i in count:
		var whole := Node3D.new()
		whole.visible = false
		add_child(whole)
		_part(whole, "hull", cream, func(st: SurfaceTool) -> void:
			Craft.bevel_cyl(st, Vector3(0.0, 0.25, 0.0), WIDE, WIDE, TALL * 0.7, 28, 0.12)
			Craft.bevel_cyl(st, Vector3(0.0, TALL * 0.5 + 0.1, 0.0), WIDE * 0.96, WIDE * 0.55, 0.7, 28, 0.1))
		_part(whole, "fender", rubber, func(st: SurfaceTool) -> void:
			Craft.bevel_ring(st, Vector3(0.0, 0.1, 0.0), WIDE - 0.1, WIDE + 0.34, 0.75, 28, 0.16)
			Craft.bevel_ring(st, Vector3(0.0, TALL * 0.5 + 0.47, 0.0), WIDE * 0.34, WIDE * 0.5, 0.12, 24, 0.03))
		_part(whole, "keel", iron, func(st: SurfaceTool) -> void:
			Craft.bevel_cyl(st, Vector3(0.0, -TALL * 0.5, 0.0), WIDE * 0.5, WIDE * 0.85, 0.9, 24, 0.1)
			Craft.bolt_ring(st, Vector3(0.0, TALL * 0.5 + 0.34, 0.0), WIDE * 0.66, 10, 0.17, 0.16))
		_part(whole, "ring", brass, func(st: SurfaceTool) -> void:
			var upright := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, TALL * 0.5 + 0.95, 0.0))
			Craft.bevel_ring(st, Vector3.ZERO, 0.42, 0.68, 0.24, 20, 0.06, 0.5, upright))
		_floats.append(whole)
		var chain := Node3D.new()
		chain.visible = false
		add_child(chain)
		_part(chain, "chain", cream, _draw_chain)
		_chains.append(chain)


# Links that stand across each other in turn, and a round weight at the end.
static func _draw_chain(st: SurfaceTool) -> void:
	var count := floori(CHAIN_M / LINK_M)
	for k in count:
		var turned := Basis(Vector3.UP, PI * 0.5 * (k % 2)) * Basis(Vector3.RIGHT, PI * 0.5)
		Craft.bevel_ring(st, Vector3.ZERO, 0.36, 0.72, 0.3, 12, 0.07, 0.5, Transform3D(turned, Vector3.DOWN * (k + 0.5) * LINK_M))
	Craft.bevel_cyl(st, Vector3.DOWN * CHAIN_M, 0.9, 0.9, 0.8, 16, 0.12)


func _part(parent: Node3D, key: String, mat: Material, draw: Callable) -> void:
	var part := MeshInstance3D.new()
	part.mesh = Craft.cached_mesh("river_float_" + key, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		draw.call(st)
		st.generate_tangents()
		return st.commit())
	part.material_override = mat
	parent.add_child(part)


func bring(spots: Array[Vector3]) -> void:
	_spots = spots.duplicate()
	var _pushes := _push.resize(spots.size())
	var _times := _struck_at.resize(spots.size())
	_struck_at.fill(INF)
	_clock = 0.0
	moving = true
	step(0.0)


func fling(i: int, push: Vector3) -> void:
	_struck_at[i] = _clock
	_push[i] = push * KEEPS + Vector3(0.0, 9.0, 12.0)


func step(delta: float) -> void:
	_clock += delta
	for i in _spots.size():
		pose(i, _clock)
	moving = _clock < 12.0 and _spots.size() > 0
	if not moving:
		for node in _floats + _chains:
			node.visible = false


# Where float `i` is and how it lies, `t` seconds after the river brought it.
func pose(i: int, t: float) -> void:
	var whole := _floats[i]
	var chain := _chains[i]
	var since := t - _struck_at[i]
	whole.visible = since < FLIES_S and t >= i * STAGGER_S
	chain.visible = whole.visible
	if not whole.visible:
		return
	var come := clampf((t - i * STAGGER_S) / COMES_S, 0.0, 1.0)
	var over := 1.0 - pow(1.0 - come, 3.0) * cos(come * PI * 1.5)
	var still := MotionPrefs.reduced_motion
	var sway := Vector2.ZERO if still else Vector2(sin(t * 2.3 + i * 1.7), cos(t * 1.9 + i))
	var at := _spots[i] + Vector3(sway.x * 0.25, sway.y * 0.35 - (1.0 - over) * COMES_FROM_M, 0.0)
	var lies := Basis(Vector3.RIGHT, -LEAN + sway.y * 0.12) * Basis(Vector3.BACK, sway.x * 0.14)
	chain.position = at + Vector3.DOWN * (TALL * 0.5 + 0.4)
	chain.rotation.z = 0.0 if still else sway.x * 0.03
	# Let go of its float, the chain drops straight down.
	if since >= 0.0:
		chain.position += Vector3.DOWN * (6.0 * since + FALL * since * since)
		at += _push[i] * since + Vector3.DOWN * FALL * 0.5 * since * since
		var axle := Vector3.UP.cross(_push[i]).normalized() if absf(_push[i].normalized().y) < 0.98 else Vector3.RIGHT
		lies = Basis(axle, 0.0 if still else TAU * TURN_RPS * since) * lies
		var squash := 0.3 * exp(-since * 14.0)
		lies = lies * Basis.from_scale(Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5))
	whole.global_transform = Transform3D(lies, at)
