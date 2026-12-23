extends RefCounted
## One row of blast lamps: plain bulbs in wire cages on timber stakes, strung on one sagging cable.
## A row is dark glass until it is lit, then white. Only the bulb shines: no halo and no light on the rock.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")

const BULB_R := 0.32
const CAGE_R := 0.48
const WIRE_M := 0.05
const CAGE_SIDES := 8
const STAKE_M := 0.18
const SOCKET_DOWN_M := 0.5
const SAG_M := 0.55
const SAG_STEPS := 6
const TIMBER := Color(0.36, 0.28, 0.2)
const DARK_GLASS := Color(0.2, 0.22, 0.23)
const WHITE := Color(0.96, 0.98, 1.0)
const SHINE := 2.4
const BULBS := "Bulbs"


## Hangs a row on `row`: a bulb at each of `places`, evenly spaced along x, with the ground `up` metres below.
static func dress(row: Node3D, places: PackedVector3Array, up: float) -> void:
	var wood := SurfaceTool.new()
	var steel := SurfaceTool.new()
	var glass := SurfaceTool.new()
	for st: SurfaceTool in [wood, steel, glass]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cage := _cage()
	var span: ArrayMesh = _span(places[1] - places[0]) if places.size() > 1 else null
	var stake := BoxMesh.new()
	stake.size = Vector3(STAKE_M, up - SOCKET_DOWN_M, STAKE_M)
	var bulb := SphereMesh.new()
	bulb.radius = BULB_R
	bulb.height = BULB_R * 2.2
	bulb.radial_segments = 12
	bulb.rings = 6
	for i in places.size():
		var at := Transform3D(Basis.IDENTITY, places[i])
		wood.append_from(stake, 0, at.translated(Vector3.DOWN * (up + SOCKET_DOWN_M) * 0.5))
		steel.append_from(cage, 0, at)
		glass.append_from(bulb, 0, at)
		if span != null and i < places.size() - 1:
			steel.append_from(span, 0, at)
	var fittings := MeshInstance3D.new()
	fittings.name = "Fittings"
	fittings.mesh = steel.commit(wood.commit())
	fittings.set_surface_override_material(0, Palette.solid(TIMBER, 0.0, false))
	fittings.set_surface_override_material(1, Palette.solid(Palette.CHARCOAL, 0.0, false))
	row.add_child(fittings)
	var bulbs := MeshInstance3D.new()
	bulbs.name = BULBS
	bulbs.mesh = glass.commit()
	bulbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The emission is on from the start at no strength, so lighting a row compiles nothing in play.
	var paint := Palette.solid(DARK_GLASS)
	paint.roughness = 0.2
	paint.emission_enabled = true
	paint.emission = WHITE
	bulbs.material_override = paint
	row.add_child(bulbs)
	light(row, false)


static func light(row: Node3D, lit: bool) -> void:
	var paint := _paint(row)
	if paint == null:
		return
	paint.albedo_color = WHITE if lit else DARK_GLASS
	paint.emission_energy_multiplier = FlashGuard.emit(SHINE) if lit else 0.0


static func is_lit(row: Node3D) -> bool:
	var paint := _paint(row)
	return paint != null and paint.emission_energy_multiplier > 0.0


static func _paint(row: Node3D) -> StandardMaterial3D:
	var bulbs := row.get_node_or_null(BULBS) as MeshInstance3D
	return bulbs.material_override as StandardMaterial3D if bulbs != null else null


# Two upright hoops and one level one around the bulb, with the socket it screws into and a cap.
static func _cage() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for turn: Basis in [Basis.IDENTITY, Basis(Vector3.UP, PI * 0.5), Basis(Vector3.RIGHT, PI * 0.5)]:
		var hoop := PackedVector3Array()
		for i in CAGE_SIDES + 1:
			var a := TAU * i / CAGE_SIDES
			hoop.append(turn * Vector3(cos(a), sin(a), 0.0) * CAGE_R)
		_wire(st, hoop)
	for part: Array in [[0.2, 0.3, -0.38], [0.13, 0.07, CAGE_R]]:
		var can := CylinderMesh.new()
		can.top_radius = part[0]
		can.bottom_radius = part[0]
		can.height = part[1]
		can.radial_segments = 8
		can.rings = 0
		st.append_from(can, 0, Transform3D(Basis.IDENTITY, Vector3.UP * float(part[2])))
	return st.commit()


static func _span(way: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path := PackedVector3Array()
	for i in SAG_STEPS + 1:
		var u := float(i) / SAG_STEPS
		path.append(way * u + Vector3.DOWN * (SOCKET_DOWN_M + SAG_M * 4.0 * u * (1.0 - u)))
	_wire(st, path)
	return st.commit()


static func _wire(st: SurfaceTool, path: PackedVector3Array) -> void:
	for i in path.size() - 1:
		var way := path[i + 1] - path[i]
		var piece := BoxMesh.new()
		piece.size = Vector3(WIRE_M, WIRE_M, way.length() + WIRE_M * 0.5)
		var side := Vector3.RIGHT if absf(way.normalized().y) > 0.9 else Vector3.UP
		st.append_from(piece, 0, Transform3D(Basis.looking_at(way, side), (path[i] + path[i + 1]) * 0.5))
