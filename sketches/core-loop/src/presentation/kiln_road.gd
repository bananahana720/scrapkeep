extends RefCounted
# The body of the great climbing kiln: chambers of brick over the cut that a ridden draught runs in, a mouth at the lower end and
# chimneys at the upper one (tools/blender/kilns/dragon_kiln.py). It stands only where the cut is deep enough to hold all
# of it, so its walls are the banks the ball knows and its vault is out of reach.

const HeatWorks := preload("res://src/world/heat_works.gd")
const KilnStuff := preload("res://src/world/kiln_stuff.gd")
const CHAMBER: Array[PackedScene] = [preload("res://assets/models/kilns/dragon_step.glb"), preload("res://assets/models/kilns/dragon_step_lod1.glb")]
const MOUTH: Array[PackedScene] = [preload("res://assets/models/kilns/dragon_mouth.glb"), preload("res://assets/models/kilns/dragon_mouth_lod1.glb")]
const END: Array[PackedScene] = [preload("res://assets/models/kilns/dragon_end.glb"), preload("res://assets/models/kilns/dragon_end_lod1.glb")]

# As the models have it: a chamber's length, how much the road climbs in it, and the banks as [how far out, how high].
const LONG_M := 8.0
const CLIMB_M := 3.4
const BANK: Array[Vector2] = [Vector2(8.0, 0.0), Vector2(10.0, 2.6), Vector2(12.0, 7.8)]
const FITS_M := 0.3
# The cut is so deep this far out.
const RIM := Vector2(17.0, 16.5)
const SEEK_M := 2.0
const LEAST := 2
# Its small sisters stand on the crest of the wall round the park, where no ball gets to: so many ways out from the middle are
# searched, between these distances, for a crest that falls so far toward the park within so many metres.
const FAR_KILN: Array[PackedScene] = [preload("res://assets/models/kilns/far_kiln.glb")]
const CREST_WAYS := 24
const CREST_FROM_M := 330.0
const CREST_TO_M := 620.0
const CREST_BIT_M := 4.0
const CREST_FALL := Vector2(20.0, 26.0)
const FAR_M := 130.0


# The middles of the chambers that fit along that draught, lowest first. Empty for a draught in the open.
static func seats(r: Dictionary, land: Callable) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var frame: Transform3D = r.frame
	var size: Vector3 = r.size
	if frame.basis.z.y > HeatWorks.RIDDEN_RISE:
		return out
	var foot := frame * Vector3(0.0, 0.0, size.z * -0.5)
	var way := Vector3(frame.basis.z.x, 0.0, frame.basis.z.z).normalized()
	var long := size.z * frame.basis.z.dot(way)
	var s := LONG_M * 0.5
	while s < long - LONG_M * 0.5:
		var at := foot + way * s
		at.y = land.call(at.x, at.z)
		if _fits(at, way, land):
			out.append(at)
			s += LONG_M
		elif out.size() >= LEAST:
			break
		else:
			out.clear()
			s += SEEK_M
	if out.size() < LEAST:
		out.clear()
	return out


static func _fits(at: Vector3, way: Vector3, land: Callable) -> bool:
	var side := Vector3.UP.cross(way)
	for end: float in [-0.5, 0.0, 0.5]:
		var here := at + way * end * LONG_M
		var road := at.y + end * CLIMB_M
		if absf(land.call(here.x, here.z) - road) > FITS_M:
			return false
		for hand: float in [-1.0, 1.0]:
			for bank in BANK:
				var p := here + side * hand * bank.x
				if absf(land.call(p.x, p.z) - road - bank.y) > FITS_M:
					return false
			var rim := here + side * hand * RIM.x
			if land.call(rim.x, rim.z) - road < RIM.y:
				return false
	return true


# What stands along that draught, as [the levels of a model, where]. Empty for a draught in the open.
static func body(r: Dictionary, land: Callable) -> Array[Array]:
	var at := seats(r, land)
	var out: Array[Array] = []
	if at.is_empty():
		return out
	var frame: Transform3D = r.frame
	var turn := Basis(Vector3.UP, atan2(frame.basis.z.x, frame.basis.z.z))
	var half := turn.z * LONG_M * 0.5 + Vector3.UP * CLIMB_M * 0.5
	var chambers: Array[Transform3D] = []
	for seat in at:
		chambers.append(Transform3D(turn, seat))
	var mouth: Array[Transform3D] = [Transform3D(turn, at[0] - half)]
	var end: Array[Transform3D] = [Transform3D(turn, at[-1] + turn.z * LONG_M * 0.5)]
	out.assign([[CHAMBER, chambers], [MOUTH, mouth], [END, end]])
	return out


static func over(r: Dictionary, land: Callable) -> Node3D:
	var out := Node3D.new()
	out.name = "KilnRoad"
	var parts := body(r, land)
	for part in parts:
		_stand(out, part[0], part[1])
	if not parts.is_empty():
		_stand(out, FAR_KILN, crests(land))
	return out


static func crests(land: Callable) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	# None over the great kiln itself.
	for i in range(1, CREST_WAYS):
		var odd := fposmod(sin(i * 12.9) * 437.5, 1.0)
		var turn := TAU * (i + 0.6 * odd) / CREST_WAYS
		var way := Vector3(sin(turn), 0.0, cos(turn))
		var far := CREST_FROM_M
		while far < CREST_TO_M:
			var at := way * far
			at.y = land.call(at.x, at.z)
			var before := way * (far - CREST_FALL.x)
			if at.y - land.call(before.x, before.z) > CREST_FALL.y:
				var next := way * (far + CREST_BIT_M)
				while land.call(next.x, next.z) > at.y:
					at = Vector3(next.x, land.call(next.x, next.z), next.z)
					next += way * CREST_BIT_M
				# Some climb to the left and some to the right, and no two are of one size.
				var along := Basis(Vector3.UP, turn + (PI if odd > 0.5 else 0.0))
				out.append(Transform3D(along.scaled(Vector3.ONE * (0.8 + 0.5 * odd)), at))
				break
			far += CREST_BIT_M
	return out


static func _stand(to: Node3D, levels: Array[PackedScene], places: Array[Transform3D]) -> void:
	for level in levels.size():
		var model := levels[level].instantiate()
		KilnStuff.dress(model)
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = part.mesh.duplicate()
			for s in mesh.get_surface_count():
				mesh.surface_set_material(s, part.get_surface_override_material(s))
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = mesh
			many.instance_count = places.size()
			for i in places.size():
				many.set_instance_transform(i, places[i])
			var view := MultiMeshInstance3D.new()
			view.multimesh = many
			view.visibility_range_begin = FAR_M * level
			view.visibility_range_end = FAR_M if level + 1 < levels.size() else 0.0
			to.add_child(view)
			view.top_level = true
		model.free()
