extends MeshInstance3D

# One rope between two points of the world: a straight bar when it is taut, a hanging
# curve when it is slack.

const Palette := preload("res://src/core/palette.gd")

const RADIUS := 0.11
const SIDES := 6
const PARTS := 12
# A torn rope: how long its two ends are seen, and how far they whip.
const TORN_S := 0.35
const WHIPS_M := 0.9

var _mesh := ImmediateMesh.new()
var _torn := 0.0


func _init() -> void:
	name = "RivalRope"
	top_level = true
	mesh = _mesh
	material_override = Palette.solid(Palette.CABLE)
	visible = false


func hide_rope() -> void:
	visible = false


func span(from: Vector3, to: Vector3, sag := 0.0) -> void:
	visible = from.distance_to(to) > 0.05
	if not visible:
		return
	global_transform = Transform3D(Basis.IDENTITY, from)
	var parts := 1 if sag <= 0.01 else PARTS
	var line: Array[Vector3] = []
	for i in parts + 1:
		var t := float(i) / parts
		line.append((to - from) * t + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	if (line[-1] - line[0]).length_squared() <= 1e-6:
		return
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_round_off(line)
	_mesh.surface_end()


# It parts in the middle.
func tear() -> void:
	_torn = TORN_S


# True while the two ends of a torn rope still fly back to `from` and `to`, where they are made fast.
func flies_back(delta: float, from: Vector3, to: Vector3) -> bool:
	if _torn <= 0.0:
		return false
	_torn -= delta
	visible = _torn > 0.0
	if not visible:
		return false
	var t := 1.0 - _torn / TORN_S
	global_transform = Transform3D(Basis.IDENTITY, from)
	var whole := to - from
	var aside_raw := whole.cross(Vector3.UP)
	var aside := aside_raw.normalized() if aside_raw.length_squared() > 1e-4 else Vector3.RIGHT
	var lines: Array = []
	for k in 2:
		var root := whole * k
		var back := whole * (0.5 if k == 0 else -0.5) * (1.0 - t)
		var line: Array[Vector3] = []
		for i in PARTS + 1:
			var along := float(i) / PARTS
			var whip := sin(along * PI * 1.5) * along * WHIPS_M * sin(t * PI)
			line.append(root + back * along + (aside * (1.0 if k == 0 else -1.0) + Vector3.UP) * whip)
		if (line[-1] - line[0]).length_squared() > 1e-6:
			lines.append(line)
	_mesh.clear_surfaces()
	if lines.is_empty():
		return true
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for line: Array[Vector3] in lines:
		_round_off(line)
	_mesh.surface_end()
	return true


func _round_off(line: Array[Vector3]) -> void:
	var whole := line[-1] - line[0]
	if whole.length_squared() <= 1e-6:
		return
	var side := whole.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	var up := side.cross(whole.normalized())
	for i in line.size() - 1:
		for k in SIDES:
			var a := _round(side, up, k)
			var b := _round(side, up, k + 1)
			for corner in [[line[i], a], [line[i + 1], a], [line[i + 1], b], [line[i], a], [line[i + 1], b], [line[i], b]]:
				_mesh.surface_set_normal(corner[1])
				_mesh.surface_add_vertex(corner[0] + corner[1] * RADIUS)


static func _round(side: Vector3, up: Vector3, k: int) -> Vector3:
	var turn := TAU * k / SIDES
	return side * cos(turn) + up * sin(turn)
