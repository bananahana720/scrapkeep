extends RefCounted

# A rarer piece has no shape of its own. It hangs as its kind: one clear thing for all that hits harder, one for all that
# rolls faster. The key is the piece's own effect symbol, so the shape and the symbol on its tag always say the same.

const Kit := preload("res://src/build/shape_kit.gd")
const Palette := preload("res://src/core/palette.gd")

const OWN := {
	"cat_damage": Palette.SLATE, "cat_mobility": Palette.SAND, "cat_defense": Palette.SANDSTONE, "cat_utility": Palette.OLD_VERDIGRIS,
	"cat_charge": Palette.SLATE_INK, "cat_transform": Kit.OLD_COPPER, "el_frost": Palette.ICE, "el_arc": Palette.ARC, "el_heat": Kit.OLD_COPPER,
}
const BOLT := [Vector2(0.55, 2.1), Vector2(-1.25, -0.25), Vector2(-0.15, -0.25), Vector2(-0.65, -2.1), Vector2(1.25, 0.45), Vector2(0.15, 0.45)]
const FLAME := [Vector2(0.1, 2.2), Vector2(-0.45, 1.1), Vector2(-0.95, 1.45), Vector2(-1.45, 0.1), Vector2(-1.35, -1.1), Vector2(-0.7, -1.9),
	Vector2(0.0, -2.1), Vector2(0.7, -1.9), Vector2(1.35, -1.1), Vector2(1.45, 0.0), Vector2(1.0, 0.95), Vector2(0.65, 0.6)]


static func add(piece: Node3D, key: String, own: Material, brass: Material, cream: Material, dark: Material) -> void:
	match key:
		"cat_damage":
			# A sledge hammer.
			Kit.rod(piece, Vector3(-1.35, 1.1, 0.0), Vector3(1.35, 1.1, 0.0), 0.8, 0.8, own, 8)
			for side: float in [-1.0, 1.0]:
				Kit.rod(piece, Vector3(side * 1.3, 1.1, 0.0), Vector3(side * 1.7, 1.1, 0.0), 0.92, 0.92, dark, 8)
			Kit.tin(piece, 0.26, 0.3, 3.0, Vector3(0.0, -0.8, 0.0), cream)
			Kit.tin(piece, 0.42, 0.42, 0.5, Vector3(0.0, -2.05, 0.0), brass)
		"cat_mobility":
			# A propeller.
			for i in 3:
				var out := Vector3.UP.rotated(Vector3.BACK, TAU * i / 3.0)
				Kit.rod(piece, out * 0.3, out * 1.3, 0.3, 0.66, own).scale.z = 0.3
				Kit.rod(piece, out * 1.3, out * 2.2, 0.66, 0.3, own).scale.z = 0.3
				Kit.rod(piece, out * 1.62, out * 1.85, 0.6, 0.52, cream).scale.z = 0.34
			Kit.rod(piece, Vector3(0.0, 0.0, -0.55), Vector3(0.0, 0.0, 0.55), 0.55, 0.55, brass)
		"cat_defense":
			# A piece of wall.
			for row in 4:
				for i in 3 if row % 2 == 0 else 2:
					var x := 1.4 * (i - (1.0 if row % 2 == 0 else 0.5))
					Kit.box(piece, Vector3(1.28, 0.86, 1.0), Vector3(x, 0.98 * row - 1.5, 0.0), own if (row + i) % 3 != 1 else cream)
			Kit.box(piece, Vector3(4.4, 0.3, 1.3), Vector3(0.0, -2.05, 0.0), dark)
		"cat_utility":
			# A tool box.
			Kit.box(piece, Vector3(4.0, 1.7, 1.4), Vector3(0.0, -0.9, 0.0), own)
			Kit.box(piece, Vector3(4.15, 0.4, 1.55), Vector3(0.0, 0.1, 0.0), dark)
			Kit.cord(piece, func(share: float) -> Vector3: return Vector3(-1.2 * cos(share * PI), 0.3 + 1.1 * sin(share * PI), 0.0), 14, 0.2, brass)
			Kit.box(piece, Vector3(0.7, 0.7, 1.65), Vector3(0.0, -0.1, 0.0), cream)
		"cat_charge":
			# A fuel can.
			Kit.box(piece, Vector3(2.7, 3.0, 1.0), Vector3(0.0, -0.5, 0.0), own)
			for side: float in [-1.0, 1.0]:
				Kit.box(piece, Vector3(0.32, 3.0, 1.16), Vector3(0.0, -0.5, 0.0), cream, side * 0.68)
			Kit.rod(piece, Vector3(0.75, 0.95, 0.0), Vector3(1.35, 1.75, 0.0), 0.36, 0.36, dark)
			for x: float in [-1.0, 0.15]:
				Kit.box(piece, Vector3(0.25, 0.7, 0.3), Vector3(x, 1.25, 0.0), dark)
			Kit.box(piece, Vector3(1.4, 0.25, 0.3), Vector3(-0.42, 1.6, 0.0), dark)
		"cat_transform":
			# One way in, three ways out. The heads are flat and dark: pale cones were lost against the pale walls.
			var hub := Vector3(0.0, -0.7, 0.0)
			Kit.tin(piece, 0.34, 0.34, 1.5, Vector3(0.0, -1.5, 0.0), brass)
			for i in 3:
				var turn := deg_to_rad(58.0 * (i - 1))
				var way := Vector3.UP.rotated(Vector3.BACK, turn)
				Kit.rod(piece, hub, hub + way * 1.5, 0.3, 0.3, brass)
				Kit.slab(piece, PackedVector2Array([Vector2(-0.85, 0.0), Vector2(0.85, 0.0), Vector2(0.0, 1.5)]), 0.6, hub + way * 1.3, own, turn)
			Kit.ball(piece, 0.6, hub, cream)
		"el_frost":
			# Icicles.
			Kit.box(piece, Vector3(4.2, 0.55, 1.0), Vector3(0.0, 1.6, 0.0), dark)
			for i in 5:
				Kit.rod(piece, Vector3(0.85 * (i - 2), 1.5, 0.0), Vector3(0.85 * (i - 2), [-0.6, -1.7, -0.9, -2.2, -0.2][i], 0.0), 0.46, 0.03, own, 8)
			Kit.box(piece, Vector3(4.3, 0.18, 1.1), Vector3(0.0, 1.9, 0.0), cream)
		"el_arc":
			# A bolt.
			Kit.slab(piece, PackedVector2Array(BOLT), 0.7, Vector3.ZERO, own)
			for at: Vector3 in [Vector3(-0.65, -2.0, 0.0), Vector3(0.55, 2.0, 0.0)]:
				Kit.ball(piece, 0.42, at, brass)
		"el_heat":
			# A flame of plate.
			Kit.slab(piece, PackedVector2Array(FLAME), 0.6, Vector3.ZERO, own)
			Kit.ball(piece, 0.75, Vector3(0.0, -1.05, 0.0), cream, Vector3(0.9, 1.15, 0.65))
