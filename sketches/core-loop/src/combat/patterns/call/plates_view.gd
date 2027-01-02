extends Node3D

# Draws the rows: one MultiMesh for torn plates in the danger's red, one for smooth ones of the player's own in teal.
# A plate is written once, when its row is called. From then on the shader moves it, so many of them cost nothing a tick.

const Phrase := preload("res://src/combat/patterns/call/phrase.gd")
const PatternSystem := preload("res://src/combat/patterns/pattern_system.gd")
const PLATES := preload("res://src/combat/patterns/call/plates.gdshader")

const MOST := 512
const FAR := AABB(Vector3(-4000.0, -500.0, -4000.0), Vector3(8000.0, 1000.0, 8000.0))
const DARK_SHARE := 0.16

var _looks: Array[ShaderMaterial] = []
var _many: Array[MultiMesh] = []
var _free: Array[PackedInt32Array] = []


func setup(grey := false) -> void:
	_pool(torn(), Color(0.45, 0.45, 0.45) if grey else PatternSystem.tint(false), Color(0.08, 0.08, 0.08) if grey else PatternSystem.tint(false) * DARK_SHARE)
	_pool(_smooth(), Color(0.85, 0.85, 0.85) if grey else PatternSystem.tint(true), Color(0.6, 0.6, 0.6) if grey else PatternSystem.tint(true).darkened(0.4))


func _pool(mesh: ArrayMesh, tint: Color, edge: Color) -> void:
	var look := ShaderMaterial.new()
	look.shader = PLATES
	look.set_shader_parameter("tint", tint)
	look.set_shader_parameter("edge", edge)
	look.set_shader_parameter("glow", 0.35)
	mesh.surface_set_material(0, look)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = MOST
	var empty := PackedInt32Array()
	for i in MOST:
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		var _more := empty.append(MOST - 1 - i)
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	shown.custom_aabb = FAR
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(shown)
	_looks.append(look)
	_many.append(many)
	_free.append(empty)


func tell_clock(seconds: float) -> void:
	for look in _looks:
		look.set_shader_parameter("clock", seconds)


func put(bar: Phrase.Bar) -> void:
	var which := int(bar.mine)
	for i in bar.off.size():
		if _free[which].is_empty():
			bar.gone[i] = 1
			var _none := bar.slots.append(-1)
			continue
		var slot := _free[which][_free[which].size() - 1]
		var _less := _free[which].resize(_free[which].size() - 1)
		var _taken := bar.slots.append(slot)
		var line := bar.along[i]
		var across := Vector3(line.x, 0.0, line.y)
		var basis_now := Basis(across * bar.half[i], Vector3.UP * bar.tall[i], across.cross(Vector3.UP))
		var at := bar.at + bar.off[i]
		_many[which].set_instance_transform(slot, Transform3D(basis_now, Vector3(at.x, bar.ground[i], at.y)))
		_many[which].set_instance_color(slot, Color(-bar.off[i].x, -bar.off[i].y, 0.0) if bar.turn != 0.0 else Color(bar.moves[i].x, bar.moves[i].y, bar.grows[i]))
	tell(bar)


func tell(bar: Phrase.Bar) -> void:
	for i in bar.slots.size():
		if bar.slots[i] >= 0 and bar.gone[i] == 0:
			_many[int(bar.mine)].set_instance_custom_data(bar.slots[i], Color(bar.raise_s, bar.ends_s, bar.climbs[i], bar.turn))


func tear(bar: Phrase.Bar, i: int, now: float) -> void:
	if bar.slots[i] >= 0:
		_many[int(bar.mine)].set_instance_custom_data(bar.slots[i], Color(bar.raise_s, now, bar.climbs[i], bar.turn))


func take_back(bar: Phrase.Bar) -> void:
	var which := int(bar.mine)
	for slot in bar.slots:
		if slot >= 0:
			_many[which].set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			var _back := _free[which].append(slot)
	bar.slots.clear()


# A piece of scrap plate, torn along its top: 2 wide, 1 high, its foot at 0. UV2.x is how far a point lies from the edge.
static func torn() -> ArrayMesh:
	var top := PackedVector2Array([Vector2(-1.0, 0.55), Vector2(-0.72, 1.0), Vector2(-0.45, 0.6), Vector2(-0.12, 0.92), Vector2(0.15, 0.52), Vector2(0.5, 1.0), Vector2(0.74, 0.66), Vector2(1.0, 0.86)])
	return _plate(top)


static func _smooth() -> ArrayMesh:
	var top := PackedVector2Array()
	for i in 9:
		var a := PI - PI * i / 8.0
		var _more := top.append(Vector2(cos(a), 0.45 + 0.5 * sin(a)))
	return _plate(top)


static func _plate(top: PackedVector2Array) -> ArrayMesh:
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		for i in top.size() - 1:
			var quad := [Vector2(top[i].x, 0.0), top[i], top[i + 1], Vector2(top[i + 1].x, 0.0)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				var p: Vector2 = quad[k]
				made.set_normal(Vector3(0.0, 0.0, side))
				made.set_uv(Vector2(p.x, p.y))
				made.set_uv2(Vector2(0.0 if p.y > 0.0 else 1.0, 0.0))
				made.add_vertex(Vector3(p.x, p.y, side * 0.15))
	for i in top.size() - 1:
		for k: Array in [[i, -1.0], [i + 1, -1.0], [i + 1, 1.0], [i, -1.0], [i + 1, 1.0], [i, 1.0]]:
			var index: int = k[0]
			var side: float = k[1]
			made.set_normal(Vector3.UP)
			made.set_uv(Vector2(top[index].x, 1.0))
			made.set_uv2(Vector2.ZERO)
			made.add_vertex(Vector3(top[index].x, top[index].y, side * 0.15))
	return made.commit()
