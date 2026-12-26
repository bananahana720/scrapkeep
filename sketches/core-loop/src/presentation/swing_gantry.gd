extends RefCounted
## The timber frame a rider hooks and swings under: two posts and a beam, each of four squared timbers held by iron.
## Its middle is the ground between the posts, the beam lies along x. One mesh for every frame of the same size.

const ThrowLook := preload("res://src/world/throw_look.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const SawnTimber := preload("res://src/presentation/sawn_timber.gd")

const KEY := 1910
## One timber, and how far its middle lies from the middle of the four.
const GAUGE := 0.88
const OFF := 0.44
## Half of all four together.
const BUNDLE := 0.88
const STRAP := 0.24
const BURIED_M := 1.5
const DIRT_M := 2.6
## Where the lower part of a post ends and the upper begins, in the middle between the joints of its timbers.
const JOIN_M := 9.5
## A post flies apart in timbers this long.
const LOG_M := 3.8
const LOW := 0
const HIGH := 1
const FOUR := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]


## The frame whole, and what it comes to when its posts are hit (swing_frame.gd): the beam alone, the upper and the lower part
## of one post, one short timber, and where such timbers lie in each of them. `high` is the middle of the beam, `half` how
## far out a post stands, `reach` how far out the beam goes.
static func pieces(look: ThrowLook, high: float, half: float, reach: float) -> Dictionary:
	var stick := SawnTimber.new(KEY)
	stick.beam(Vector3.DOWN * LOG_M * 0.5, Vector3.UP * LOG_M * 0.5, GAUGE, GAUGE, Vector3.RIGHT)
	var beam_logs := []
	var turned := Basis(Vector3.BACK, PI * 0.5)
	for x in range(-3, 4):
		for at: Vector2 in FOUR:
			beam_logs.append(Transform3D(turned, Vector3(x * LOG_M, high + at.x * OFF, at.y * OFF)))
	return {"high_m": high, "half": half, "reach": reach, "paints": {},
		"whole": build(look, high, half, reach), "top": _made(look, high, half, reach, [], true),
		"low": _made(look, high, 0.0, reach, [LOW], false), "high": _made(look, high, 0.0, reach, [HIGH], false),
		"log": stick.mesh(look), "low_logs": _stack(0.0, JOIN_M), "high_logs": _stack(JOIN_M, high), "beam_logs": beam_logs}


# Short timbers one on the other, four side by side.
static func _stack(from: float, to: float) -> Array:
	var out := []
	for level in floori((to - from) / LOG_M + 0.5):
		for at: Vector2 in FOUR:
			out.append(Transform3D(Basis.IDENTITY, Vector3(at.x * OFF, from + (level + 0.5) * LOG_M, at.y * OFF)))
	return out


static func build(look: ThrowLook, high: float, half: float, reach: float) -> ArrayMesh:
	return _made(look, high, half, reach, [LOW, HIGH], true)


static func _made(look: ThrowLook, high: float, half: float, reach: float, parts: Array, beam: bool) -> ArrayMesh:
	var timber := SawnTimber.new(KEY)
	var weld := ThrowLook.Weld.new()
	var iron := look.iron()
	timber.dirt_m = DIRT_M
	for side: float in ([-1.0, 1.0] if beam else [0.0]):
		if not parts.is_empty():
			_post(timber, weld, iron, side * half, high, parts)
	timber.dirt_m = 0.0
	if not beam:
		return timber.mesh(look, weld.mesh())
	_beam(timber, weld, iron, high, reach)
	for side: float in [-1.0, 1.0]:
		for z: float in [-OFF, OFF]:
			timber.beam(Vector3(side * (half - 0.6), high - 4.7, z), Vector3(side * (half - 4.3), high - 0.8, z), 0.56, 0.56, Vector3.BACK)
		# The plates that hold post and beam together.
		for face: float in [-1.0, 1.0]:
			var out := Vector3(0.0, 0.0, face)
			var at := Vector3(side * half, high, face * (BUNDLE + 0.03))
			weld.box(iron, Vector3(1.5, 1.5, 0.07), at)
			weld.box(iron, Vector3(0.9, 1.5, 0.07), at + Vector3.DOWN * 1.4)
			for y: float in [0.5, -0.5, -1.8]:
				weld.rivets(iron, at + Vector3(-0.7, y, face * 0.03), at + Vector3(0.7, y, face * 0.03), 3 if y > -1.0 else 2, out, 0.1)
	# What the lamp hangs from.
	weld.rod(iron, Vector3(0.0, high - BUNDLE, 0.0), Vector3(0.0, high - 1.5, 0.0), 0.07, 8)
	return timber.mesh(look, weld.mesh())


