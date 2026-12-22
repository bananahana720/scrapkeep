extends RefCounted

# Solid shapes made by joining one outline to the next: faces for the ball to roll on and
# their picture in the park's stone. Safe on a worker thread until body() and view().

const Augments := preload("res://src/movement/augments.gd")
const StoneSkin := preload("res://src/world/swept_rock.gdshader")
const StoneColour := preload("res://assets/textures/pbr/nb3_w2_basalt_strata_albedo.png")
const StoneNormal := preload("res://assets/textures/pbr/nb3_w2_basalt_strata_normal.png")

var faces := PackedVector3Array()
var normals := PackedVector3Array()
var marks := PackedVector2Array()


# Joins two outlines with the same number of points. `along` is each outline's distance down
# the sweep; `flip` turns the drawn side round.
func join(a: PackedVector3Array, b: PackedVector3Array, along: Vector2, flip: bool, closed := true) -> void:
	var count := a.size()
	for i in (count if closed else count - 1):
		var k := (i + 1) % count
		var quad := [a[i], a[k], b[k], b[i]]
		var at := [Vector2(along.x, float(i) / count), Vector2(along.x, float(i + 1) / count),
			Vector2(along.y, float(i + 1) / count), Vector2(along.y, float(i) / count)]
		for tri in ([[0, 1, 2], [0, 2, 3]] if flip else [[0, 2, 1], [0, 3, 2]]):
			var n: Vector3 = (quad[tri[2]] - quad[tri[0]]).cross(quad[tri[1]] - quad[tri[0]]).normalized()
			for c in tri:
				faces.append(quad[c])
				normals.append(n)
				marks.append(at[c])


func add(other: RefCounted) -> void:
	faces.append_array(other.faces)
	normals.append_array(other.normals)
	marks.append_array(other.marks)


# `at` is the point a turning surface turns about.
func body(at := Vector3.ZERO, run := Vector3.ZERO, spin := Vector3.ZERO, friction := -1.0) -> StaticBody3D:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces if at == Vector3.ZERO else Transform3D(Basis.IDENTITY, -at) * faces)
	var out := StaticBody3D.new()
	out.collision_layer = Augments.WORLD_MASK
	out.position = at
	out.constant_linear_velocity = run
	out.constant_angular_velocity = spin
	if friction >= 0.0:
		var grip := PhysicsMaterial.new()
		grip.friction = friction
		out.physics_material_override = grip
	var holder := CollisionShape3D.new()
	holder.shape = shape
	out.add_child(holder)
	return out


func arrays() -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = faces
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = marks
	return out


static func view(label: String, surfaces: Array, skin: Material = null) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for surface: Array in surfaces:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	var out := MeshInstance3D.new()
	out.name = label
	out.mesh = mesh
	out.material_override = stone() if skin == null else skin
	return out


static func stone() -> ShaderMaterial:
	var skin := ShaderMaterial.new()
	skin.shader = StoneSkin
	skin.set_shader_parameter("stone_colour", StoneColour)
	skin.set_shader_parameter("stone_normal", StoneNormal)
	return skin
