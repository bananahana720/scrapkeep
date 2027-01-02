extends RefCounted

# What the first gift's pieces look like on a hook. On the ball they are a hand wide; hung, they were brown lumps.
# Each is the thing its name says, the same from the front and the back, with one colour of its own and no glow.

const Kit := preload("res://src/build/shape_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const ShopShapes := preload("res://src/build/shop_shapes.gd")
const KindShapes := preload("res://src/build/kind_shapes.gd")
const Parts := preload("res://src/build/parts.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
# The thing itself, made by tools/blender/parts: one mesh for the hook, the way to the ball and the ball.
const OWN_GLB := "res://assets/models/part_shapes/%s.glb"

# The piece's own colour. The shape alone must do without it.
const OWN := {
	"chain_arc": Palette.ARC, "hot_rivets": Kit.OLD_COPPER, "long_barrel": Palette.SLATE, "rivet_plating": Palette.OLD_VERDIGRIS,
	"loose_trigger": Palette.SAND, "double_feed": Palette.SANDSTONE, "focus_lens": Palette.ICE, "slag_rounds": Kit.OLD_COPPER,
	"cross_split": Palette.LEDGER_CREAM, "magnet_spool": Palette.COBALT, "spiral_wave": Palette.DAWN_VIOLET,
	"gatling_heart": Palette.SLATE, "faultline_cap": Palette.SANDSTONE, "spare_cell": Palette.OLD_VERDIGRIS, "second_bell": Palette.BRASS,
	"cogs": Palette.BRASS, "core": Palette.LEDGER_CREAM,
}
const TEETH := 8

static var _own_meshes := {}


static func reset_for_tests() -> void:
	_own_meshes.clear()


static func has_own(id: String) -> bool:
	return ResourceLoader.exists(OWN_GLB % id)


# The part's own mesh in worn paint, about 4.4 m across with its middle at zero, or null.
static func own_mesh(id: String) -> Mesh:
	if not has_own(id):
		return null
	if not _own_meshes.has(id):
		var scene := (load(OWN_GLB % id) as PackedScene).instantiate()
		_own_meshes[id] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
	var mesh: Mesh = _own_meshes[id]
	mesh.surface_set_material(0, WornPaint.material())
	return mesh


# Which shape a piece hangs as: its own, or that of its kind.
static func look_of(id: String) -> String:
	if has_own(id) or OWN.has(id) or ShopShapes.OWN.has(id):
		return id
	var kind := Parts.icon_of(id)
	return kind if KindShapes.OWN.has(kind) else "cat_utility"


static func looks() -> Array:
	return OWN.keys() + ShopShapes.OWN.keys() + KindShapes.OWN.keys()


static func colour(look: String) -> Color:
	for list: Dictionary in [OWN, ShopShapes.OWN, KindShapes.OWN]:
		if list.has(look):
			return list[look]
	return Palette.STEEL


static func build(id: String, own: Material, brass: Material, cream: Material, dark: Material) -> MeshInstance3D:
	var piece := Node3D.new()
	match id:
		"chain_arc":
			# Two balls, and the spark that jumps from one to the other.
			for side: float in [-1.0, 1.0]:
				Kit.ball(piece, 0.85, Vector3(side * 1.45, side * 1.35, 0.0), brass)
				Kit.ring(piece, 0.88, 0.14, Vector3(side * 1.45, side * 1.35, 0.0), dark)
			var bolt := [Vector3(-1.0, -0.8, 0.0), Vector3(0.45, -0.45, 0.0), Vector3(-0.45, 0.45, 0.0), Vector3(1.0, 0.8, 0.0)]
			for i in 3:
				Kit.rod(piece, bolt[i], bolt[i + 1], 0.27, 0.27, own, 6)
		"hot_rivets":
			# One huge rivet, driven through a plate.
			Kit.dome(piece, 1.45, 1.2, Vector3(0.0, 0.8, 0.0), own)
			Kit.box(piece, Vector3(4.2, 0.65, 1.8), Vector3(0.0, 0.5, 0.0), dark)
			Kit.tin(piece, 0.8, 0.8, 2.2, Vector3(0.0, -0.9, 0.0), own)
			Kit.tin(piece, 0.84, 0.84, 0.3, Vector3(0.0, -1.5, 0.0), cream)
		"long_barrel":
			# Longer than anything else that hangs, and it points up and away.
			var way := Vector3(0.92, 0.39, 0.0)
			Kit.rod(piece, way * -2.35, way * -0.9, 0.95, 0.85, brass)
			Kit.rod(piece, way * -0.95, way * 0.6, 0.62, 0.62, own)
			Kit.rod(piece, way * 0.6, way * 2.1, 0.46, 0.46, own)
			for ring: Vector2 in [Vector2(-0.95, 1.0), Vector2(0.55, 0.72), Vector2(2.0, 0.68)]:
				Kit.rod(piece, way * ring.x, way * (ring.x + 0.35), ring.y, ring.y, cream)
		"rivet_plating":
			# A shield with a plus on it.
			Kit.box(piece, Vector3(3.3, 2.1, 0.5), Vector3(0.0, 0.85, 0.0), own)
			var tip := Kit.tin(piece, 1.65, 0.12, 2.1, Vector3(0.0, -1.25, 0.0), own, 4)
			tip.transform.basis = Basis.from_scale(Vector3(1.414, 1.0, 0.21)) * Basis(Vector3.UP, PI * 0.25)
			Kit.box(piece, Vector3(2.0, 0.6, 0.8), Vector3(0.0, 0.45, 0.0), cream)
			Kit.box(piece, Vector3(0.6, 2.0, 0.8), Vector3(0.0, 0.45, 0.0), cream)
			for side: float in [-1.0, 1.0]:
				Kit.ball(piece, 0.24, Vector3(side * 1.35, 1.6, 0.0), brass, Vector3(1.0, 1.0, 1.6))
		"loose_trigger":
			# A trigger in its guard, and the grip behind it.
			Kit.ring(piece, 1.25, 0.2, Vector3(-0.75, -0.05, 0.0), dark)
			Kit.box(piece, Vector3(4.2, 0.75, 0.8), Vector3(0.0, 1.45, 0.0), brass)
			Kit.rod(piece, Vector3(1.15, 1.3, 0.0), Vector3(1.75, -1.9, 0.0), 0.5, 0.62, brass)
			Kit.cord(piece, func(share: float) -> Vector3: return Vector3(-0.35 - 0.6 * sin(share * PI * 0.8), 1.2 - 1.9 * share, 0.0), 8, 0.36, own)
		"double_feed":
			# Two magazines that feed one block.
			Kit.box(piece, Vector3(1.6, 1.0, 1.1), Vector3(0.0, -1.7, 0.0), dark)
			for side: float in [-1.0, 1.0]:
				var out := Vector3(side * 0.5, 0.866, 0.0)
				var foot := Vector3(side * 0.35, -1.4, 0.0)
				Kit.box(piece, Vector3(0.95, 2.5, 0.8), foot + out * 1.3, own, -side * PI / 6.0)
				Kit.box(piece, Vector3(1.05, 0.3, 0.9), foot + out * 0.8, cream, -side * PI / 6.0)
				Kit.rod(piece, foot + out * 2.5, foot + out * 3.5, 0.38, 0.05, brass)
		"focus_lens":
			# A glass as wide as a wheel.
			Kit.ring(piece, 1.65, 0.3, Vector3(0.3, 0.4, 0.0), brass)
			Kit.ball(piece, 1.45, Vector3(0.3, 0.4, 0.0), own, Vector3(1.0, 1.0, 0.25))
			Kit.rod(piece, Vector3(-0.85, -0.75, 0.0), Vector3(-1.75, -1.65, 0.0), 0.32, 0.42, dark)
		"slag_rounds":
			# One fat round, tip up.
			Kit.tin(piece, 1.05, 1.05, 1.9, Vector3(0.0, -1.1, 0.0), brass)
			Kit.tin(piece, 1.28, 1.28, 0.3, Vector3(0.0, -2.05, 0.0), dark)
			Kit.tin(piece, 1.12, 1.12, 0.35, Vector3(0.0, -0.15, 0.0), cream)
			Kit.tin(piece, 0.78, 1.0, 1.0, Vector3(0.0, 0.5, 0.0), own)
			Kit.tin(piece, 0.04, 0.78, 1.25, Vector3(0.0, 1.62, 0.0), own)
		"cross_split":
			# One shot in the middle, four arrows out of it.
			Kit.ball(piece, 0.7, Vector3.ZERO, brass)
			for i in 4:
				var out := Vector3.UP.rotated(Vector3.BACK, TAU * i / 4.0)
				Kit.rod(piece, out * 0.5, out * 1.2, 0.3, 0.3, dark)
				Kit.rod(piece, out * 1.0, out * 1.15, 0.95, 0.95, dark)
				Kit.rod(piece, out * 1.15, out * 2.2, 0.9, 0.03, own)
		"magnet_spool":
			# A horseshoe magnet, open end down.
			Kit.cord(piece, func(share: float) -> Vector3: return Vector3(-1.3 * cos(share * PI), 0.5 + 1.3 * sin(share * PI), 0.0), 14, 0.52, own)
			for side: float in [-1.0, 1.0]:
				Kit.tin(piece, 0.52, 0.52, 1.5, Vector3(side * 1.3, -0.2, 0.0), own)
				Kit.tin(piece, 0.56, 0.56, 0.9, Vector3(side * 1.3, -1.35, 0.0), cream)
		"spiral_wave":
			# A shot that winds outward.
			Kit.cord(piece, func(share: float) -> Vector3:
				var turn := share * TAU * 2.1
				return Vector3(cos(turn), sin(turn), 0.0) * (0.35 + 1.55 * share), 40, 0.24, own)
			Kit.ball(piece, 0.5, Vector3.ZERO, brass)
		"gatling_heart":
			# A bundle of barrels seen a little from above, held by two bands, on a round drum.
			for i in 6:
				var turn := TAU * i / 6.0
				var _loop_pieces: Array[MeshInstance3D] = [
					Kit.tin(piece, 0.3, 0.3, 2.9, Vector3(cos(turn) * 0.85, 0.75, sin(turn) * 0.85), own),
					Kit.tin(piece, 0.36, 0.36, 0.3, Vector3(cos(turn) * 0.85, 2.2, sin(turn) * 0.85), dark),
				]
			for high: float in [0.1, 1.5]:
				var _loop_pieces: MeshInstance3D = Kit.tin(piece, 1.25, 1.25, 0.26, Vector3(0.0, high, 0.0), cream)
			var _pieces: MeshInstance3D = Kit.rod(piece, Vector3(0.0, -1.4, -0.6), Vector3(0.0, -1.4, 0.6), 1.3, 1.3, brass)
		"faultline_cap":
			# A slab of ground split in two, and the wedge that did it.
			for side: float in [-1.0, 1.0]:
				var _loop_pieces: Array[MeshInstance3D] = [
					Kit.box(piece, Vector3(1.75, 1.5, 1.3), Vector3(side * 1.25, -1.2, 0.0), own, side * -0.22),
					Kit.box(piece, Vector3(1.75, 0.3, 1.4), Vector3(side * 1.42, -0.4, 0.0), cream, side * -0.22),
				]
			var _pieces: Array[MeshInstance3D] = [
				Kit.tin(piece, 0.62, 0.04, 2.3, Vector3(0.0, -0.35, 0.0), brass, 4),
				Kit.tin(piece, 1.1, 1.1, 0.7, Vector3(0.0, 1.1, 0.0), dark),
				Kit.dome(piece, 1.1, 0.8, Vector3(0.0, 1.45, 0.0), brass),
			]
		"spare_cell":
			# A battery with its two caps and a band.
			var _pieces: Array[MeshInstance3D] = [
				Kit.tin(piece, 1.15, 1.15, 2.9, Vector3(0.0, -0.3, 0.0), own),
				Kit.tin(piece, 1.25, 1.25, 0.4, Vector3(0.0, -1.85, 0.0), dark),
				Kit.tin(piece, 1.25, 1.25, 0.4, Vector3(0.0, 1.2, 0.0), dark),
				Kit.tin(piece, 0.5, 0.5, 0.6, Vector3(0.0, 1.7, 0.0), brass),
				Kit.tin(piece, 1.2, 1.2, 0.7, Vector3(0.0, -0.3, 0.0), cream),
			]
		"second_bell":
			# Two bells on one bar.
			var _pieces: MeshInstance3D = Kit.box(piece, Vector3(4.2, 0.35, 0.5), Vector3(0.0, 1.75, 0.0), dark)
			for side: float in [-1.0, 1.0]:
				var low := -0.45 * (side + 1.0)
				var _loop_pieces: Array[MeshInstance3D] = [
					Kit.rod(piece, Vector3(side * 1.1, 1.6, 0.0), Vector3(side * 1.1, 1.0 + low, 0.0), 0.14, 0.14, dark),
					Kit.dome(piece, 0.6, 0.5, Vector3(side * 1.1, 0.7 + low, 0.0), own),
					Kit.tin(piece, 0.6, 0.98, 1.4, Vector3(side * 1.1, 0.05 + low, 0.0), own),
					Kit.tin(piece, 1.05, 1.05, 0.22, Vector3(side * 1.1, -0.7 + low, 0.0), cream),
					Kit.ball(piece, 0.3, Vector3(side * 1.1, -0.95 + low, 0.0), dark),
				]
		"cogs":
			Kit.ring(piece, 1.15, 0.45, Vector3.ZERO, own)
			for i in TEETH:
				var turn := TAU * i / TEETH
				Kit.box(piece, Vector3(0.62, 0.7, 0.75), Vector3(-sin(turn), cos(turn), 0.0) * 1.8, own, turn)
			Kit.ring(piece, 0.72, 0.1, Vector3.ZERO, dark)
		"core":
			for side: float in [-1.0, 1.0]:
				Kit.rod(piece, Vector3.ZERO, Vector3(0.0, side * 2.0, 0.0), 1.6, 0.02, own, 4)
			Kit.tin(piece, 1.68, 1.68, 0.3, Vector3.ZERO, brass, 4)
	ShopShapes.add(piece, id, own, brass, cream, dark)
	KindShapes.add(piece, id, own, brass, cream, dark)
	return Kit.weld(piece)
