extends RefCounted

const Palette := preload("res://src/core/palette.gd")

# How a machine's parts move in one turn of the park's tick (src/core/work_tick.gd). Every pose comes from
# the work done so far and nothing else, so all machines stand still together and hurry together.
# Moves, one row per part (metres and radians in the machine's own space):
#   drop   waits `rise` metres above its place, goes `by` from there on the tick and creeps back
#   turn   one `step` round `axis` through `pivot` on the tick, easing on a little until the next
#   tip    turns by `step` round `axis` through `pivot` on the tick and creeps back
#   trade  goes `by` on every other tick, from the start or (`odd`) one tick later. `line` hangs a rope of
#          that thickness from the part's top to where it hung before
#   cross  runs from `from` to `to` on one tick and back on the next
#   sway   a dark arm with two crossed pale blades, next to the part `beside`, that stands at `at` and flies to
#          its other side on every tick, like a metronome, fastest on the tick itself, where the knock sounds.
#          It swings on until the next one, so it stands still only when a tick is late. The blades stay above
#          any jump
# The blow takes STRIKE of a turn. A part is wound up at the whole turn, which is where a late tick finds it.
const STRIKE := 0.24
const CREEP := 0.16
const SHUTTLE_M := Vector3(1.5, 0.5, 0.5)
const LINE_TOP_M := 0.02
const ARM_M := Vector3(0.32, 5.6, 0.32)
const BLADE_M := Vector3(1.8, 1.9, 0.14)
# The blade's own light, so its side in the shade stays pale before a grey cloud. Too weak to glow.
const BLADE_SHADE := 0.75
const ARM_LEAN := 0.6
const ARM_BLOW := 0.65
const IRON := "nb3_w1_sluice_iron"
const LINEN := "nb3_w3_sailcloth_canopy"
const SCAN := "res://assets/textures/pbr/%s_%s.png"
const SCAN_M := 2.6
# Neither straight at the door nor along the wall, so the arm shows from every side.
const ARM_AXIS := Vector3(0.57, 0.0, 0.82)

enum Move { DROP, TURN, TIP, TRADE, CROSS, SWAY }
const MOVES := {"drop": Move.DROP, "turn": Move.TURN, "tip": Move.TIP, "trade": Move.TRADE, "cross": Move.CROSS, "sway": Move.SWAY}


class Stroke:
	var move := Move.DROP
	var node: Node3D
	var home := Transform3D.IDENTITY
	var by := Vector3.ZERO
	var axis := Vector3.UP
	var pivot := Vector3.ZERO
	var step := 0.0
	var odd := 0
	var line: Node3D


static func bind(visual: Node3D, rows: Array) -> Array[Stroke]:
	var out: Array[Stroke] = []
	for row: Dictionary in rows:
		var s := Stroke.new()
		s.move = MOVES[row["move"]]
		match s.move:
			Move.CROSS:
				s.node = _shuttle(visual, row)
			Move.SWAY:
				s.node = _arm(visual, row)
			_:
				s.node = visual.find_child(row["node"], true, false) as Node3D
		if s.node == null:
			continue
		s.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		s.home = s.node.transform.translated(Vector3.UP * float(row.get("rise", 0.0)))
		s.by = row["to"] - row["from"] if s.move == Move.CROSS else row.get("by", Vector3.ZERO)
		s.axis = (row.get("axis", ARM_AXIS if s.move == Move.SWAY else Vector3.UP) as Vector3).normalized()
		s.pivot = row.get("pivot", s.home.origin)
		s.step = row.get("step", 0.0)
		s.odd = int(row.get("odd", false))
		if row.has("line"):
			s.line = _line(s.node, row)
		out.append(s)
	return out


static func pose(strokes: Array[Stroke], work: float) -> void:
	var turn := floori(work)
	var share := work - turn
	var struck := _struck(share)
	var wound := struck * (1.0 - smoothstep(STRIKE, 1.0, share))
	for s in strokes:
		match s.move:
			Move.DROP:
				s.node.position = s.home.origin + s.by * wound
			Move.TURN:
				_turn(s, (turn - 1 + struck * (1.0 - CREEP) + share * CREEP) * s.step)
			Move.TIP:
				_turn(s, wound * s.step)
			Move.SWAY:
				var there := float(turn & 1) * 2.0 - 1.0
				var flown := 1.0 - pow(1.0 - minf(share / STRIKE, 1.0), 2.0)
				_turn(s, there * ARM_LEAN * (lerpf(share, flown, ARM_BLOW) * 2.0 - 1.0))
			_:
				var at := to_and_fro(work + s.odd)
				s.node.position = s.home.origin + s.by * at
				if s.line != null:
					s.line.scale.y = maxf(at * -s.by.y, 0.001)