## A post is as wide as the ball, and nothing solid keeps the lens out of it. So it opens for the ball as the masts do.
static func open(frame: MeshInstance3D, paints: Dictionary) -> void:
	ClearViewProps.mark(frame, paints)


## Drawn once out of sight, so the first frame that comes into view costs nothing.
static func warm_materials() -> Array:
	var look := ThrowLook.new()
	var out := []
	out.append_array(SawnTimber.paints(look))
	out.append(look.iron())
	return out.map(func(paint: Material) -> Material: return ClearViewProps.material(paint))


static func _post(timber: SawnTimber, weld: ThrowLook.Weld, iron: Material, x: float, high: float, parts: Array) -> void:
	for i in 4:
		var at := Vector3(x + FOUR[i].x * OFF, 0.0, FOUR[i].y * OFF)
		# No timber is this long: each is pieced, two of them higher up.
		var joint := 7.6 if i % 2 == 0 else 11.4
		if LOW in parts:
			timber.beam(at + Vector3.DOWN * BURIED_M, at + Vector3.UP * (joint - 0.01), GAUGE, GAUGE, Vector3.RIGHT)
		if HIGH in parts:
			timber.beam(at + Vector3.UP * (joint + 0.01), at + Vector3.UP * (high - BUNDLE), GAUGE, GAUGE, Vector3.RIGHT)
	if LOW in parts:
		weld.box(iron, Vector3(2.0, 0.9, 2.0), Vector3(x, 0.1, 0.0))
	for y: float in [2.6, 7.0, 8.2, 10.8, 12.0, high - 4.9]:
		if (LOW if y < JOIN_M else HIGH) in parts:
			_strap(weld, iron, Vector3(x, y, 0.0), Vector3.UP)


static func _beam(timber: SawnTimber, weld: ThrowLook.Weld, iron: Material, high: float, reach: float) -> void:
	for i in 4:
		var at := Vector3(0.0, high + FOUR[i].x * OFF, FOUR[i].y * OFF)
		var joint := -4.4 if i % 2 == 0 else 3.6
		# Sawn by hand: no two end alike.
		timber.beam(at + Vector3.LEFT * (reach - 0.09 * i), at + Vector3.RIGHT * (joint - 0.01), GAUGE, GAUGE, Vector3.UP)
		timber.beam(at + Vector3.RIGHT * (joint + 0.01), at + Vector3.RIGHT * (reach - 0.09 * (3 - i)), GAUGE, GAUGE, Vector3.UP)
	for x: float in [-reach + 0.55, -5.0, -3.8, 0.0, 3.0, 4.2, reach - 0.55]:
		_strap(weld, iron, Vector3(x, high, 0.0), Vector3.RIGHT)


# An iron band round all four, a bolt into each timber from every side.
static func _strap(weld: ThrowLook.Weld, iron: Material, at: Vector3, along: Vector3) -> void:
	var size := Vector3.ONE * (2.0 * BUNDLE + 0.1)
	size[along.max_axis_index()] = STRAP
	weld.box(iron, size, at)
	for out: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		if absf(out.dot(along)) > 0.5:
			continue
		var across := out.cross(along) * BUNDLE
		weld.rivets(iron, at + out * (BUNDLE + 0.05) - across, at + out * (BUNDLE + 0.05) + across, 2, out, 0.09)
