extends RefCounted
# The paint most of a machine wears, read once per kind from its own meshes. What a hit tears off it has that colour.

const Palette := preload("res://src/core/palette.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")

# So many triangles of each surface are looked at, spread over all of it.
const LOOKS := 240
# Tyres, soot and oil are no paint.
const DARK := 0.2
# The rows of the crews' materials that carry paint: painted, enamel, number plate. The rest is bare metal, rubber or wood.
const PAINTED := [0, 10, 11]

static var _known := {}


static func reset_for_tests() -> void:
	_known.clear()


static func known(kind: String) -> bool:
	return _known.has(kind)


static func of(enemy: Node3D) -> Color:
	var kind := String(enemy.get("kind")) if enemy.get("kind") != null else ""
	if not _known.has(kind):
		_known[kind] = _read(enemy)
	return _known[kind]


static func _read(enemy: Node3D) -> Color:
	var worn := {}
	var views: Array = enemy.call("drawn_parts") if enemy.has_method("drawn_parts") else enemy.find_children("*", "MeshInstance3D", true, false)
	for one: Node in views:
		var view := one as MeshInstance3D
		if view == null or view.mesh == null or not view.is_visible_in_tree():
			continue
		for surface in view.mesh.get_surface_count():
			_count(view, surface, worn)
	var best := Palette.STEEL
	var most := 0.0
	for tone: Color in worn:
		if float(worn[tone]) > most:
			most = worn[tone]
			best = tone
	return best


static func _count(view: MeshInstance3D, surface: int, worn: Dictionary) -> void:
	var mat := view.get_active_material(surface)
	var rows := view.mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = rows[Mesh.ARRAY_INDEX] if rows[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
	var marks: PackedVector2Array = rows[Mesh.ARRAY_TEX_UV2] if rows[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
	var tones: PackedColorArray = rows[Mesh.ARRAY_COLOR] if rows[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var plain := mat as StandardMaterial3D
	var crew := mat == WornPaint.material() and not marks.is_empty()
	if not crew and plain == null:
		return
	var grown := view.global_basis.get_scale().x
	var faces := floori(order.size() / 3.0)
	var step := maxi(1, floori(float(faces) / LOOKS))
	for face in range(0, faces, step):
		var a := order[face * 3]
		var tone := Color.WHITE
		if crew:
			if not int(marks[a].x * 16.0) in PAINTED:
				continue
			var row := clampi(int(marks[a].y * 16.0), 0, WornPaint.PAINTS.size() - 1)
			tone = WornPaint.PAINTS[row]
		else:
			tone = plain.albedo_color
			if plain.vertex_color_use_as_albedo and not tones.is_empty():
				tone = Color(tone * tones[a].linear_to_srgb(), 1.0)
		if tone.v < DARK:
			continue
		tone = Color(snappedf(tone.r, 0.04), snappedf(tone.g, 0.04), snappedf(tone.b, 0.04))
		var side := points[order[face * 3 + 1]] - points[a]
		var other := points[order[face * 3 + 2]] - points[a]
		worn[tone] = float(worn.get(tone, 0.0)) + side.cross(other).length() * step * grown * grown
