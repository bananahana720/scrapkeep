extends RefCounted

# What an earned shell bolts onto the rolling ball. Every pilot rolls in the same plating, so a shell shows by what sits on
# it: one kind of thing each, big enough to tell apart at play distance and spread over the whole ball, so that it shows
# from every side and at any speed. It is drawn only. The ball's body does not change.

const NODE := "ShellRelief"
# From just inside the plating, where nothing shows through the window, to a hand's breadth over the collider: from behind,
# a ball shows its fittings mostly by its outline. The rolling coat lies between the two (roll_glass.gd).
const FOOT := 0.95
const REACH := 1.13

const FELT := Color("9a9184")
const BONE := Color("e2d7b8")
const INK := Color("20262a")
const WOOD := Color("a87448")
const LEATHER := Color("4a3428")
const COPPER := Color("c98a55")
const PLUM := Color("8a4468")
const VERDIGRIS := Color("79b8aa")

const BUILDERS := {
	"shell_sable_felt": &"_felt_pads",
	"shell_rivet_calibrated": &"_dial_marks",
	"shell_kest_roost": &"_perches",
	"shell_tarn_redjaw_teeth": &"_teeth",
	"shell_tally_abacus": &"_beads",
	"shell_cannon_choir": &"_organ_pipes",
}

static var _meshes := {}


static func reset_for_tests() -> void:
	_meshes.clear()


static func has(shell: String) -> bool:
	return BUILDERS.has(shell)


# Takes the old shell's fittings off the rolling body and puts this one's on. An empty or plain shell leaves it bare.
static func fit(core: Node3D, shell: String, mat: Material) -> MeshInstance3D:
	var old := core.get_node_or_null(NODE)
	if old != null:
		core.remove_child(old)
		old.free()
	if not has(shell):
		return null
	var view := MeshInstance3D.new()
	view.name = NODE
	view.mesh = mesh_of(shell)
	view.set_surface_override_material(0, mat)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.add_child(view)
	return view


static func mesh_of(shell: String) -> ArrayMesh:
	if not _meshes.has(shell):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		(load("res://src/presentation/shell_relief.gd") as GDScript).call(BUILDERS[shell], st)
		_meshes[shell] = st.commit()
	return _meshes[shell]


# Felt Rig: thick round pads, each on a pale stitched rim.
static func _felt_pads(st: SurfaceTool) -> void:
	for at in _spread(36):
		_stud(st, at, _across(at), 0.235, 0.225, FOOT, 1.015, 10, BONE)
		_stud(st, at, _across(at), 0.190, 0.130, 1.015, 1.085, 10, FELT)


# Calibrated: pale marks standing on dark rings, set out like the edge of a dial, every fourth one long and high.
static func _dial_marks(st: SurfaceTool) -> void:
	for along: float in [-0.84, -0.45, 0.0, 0.45, 0.84]:
		_hoop(st, Vector3.RIGHT, along, 0.075, 1.02, 40, INK)
		var marks := 4 * int(round(8.0 * sqrt(1.0 - along * along)))
		for i in marks:
			var tall := i % 4 == 0
			var at := _on_hoop(Vector3.RIGHT, along, TAU * i / marks)
			_block(st, at, Vector3.RIGHT.slide(at).normalized(), 0.165 if tall else 0.085, 0.042 if tall else 0.028, 1.0, 1.105 if tall else 1.06, BONE)


# Roost Frame: bent perches crossing all round, bound with pale cord where they meet.
static func _perches(st: SurfaceTool) -> void:
	var axes := _girdles()
	for i in axes.size():
		_ring(st, axes[i], 0.050, 1.02, 40, WOOD)
		for j in range(i + 1, axes.size()):
			var knot := axes[i].cross(axes[j]).normalized()
			for at: Vector3 in [knot, -knot]:
				_stud(st, at, _across(at), 0.120, 0.080, 0.98, 1.10, 8, BONE)


# Redjaw Teeth: pale teeth standing out all round, each in a dark gum.
static func _teeth(st: SurfaceTool) -> void:
	for at in _spread(44):
		var side := _across(at)
		_stud(st, at, side, 0.150, 0.115, FOOT, 1.015, 8, LEATHER)
		_stud(st, at, side, 0.095, 0.060, 1.015, 1.07, 6, BONE)
		_stud(st, at, side, 0.060, 0.006, 1.07, REACH, 6, BONE)


