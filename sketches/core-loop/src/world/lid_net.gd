extends Node3D

# The net over a floor that can open, seen from its hinge: the net under the parks again, tied closer, with its corners
# cut level with the boards that lie over the corners of the hole. A rope runs round its edge and is tied to a ring on
# the planks every few metres. When the floor opens everything turns with the net, but the rings and the cords at the
# hinge stay. A picture only, no collision.

const Bodies := preload("res://src/world/enemy_camp_bodies.gd")
const NET := preload("res://assets/materials/highdraft/rope_net.gdshader")
const STRANDS := preload("res://assets/textures/pbr/w3_tarred_rope_albedo.png")
const RING := "res://assets/models/world_three/hd_net_ring.glb"

const WORLD := 3
# All of the net shows from the deck, up to the lens: you roll on it.
const LOOK := {
	"swings": true, "cord_step": 1.5, "cord_width": 0.15, "rope_step": 6.0, "rope_width": 0.4,
	"mesh_high": Vector2(-2000.0, -1000.0), "mesh_far": Vector2(340.0, 240.0), "ropes_far": Vector2(300.0, 360.0),
	"hemp": Color("f2e6cb"), "hemp_far": Color("cfc3a8"),
	"lens_near": Vector2(-2.0, -1.0),
}
# The deck is measured this far outside the hole's corners, as the lid itself is.
const DECK_OUT_M := 8.0
# How high the net and the planks lie over the deck.
const UP_M := 0.01
const PLANKS_UP_M := 0.11
# How far the net reaches past the sides of the hole, and how much of each corner is cut off.
const REACH_M := 0.45
const CUT_M := 1.6
const ROPE_M := 0.13
const ROPE_SIDES := 8
# The strands are photographed tarred, this is hemp.
const ROPE_TINT := Color(1.6, 1.7, 1.58)
# It is drawn out a little at every tie and lies slack between them.
const ROPE_SLACK_M := 0.035
const TIE_M := 0.045
const TIE_SIDES := 5
# Twice round the rope, from the top of its outer side to the foot of it.
const TIE_FROM_RAD := 1.1
const TIE_TO_RAD := 11.5
const TIE_STEPS := 15
const TIE_STEP_M := 2.4
const TIES := 9
# A cut corner has two, this far to either side of its middle.
const TIE_ASIDE_M := 0.65
# Where the rings lie: outside the sides of the hole, and outside the lip that cuts its corners.
const RING_OUT_M := 1.08
const RING_CORNER_OUT_M := 0.13
const RING_SCALE := 1.4
const EYE := Vector3(0.0, 0.085, 0.07)
const TIES_SEEN_M := 220.0

var _falls: Node3D
var _frame := {}
var _half := Vector2.ZERO
var _deck := {}
var _hinge := Vector3.ZERO


func setup(frame: Dictionary, height: Callable, hinge: Vector3) -> void:
	_frame = frame
	_half = Vector2(float(frame["width"]), float(frame["length"])) * 0.5
	_hinge = hinge
	position = hinge
	for side: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var p := _over(side * (_half + Vector2.ONE * DECK_OUT_M))
		_deck[side] = float(height.call(p.x, p.y))
	var edge := outline()
	_falls = _net(edge)
	add_child(_falls)
	var rings := ring_spots()
	var falling := _tool()
	var staying := _tool()
	_tube(falling, _slack(edge), ROPE_M, ROPE_SIDES, true)
	for ring: Transform3D in rings:
		var at_hinge := ring.basis.z.normalized().dot(Vector3(_frame["along"].x, 0.0, _frame["along"].y)) < -0.9
		_tie(staying if at_hinge else falling, ring, edge)
	_falls.add_child(_ropes(falling))
	add_child(_ropes(staying))
	add_child(_rings(rings))


func turn(to: Basis) -> void:
	_falls.basis = to


# The edge of the net seen from the hinge, two points a corner. The side at the hinge lies in the hinge itself.
func outline() -> PackedVector3Array:
	var far := _half + Vector2.ONE * REACH_M
	var out := PackedVector3Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at := Vector2(corner.x * far.x, _half.y if corner.y > 0.0 else -far.y)
		var a := _spot(at - Vector2(0.0, corner.y * CUT_M), UP_M)
		var b := _spot(at - Vector2(corner.x * CUT_M, 0.0), UP_M)
		out.append_array(PackedVector3Array([a, b] if corner.x * corner.y > 0.0 else [b, a]))
	return out


# Where the rings lie on the planks, seen from the hinge. Each looks at the net along its z.
func ring_spots() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for side: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
		for i in TIES:
			var u := (i - (TIES - 1) * 0.5) * TIE_STEP_M
			out.append(_ring(side * (_half + Vector2.ONE * RING_OUT_M) + side.orthogonal() * u, side))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		for u: float in [-TIE_ASIDE_M, TIE_ASIDE_M]:
			var away := corner.normalized()
			out.append(_ring(corner * _half + away * RING_CORNER_OUT_M + away.orthogonal() * u, away))
	return out


func _ring(at: Vector2, away: Vector2) -> Transform3D:
	var out: Vector2 = _frame["across"] * away.x + _frame["along"] * away.y
	var z := Vector3(-out.x, 0.0, -out.y)
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z).scaled(Vector3.ONE * RING_SCALE), _spot(at, PLANKS_UP_M))


# x across the hole and y along it, from its middle, as a place in the world.
func _over(at: Vector2) -> Vector2:
	return _frame["at"] + _frame["across"] * at.x + _frame["along"] * at.y


