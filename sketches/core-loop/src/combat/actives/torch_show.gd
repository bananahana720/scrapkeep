extends RefCounted

# A hand-held cutting torch, as it hangs for show: a grip, two thin tubes to a bent head with a narrow tip, the lever over
# the grip, two hoses, and a slim flame. It lies in one plane, the head to -Z, so that its broad side shows all of it.

const Palette := preload("res://src/core/palette.gd")
const CuttingTorch := preload("res://src/combat/actives/cutting_torch.gd")

const SIDES := 10
const BACK := Vector2(0.84, -0.66)
const VALVE := Vector2(0.12, -0.02)
const HEAD := Vector2(-0.66, 0.67)
const MOUTH := Vector2(-1.05, 0.22)
const FLAME_END := Vector2(-1.58, -0.4)
const FLAME_HALF_M := 0.19
const FLAME_STEPS := 10
# From one rim of the flame to the other: how far out, how solid, how white.
const FLAME_ACROSS: Array[Vector3] = [
	Vector3(-1.0, 0.0, 0.0), Vector3(-0.6, 0.45, 0.0), Vector3(-0.32, 0.9, 0.5), Vector3(0.0, 0.98, 1.0),
	Vector3(0.32, 0.9, 0.5), Vector3(0.6, 0.45, 0.0), Vector3(1.0, 0.0, 0.0),
]

static var _made: ArrayMesh


static func reset_for_tests() -> void:
	_made = null


static func mesh() -> ArrayMesh:
	if _made != null:
		return _made
	_made = ArrayMesh.new()
	_made.resource_name = "cutting_torch"
	var along := (VALVE - BACK).normalized()
	var aside := along.orthogonal()
	var down := (MOUTH - HEAD).normalized()

	var grip := _part()
	_tube(grip, [BACK, VALVE], [0.16, 0.16])
	for i in 5:
		var at := BACK.lerp(VALVE, 0.14 + 0.17 * i)
		_tube(grip, [at - along * 0.045, at + along * 0.045], [0.195, 0.195])
	_add(grip, Palette.CHARCOAL.lightened(0.22))

	var steel := _part()
	for side: float in [-0.105, 0.105]:
		_tube(steel, [VALVE + aside * side, HEAD + aside * side], [0.06, 0.06])
	_add(steel, Palette.STEEL.lightened(0.25))

	var copper := _part()
	_tube(copper, [VALVE - along * 0.1, VALVE + along * 0.13], [0.24, 0.21])
	_tube(copper, [BACK - along * 0.12, BACK + along * 0.04], [0.18, 0.2])
	_tube(copper, [HEAD - along * 0.1, HEAD + along * 0.07, HEAD + along * 0.1 + down * 0.08, HEAD + down * 0.22], [0.19, 0.19, 0.18, 0.14])
	_tube(copper, [HEAD + down * 0.22, HEAD + down * 0.3, MOUTH], [0.11, 0.11, 0.06])
	# The lever, over the grip.
	var over := aside * (1.0 if aside.y > 0.0 else -1.0)
	_tube(copper, [VALVE + along * 0.02 + over * 0.2, VALVE - along * 0.12 + over * 0.54, BACK + along * 0.3 + over * 0.54, BACK + along * 0.06 + over * 0.64], [0.05, 0.05, 0.05, 0.065])
	_add(copper, Palette.COPPER)

	# One hose for each gas.
	var fuel := _part()
	_tube(fuel, _bent([BACK + over * 0.08, Vector2(1.22, -0.95), Vector2(1.02, -1.38), Vector2(0.45, -1.36), Vector2(-0.25, -1.3)]), [0.075])
	_add(fuel, Palette.APRICOT)
	var air := _part()
	_tube(air, _bent([BACK - over * 0.09, Vector2(0.9, -0.93), Vector2(0.75, -1.08), Vector2(0.4, -1.06), Vector2(-0.35, -0.98)]), [0.075])
	_add(air, Palette.VERDIGRIS.lightened(0.2))
	_flame()
	return _made


