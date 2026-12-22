extends RefCounted

# How a machine's parts move in one turn of the park's tick (src/core/work_tick.gd). Every pose comes from
# the work done so far and nothing else, so all machines stand still together and hurry together.
# Moves, one row per part (metres and radians in the machine's own space):
#   drop   waits `rise` metres above its place, goes `by` from there on the tick and creeps back
#   turn   one `step` round `axis` through `pivot` on the tick, easing on a little until the next
#   tip    turns by `step` round `axis` through `pivot` on the tick and creeps back
#   trade  goes `by` on every other tick, from the start or (`odd`) one tick later. `line` hangs a rope of
#          that thickness from the part's top to where it hung before
#   cross  runs from `from` to `to` on one tick and back on the next
# The blow takes STRIKE of a turn. A part is wound up at the whole turn, which is where a late tick finds it.
const STRIKE := 0.24
const CREEP := 0.16
const SHUTTLE_M := Vector3(1.5, 0.5, 0.5)
const LINE_TOP_M := 0.02

enum Move { DROP, TURN, TIP, TRADE, CROSS }
const MOVES := {"drop": Move.DROP, "turn": Move.TURN, "tip": Move.TIP, "trade": Move.TRADE, "cross": Move.CROSS}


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
		s.node = _shuttle(visual, row) if s.move == Move.CROSS else visual.find_child(row["node"], true, false) as Node3D
		if s.node == null:
			continue
		s.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		s.home = s.node.transform.translated(Vector3.UP * float(row.get("rise", 0.0)))
		s.by = row["to"] - row["from"] if s.move == Move.CROSS else row.get("by", Vector3.ZERO)
		s.axis = (row.get("axis", Vector3.UP) as Vector3).normalized()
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
			_:
				var at := to_and_fro(work + s.odd)
				s.node.position = s.home.origin + s.by * at
				if s.line != null:
					s.line.scale.y = maxf(at * -s.by.y, 0.001)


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


static func _paint_of(part: Node3D, surface: int) -> Material:
	var mesh := part as MeshInstance3D
	if mesh == null or mesh.mesh == null:
		return null
	return mesh.get_active_material(posmod(surface, mesh.mesh.get_surface_count()))