# Where an arm's blades are in the middle of their swing.
static func blade_of(s: Stroke) -> Vector3:
	return s.node.get_parent_node_3d().global_transform * (s.home.origin + Vector3.UP * (ARM_M.y - BLADE_M.y * 0.5))


# Runs from 0 to 1 on one tick and back to 0 on the next, with a slow slip on after each blow.
static func to_and_fro(work: float) -> float:
	var turn := floori(work)
	var there := float(turn & 1)
	return lerpf(1.0 - there, there, _struck(work - turn) * (1.0 - CREEP) + (work - turn) * CREEP)


static func _struck(share: float) -> float:
	var done := minf(share / STRIKE, 1.0)
	return done * done


static func _turn(s: Stroke, angle: float) -> void:
	var by := Basis(s.axis, angle)
	s.node.transform = Transform3D(by * s.home.basis, s.pivot + by * (s.home.origin - s.pivot))


# A rope from the part's top up to where it hung, one metre long before pose() stretches it.
static func _line(part: Node3D, row: Dictionary) -> Node3D:
	var rope := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(row["line"], 1.0, row["line"])
	rope.mesh = mesh
	rope.position.y = 0.5
	rope.material_override = _paint_of(part, -1)
	var hung := Node3D.new()
	hung.name = "Line"
	hung.position = Vector3.UP * (float(row["top"]) - LINE_TOP_M)
	hung.add_child(rope)
	part.add_child(hung)
	return hung


static func _shuttle(visual: Node3D, row: Dictionary) -> Node3D:
	var frame := visual.find_child(row["paint"], true, false) as Node3D
	if frame == null:
		return null
	var shuttle := MeshInstance3D.new()
	shuttle.name = "Shuttle"
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 7
	shuttle.mesh = mesh
	shuttle.material_override = _paint_of(frame, 0)
	shuttle.scale = SHUTTLE_M
	shuttle.position = row["from"]
	frame.get_parent().add_child(shuttle)
	return shuttle


static func _arm(visual: Node3D, row: Dictionary) -> Node3D:
	var beside := visual.find_child(row["beside"], true, false)
	if beside == null:
		return null
	var arm := MeshInstance3D.new()
	arm.name = "Arm"
	var mesh := ArrayMesh.new()
	var blade := Vector3.UP * (ARM_M.y - BLADE_M.y * 0.5)
	_paint_boxes(mesh, ARM_M, [Transform3D(Basis.IDENTITY, Vector3.UP * ARM_M.y * 0.5)], Palette.CABLE, IRON, 0.0)
	_paint_boxes(mesh, BLADE_M, [Transform3D(Basis.IDENTITY, blade), Transform3D(Basis(Vector3.UP, PI * 0.5), blade)], Palette.LEDGER_CREAM, LINEN, BLADE_SHADE)
	arm.mesh = mesh
	arm.position = row["at"]
	beside.get_parent().add_child(arm)
	return arm


static func _paint_boxes(mesh: ArrayMesh, size: Vector3, places: Array[Transform3D], paint: Color, scan: String, own_light: float) -> void:
	var box := BoxMesh.new()
	box.size = size
	var coat := StandardMaterial3D.new()
	coat.albedo_color = paint
	coat.emission_enabled = own_light > 0.0
	coat.emission = paint * own_light
	coat.normal_enabled = true
	coat.normal_texture = load(SCAN % [scan, "normal"])
	coat.roughness_texture = load(SCAN % [scan, "roughness"])
	coat.uv1_triplanar = true
	coat.uv1_scale = Vector3.ONE / SCAN_M
	var part := SurfaceTool.new()
	for place in places:
		part.append_from(box, 0, place)
	part.set_material(coat)
	part.commit(mesh)


static func _paint_of(part: Node3D, surface: int) -> Material:
	var mesh := part as MeshInstance3D
	if mesh == null or mesh.mesh == null:
		return null
	return mesh.get_active_material(posmod(surface, mesh.mesh.get_surface_count()))