func _spot(at: Vector2, up: float) -> Vector3:
	var p := _over(at)
	var s := at / (_half + Vector2.ONE * DECK_OUT_M) * 0.5 + Vector2.ONE * 0.5
	var y := lerpf(lerpf(_deck[Vector2(-1, -1)], _deck[Vector2(1, -1)], s.x), lerpf(_deck[Vector2(-1, 1)], _deck[Vector2(1, 1)], s.x), s.y)
	return Vector3(p.x, y + up, p.y) - _hinge


func _net(edge: PackedVector3Array) -> MeshInstance3D:
	var tool := _tool()
	for i in range(1, edge.size() - 1):
		for p: Vector3 in [edge[0], edge[i], edge[i + 1]]:
			tool.add_vertex(p)
	tool.generate_normals()
	var net := ShaderMaterial.new()
	net.shader = NET
	for what: String in LOOK:
		net.set_shader_parameter(what, LOOK[what])
	return _view(tool.commit(), net)


func _slack(edge: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in edge.size():
		var a := edge[i]
		var b := edge[(i + 1) % edge.size()]
		out.append(a)
		if a.distance_to(b) < TIE_STEP_M * TIES * 0.5:
			continue
		var way := (b - a).normalized()
		var away := way.cross(Vector3.UP).normalized()
		away *= signf(away.dot((a + b) * 0.5 - (edge[0] + edge[4]) * 0.5))
		for k in range(1 - TIES, TIES):
			var tied := posmod(k + TIES - 1, 2) == 0
			out.append((a + b) * 0.5 + way * k * TIE_STEP_M * 0.5 + away * (ROPE_SLACK_M if tied else -ROPE_SLACK_M))
	return out


# From the ring twice round the rope at the edge and back.
func _tie(tool: SurfaceTool, ring: Transform3D, edge: PackedVector3Array) -> void:
	var held := Vector3.INF
	for i in edge.size():
		var p := Geometry3D.get_closest_point_to_segment(ring.origin, edge[i], edge[(i + 1) % edge.size()])
		if p.distance_to(ring.origin) < held.distance_to(ring.origin):
			held = p
	var eye := ring * (EYE / RING_SCALE)
	var out := (ring.origin - held)
	out.y = 0.0
	out = out.normalized()
	var way := out.cross(Vector3.UP)
	var round_m := ROPE_M + TIE_M * 0.8
	var line := PackedVector3Array([eye + way * 0.03 - Vector3.UP * 0.04])
	for i in TIE_STEPS + 1:
		var t := float(i) / TIE_STEPS
		var a := lerpf(TIE_FROM_RAD, TIE_TO_RAD, t)
		line.append(held + (out * cos(a) + Vector3.UP * sin(a)) * round_m + way * lerpf(0.09, -0.09, t))
	line.append(eye - way * 0.03 - Vector3.UP * 0.04)
	_tube(tool, line, TIE_M, TIE_SIDES, false)


func _tube(tool: SurfaceTool, line: PackedVector3Array, thick: float, sides: int, closed: bool) -> void:
	var count := line.size()
	var run := 0.0
	var before := PackedVector3Array()
	var before_out := PackedVector3Array()
	var side := Vector3.ZERO
	for i in count + (1 if closed else 0):
		var p := line[i % count]
		var back := line[(i - 1 + count) % count] if closed or i > 0 else p
		var on := line[(i + 1) % count] if closed or i < count - 1 else p
		var way := ((p - back).normalized() + (on - p).normalized()).normalized()
		# Carried along from the ring before, so the tube never twists.
		side = (side - way * side.dot(way)).normalized() if i > 0 else way.cross(Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT).normalized()
		var top := side.cross(way)
		# Round a bend the tube is cut at a slant, so it keeps its width there.
		var wide := 1.0 / maxf((p - back).normalized().dot(way), 0.5) if closed else 1.0
		var ring := PackedVector3Array()
		var outs := PackedVector3Array()
		for k in sides:
			var a := TAU * k / sides
			outs.append(side * cos(a) + top * sin(a))
			ring.append(p + (side * cos(a) * wide + top * sin(a)) * thick)
		var from := run
		run += p.distance_to(back) / (thick * 6.5) if i > 0 else 0.0
		if i > 0:
			for k in sides:
				var n := (k + 1) % sides
				for corner: Array in [[before, before_out, k, k, from], [ring, outs, k, k, run], [before, before_out, n, k + 1, from], [before, before_out, n, k + 1, from], [ring, outs, k, k, run], [ring, outs, n, k + 1, run]]:
					tool.set_normal(corner[1][corner[2]])
					tool.set_uv(Vector2(float(corner[3]) / sides, corner[4]))
					tool.add_vertex(corner[0][corner[2]])
		before = ring
		before_out = outs


func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


func _ropes(tool: SurfaceTool) -> MeshInstance3D:
	var hemp := StandardMaterial3D.new()
	hemp.albedo_texture = STRANDS
	hemp.albedo_color = ROPE_TINT
	hemp.roughness = 0.95
	hemp.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.index()
	return _view(tool.commit(), hemp)


func _view(mesh: Mesh, finish: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = finish
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


func _rings(at: Array[Transform3D]) -> MultiMeshInstance3D:
	var source := (load(RING) as PackedScene).instantiate() as Node3D
	Bodies.apply_surfaces(source, WORLD, false)
	var part: MeshInstance3D = source.find_children("*", "MeshInstance3D", true, false)[0]
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = part.mesh
	many.instance_count = at.size()
	for i in at.size():
		many.set_instance_transform(i, at[i])
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.material_override = part.get_active_material(0)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = TIES_SEEN_M
	source.free()
	return view