# Abacus Lattice: round beads threaded on dark rods, pushed together in groups with room between them.
static func _beads(st: SurfaceTool) -> void:
	for i in 6:
		var x := lerpf(-0.86, 0.86, i / 5.0)
		_hoop(st, Vector3.RIGHT, x, 0.022, 1.025, 32, INK)
		var slots := int(round(TAU * sqrt(1.0 - x * x) / 0.27))
		for k in slots:
			if k % 5 < 4:
				var at := _on_hoop(Vector3.RIGHT, x, TAU * (k + 0.5 * (i % 2)) / slots)
				@warning_ignore("integer_division")
				var tone := COPPER if (k / 5 + i) % 2 == 0 else PLUM
				_stud(st, at, _across(at), 0.080, 0.125, 0.96, 1.02, 6, tone, false)
				_stud(st, at, _across(at), 0.125, 0.070, 1.02, 1.095, 6, tone)


# Choir Barrel: organ pipes side by side round the ball, long and short in steps, each with a mouth and capped ends.
static func _organ_pipes(st: SurfaceTool) -> void:
	const PIPES := 18
	const STEPS: Array[float] = [1.02, 0.80, 0.58]
	for i in PIPES:
		var around := TAU * i / PIPES
		var out := Vector3(0.0, cos(around), sin(around))
		var reach := STEPS[i % STEPS.size()]
		_bent_bar(st, out, reach, 0.095, 1.06, VERDIGRIS)
		for end: float in [-1.0, 1.0]:
			var tip := (out * cos(reach) + Vector3.RIGHT * sin(reach) * end).normalized()
			_block(st, tip, Vector3.RIGHT.slide(tip).normalized(), 0.050, 0.115, FOOT, 1.09, COPPER)
		_block(st, (out + Vector3.RIGHT * 0.24).normalized(), Vector3.RIGHT.slide((out + Vector3.RIGHT * 0.24).normalized()).normalized(), 0.080, 0.050, 1.0, 1.072, INK)


# Six circles spread evenly about the ball, by the axis each one runs round.
static func _girdles() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for axis: Vector3 in [Vector3(0, 1, 1.618), Vector3(0, -1, 1.618), Vector3(1, 1.618, 0), Vector3(-1, 1.618, 0), Vector3(1.618, 0, 1), Vector3(1.618, 0, -1)]:
		out.append(axis.normalized())
	return out


