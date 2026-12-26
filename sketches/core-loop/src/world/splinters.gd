extends MeshInstance3D

# One trunk that breaks, for as long as its splinters fly and lie. They are cut from the trunk's own limbs, so in the first
# frame they still have its shape. The shader moves them: a break costs the game one node and nothing for each splinter.

const Breaks := preload("res://src/world/splinters.gdshader")
const SteamPuff := preload("res://src/world/steam_puff.gd")

const LIFE_S := 2.8
# How the trunk is cut, before the shader gives each splinter its own length.
const LONG_M := 0.48
const WIDE_M := 0.21
const THICK := 0.35
const HEARTWOOD := Color(0.56, 0.49, 0.42)
const SOOT := Color(0.07, 0.068, 0.07)
const GOLDEN := 0.618034

var _move: ShaderMaterial
var _age := 0.0
var _puffs: Array[SteamPuff] = []


# Cuts a trunk. It touches nothing but its own numbers, so another thread can do it.
# `limbs` as in burnt_trees.gd; `paint` says what colour a limb has at a share of its round. The surface lands in `into`.
static func cut(limbs: Array, paint: Callable, into: Array) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var lot := 0.0
	for limb: Array in limbs:
		var length := _length(limb[0])
		var columns := maxi(4, roundi(TAU * float((limb[1] as Array).max()) / WIDE_M))
		var rows := maxi(1, ceili(length / LONG_M))
		for column in columns:
			for row in rows + 1:
				# Every second column sits half a splinter higher: so the points of one row close the gaps of the next.
				var middle := (row + (0.5 if posmod(column, 2) == 0 else 0.0)) * length / rows
				lot = fmod(lot + GOLDEN, 1.0)
				_splinter(tool, limb, middle, length / rows * 0.5, float(column) / columns, 1.0 / columns, lot, paint)
	tool.generate_tangents()
	into.append_array(tool.commit_to_arrays())


static func mesh_of(pieces: Array, bark: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pieces, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, bark)
	return mesh


static func bark(albedo: Texture2D, normal: Texture2D) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = Breaks
	made.set_shader_parameter("albedo_tex", albedo)
	made.set_shader_parameter("normal_tex", normal)
	made.set_shader_parameter("tile", LONG_M)
	return made


# `slope`: metres the ground rises for a metre to x and to z.
func _init(pieces: ArrayMesh, high: float, velocity: Vector3, slope: Vector2) -> void:
	name = "Splinters"
	mesh = pieces
	_move = pieces.surface_get_material(0).duplicate()
	material_override = _move
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-60.0, -30.0, -60.0), Vector3(120.0, 60.0, 120.0))
	_move.set_shader_parameter("age", 0.0)
	_move.set_shader_parameter("carry", Vector3(velocity.x, 0.0, velocity.z))
	_move.set_shader_parameter("slope", slope)
	_move.set_shader_parameter("high", high)


static func soot() -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = SteamPuff.PuffShader
	made.set_shader_parameter("erosion", SteamPuff.Erosion)
	made.set_shader_parameter("tint", SOOT)
	made.set_shader_parameter("dense", 0.45)
	return made


# Breaths of soot of `size` metres at `spots`.
func smoke(spots: Array[Vector3], size: float, ground: float, look: ShaderMaterial) -> void:
	for spot: Vector3 in spots:
		var puff := SteamPuff.new(size, ground)
		puff.material_override = look
		puff.top_level = true
		add_child(puff)
		puff.global_position = spot
		_puffs.append(puff)


func _process(delta: float) -> void:
	_age += delta
	_move.set_shader_parameter("age", _age)
	for puff: SteamPuff in _puffs.duplicate():
		if not puff.step(delta):
			_puffs.erase(puff)
			puff.queue_free()
	if _age > LIFE_S:
		queue_free()


static func _length(line: Array) -> float:
	var sum := 0.0
	for k in line.size() - 1:
		sum += (line[k] as Vector3).distance_to(line[k + 1])
	return sum


# The middle line and the radius `along` metres up a limb.
static func _place(limb: Array, along: float) -> Array:
	var line: Array = limb[0]
	var radii: Array = limb[1]
	for k in line.size() - 1:
		var part := (line[k] as Vector3).distance_to(line[k + 1])
		if along <= part or k == line.size() - 2:
			var share := clampf(along / part, 0.0, 1.0)
			return [(line[k] as Vector3).lerp(line[k + 1], share), lerpf(radii[k], radii[k + 1], share)]
		along -= part
	return [line[0], radii[0]]


# A long four-cornered chip of the bark side, with pale wood on its back.
static func _splinter(tool: SurfaceTool, limb: Array, middle: float, half: float, turn: float, wide: float, lot: float, paint: Callable) -> void:
	var on := func(along: float, at: float, depth: float) -> Vector3:
		var place: Array = _place(limb, along)
		return place[0] + Vector3(cos(at * TAU), 0.0, sin(at * TAU)) * float(place[1]) * depth
	var top: Vector3 = on.call(middle + half, turn, 1.0)
	var bottom: Vector3 = on.call(middle - half, turn, 1.0)
	var left: Vector3 = on.call(middle, turn - wide, 1.0)
	var right: Vector3 = on.call(middle, turn + wide, 1.0)
	var back: Vector3 = on.call(middle, turn, 1.0 - THICK)
	var heart: Vector3 = (top + bottom + left + right + back) / 5.0
	var bark_paint: Color = paint.call(limb, turn)
	for side: Array in [[top, right, bottom, bark_paint], [top, bottom, left, bark_paint], [top, back, right, HEARTWOOD],
			[right, back, bottom, HEARTWOOD], [bottom, back, left, HEARTWOOD], [left, back, top, HEARTWOOD]]:
		var normal: Vector3 = ((side[2] as Vector3) - side[0]).cross((side[1] as Vector3) - side[0]).normalized()
		if normal.dot((side[0] + side[1] + side[2]) / 3.0 - heart) < 0.0:
			normal = -normal
			side = [side[0], side[2], side[1], side[3]]
		for k in 3:
			var corner: Vector3 = side[k]
			tool.set_color(side[3])
			tool.set_normal(normal)
			tool.set_custom(0, Color(heart.x, heart.y, heart.z, lot))
			tool.set_uv(Vector2(turn + (corner - heart).x, corner.y / 1.4))
			tool.add_vertex(corner)