static func _part() -> SurfaceTool:
	var part := SurfaceTool.new()
	part.begin(Mesh.PRIMITIVE_TRIANGLES)
	return part


static func _add(part: SurfaceTool, color: Color) -> void:
	part.generate_normals()
	_made = part.commit(_made)
	_made.surface_set_material(_made.get_surface_count() - 1, Palette.solid(color))


static func _bent(through: Array[Vector2]) -> Array[Vector2]:
	var curve := Curve2D.new()
	for i in through.size():
		var lean := (through[mini(i + 1, through.size() - 1)] - through[maxi(i - 1, 0)]) / 6.0
		curve.add_point(through[i], -lean, lean)
	var out: Array[Vector2] = []
	for i in 17:
		out.append(curve.samplef((through.size() - 1) * i / 16.0))
	return out


# A round bar through these points of the plane, closed at both ends. The last width holds for the rest of it.
static func _tube(part: SurfaceTool, through: Array[Vector2], wide: Array[float]) -> void:
	var rings: Array[PackedVector3Array] = []
	for i in through.size():
		var on := (through[mini(i + 1, through.size() - 1)] - through[maxi(i - 1, 0)]).normalized()
		var out := on.orthogonal()
		var ring := PackedVector3Array()
		for side in SIDES:
			var turn := TAU * side / SIDES
			var at := through[i] + out * cos(turn) * wide[mini(i, wide.size() - 1)]
			var _full := ring.append(Vector3(sin(turn) * wide[mini(i, wide.size() - 1)], at.y, at.x))
		rings.append(ring)
	for side in SIDES:
		var next := (side + 1) % SIDES
		for i in rings.size() - 1:
			_three(part, rings[i][side], rings[i + 1][side], rings[i + 1][next])
			_three(part, rings[i][side], rings[i + 1][next], rings[i][next])
		_three(part, rings[0][side], rings[0][next], _on_plane(through[0]))
		_three(part, rings[-1][next], rings[-1][side], _on_plane(through[-1]))


static func _three(part: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for corner: Vector3 in [a, b, c]:
		part.add_vertex(corner)


static func _on_plane(at: Vector2) -> Vector3:
	return Vector3(0.0, at.y, at.x)


# Flat, as the prize always turns its broad side to the player. White within, it fades to both sides and to its end.
static func _flame() -> void:
	var part := _part()
	var out := (FLAME_END - MOUTH).orthogonal().normalized() * FLAME_HALF_M
	var points: Array[PackedVector3Array] = []
	var tints: Array[PackedColorArray] = []
	for step in FLAME_STEPS + 1:
		var far := float(step) / FLAME_STEPS
		var wide := lerpf(0.45, 1.0, smoothstep(0.0, 0.25, far)) * (1.0 - 0.75 * smoothstep(0.35, 1.0, far))
		var row := PackedVector3Array()
		var colors := PackedColorArray()
		for across in FLAME_ACROSS:
			var tint := CuttingTorch.COLOR.lerp(Color.WHITE, across.z * (1.0 - smoothstep(0.4, 0.8, far)))
			tint.a = across.y * (1.0 - smoothstep(0.45, 1.0, far))
			var _more := row.append(_on_plane(MOUTH.lerp(FLAME_END, far) + out * across.x * wide))
			_more = colors.append(tint)
		points.append(row)
		tints.append(colors)
	for step in FLAME_STEPS:
		for i in FLAME_ACROSS.size() - 1:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				part.set_color(tints[step + corner.x][i + corner.y])
				part.add_vertex(points[step + corner.x][i + corner.y])
	part.generate_normals()
	_made = part.commit(_made)
	var glow := Palette.unshaded(Color(1.0, 1.0, 1.0, 0.99))
	glow.vertex_color_use_as_albedo = true
	_made.surface_set_material(_made.get_surface_count() - 1, glow)