static func _spread(count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in count:
		var y := 1.0 - 2.0 * (i + 0.5) / count
		var turn := PI * (3.0 - sqrt(5.0)) * i
		out.append(Vector3(cos(turn) * sqrt(1.0 - y * y), y, sin(turn) * sqrt(1.0 - y * y)))
	return out


static func _across(at: Vector3) -> Vector3:
	return (Vector3.RIGHT if absf(at.x) < 0.9 else Vector3.UP).slide(at).normalized()


# A place on the circle that runs round this axis, this far along it.
static func _on_hoop(axis: Vector3, along: float, around: float) -> Vector3:
	var side := _across(axis)
	return axis * along + (side * cos(around) + axis.cross(side) * sin(around)) * sqrt(1.0 - along * along)


# A flat-topped piece with a corner at every step round the direction it stands in.
static func _stud(st: SurfaceTool, at: Vector3, side: Vector3, wide_foot: float, wide_top: float, foot: float, top: float, corners: int, tone: Color, lid := true) -> void:
	var up := at.cross(side)
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for i in corners:
		var turn := TAU * i / corners
		var off := side * cos(turn) + up * sin(turn)
		low.append((at + off * wide_foot).normalized() * foot)
		high.append((at + off * wide_top).normalized() * top)
	_wall(st, low, high, at * foot, tone, lid)


static func _block(st: SurfaceTool, at: Vector3, side: Vector3, along: float, across: float, foot: float, top: float, tone: Color) -> void:
	var up := at.cross(side)
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for corner in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var off: Vector3 = side * along * corner.x + up * across * corner.y
		low.append((at + off).normalized() * foot)
		high.append((at + off * 0.94).normalized() * top)
	_wall(st, low, high, at * foot, tone)


# A flat band that runs round this axis.
static func _hoop(st: SurfaceTool, axis: Vector3, along: float, half_wide: float, top: float, steps: int, tone: Color) -> void:
	for i in steps:
		var a := _on_hoop(axis, along, TAU * i / steps)
		var b := _on_hoop(axis, along, TAU * (i + 1) / steps)
		_bar(st, a, b, axis.slide(a).normalized() * half_wide, axis.slide(b).normalized() * half_wide, top, tone)


static func _bent_bar(st: SurfaceTool, out: Vector3, reach: float, half_wide: float, top: float, tone: Color) -> void:
	const STEPS := 10
	var side := Vector3.RIGHT.cross(out) * half_wide
	for i in STEPS:
		var a := lerpf(-reach, reach, float(i) / STEPS)
		var b := lerpf(-reach, reach, float(i + 1) / STEPS)
		_bar(st, out * cos(a) + Vector3.RIGHT * sin(a), out * cos(b) + Vector3.RIGHT * sin(b), side, side, top, tone, 0.45)


# One step of a band: a flat top, or with a narrow one a rounded back, and both sides.
static func _bar(st: SurfaceTool, a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3, top: float, tone: Color, narrow := 0.9) -> void:
	var inner := (a + b) * 0.5 * FOOT
	var mid := lerpf(FOOT, top, 0.6)
	var last_a: Vector3
	var last_b: Vector3
	var rail := [[1.0, FOOT], [1.0, mid], [narrow, top], [-narrow, top], [-1.0, mid], [-1.0, FOOT]]
	for i in rail.size():
		var at_a: Vector3 = (a + side_a * rail[i][0]).normalized() * rail[i][1]
		var at_b: Vector3 = (b + side_b * rail[i][0]).normalized() * rail[i][1]
		if i > 0:
			_quad(st, last_a, last_b, at_b, at_a, inner, tone)
		last_a = at_a
		last_b = at_b


# A round rod bent into a circle, about this axis and this far along it.
static func _ring(st: SurfaceTool, axis: Vector3, thick: float, radius: float, steps: int, tone: Color, along := 0.0) -> void:
	const SIDES := 6
	for i in steps:
		var spots := []
		for k in [i, i + 1]:
			var out := _on_hoop(axis, along, TAU * float(k) / steps)
			var over := axis.slide(out).normalized()
			var ring := []
			for s in SIDES:
				var bend := TAU * float(s) / SIDES
				ring.append(out * radius + (out * cos(bend) + over * sin(bend)) * thick)
			spots.append([ring, out * radius])
		for s in SIDES:
			var n := (s + 1) % SIDES
			_quad(st, spots[0][0][s], spots[0][0][n], spots[1][0][n], spots[1][0][s], (spots[0][1] + spots[1][1]) * 0.5, tone)


static func _wall(st: SurfaceTool, low: Array[Vector3], high: Array[Vector3], inner: Vector3, tone: Color, lid := true) -> void:
	var middle := Vector3.ZERO
	for point in high:
		middle += point / high.size()
	for i in low.size():
		var j := (i + 1) % low.size()
		_quad(st, low[i], low[j], high[j], high[i], inner, tone)
		if lid:
			_face(st, high[i], high[j], middle, inner, tone)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inner: Vector3, tone: Color) -> void:
	_face(st, a, b, c, inner, tone)
	_face(st, a, c, d, inner, tone)


# Every face looks away from the inside of its piece, whichever way round its corners came.
static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inner: Vector3, tone: Color) -> void:
	var out := (c - a).cross(b - a)
	if out.length_squared() < 1e-12:
		return
	var turned := out.dot((a + b + c) / 3.0 - inner) < 0.0
	# Alpha 0: the paint of the ball does not take on the fittings, so shell and paint show together.
	st.set_color(Color(tone.srgb_to_linear(), 0.0))
	st.set_normal((-out if turned else out).normalized())
	for point in [a, c, b] if turned else [a, b, c]:
		st.add_vertex(point)
