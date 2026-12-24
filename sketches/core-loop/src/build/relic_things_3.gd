extends RefCounted

# The dear pieces of the fifth and sixth park, each as the thing in its name, by the rules of relic_things.gd.
# "Bank a second" always hangs as two. Both parks are pale, so every pale bit has a dark edge or a dark neighbour.

const Kit := preload("res://src/build/shape_kit.gd")

const IDS := ["storm_crater", "tailwind_spring", "twin_barrel", "twin_blink", "spare_line", "redjaw_cable", "twin_jaw", "brass_governor",
	"second_plate", "hot_breech", "twin_plate", "storm_collar", "double_spool", "siege_mortar", "halo_coil", "updraft_snare", "hot_cylinder",
	"maul_chain", "audit_loop"]

const SHIELD := [Vector2(-1.0, 1.2), Vector2(0.0, 1.45), Vector2(1.0, 1.2), Vector2(0.95, -0.2), Vector2(0.55, -1.0), Vector2(0.0, -1.55), Vector2(-0.55, -1.0), Vector2(-0.95, -0.2)]
const GRIP := [Vector2(-0.2, 0.75), Vector2(0.75, 0.75), Vector2(2.0, -1.0), Vector2(1.75, -1.7), Vector2(0.95, -1.5), Vector2(0.35, -0.25), Vector2(-0.2, -0.3)]
const ARROW := [Vector2(0.0, 1.5), Vector2(0.95, 0.35), Vector2(0.4, 0.35), Vector2(0.4, -1.2), Vector2(-0.4, -1.2), Vector2(-0.4, 0.35), Vector2(-0.95, 0.35)]
const TICK := [Vector2(-0.7, 0.05), Vector2(-0.4, 0.35), Vector2(-0.12, 0.05), Vector2(0.5, 0.75), Vector2(0.8, 0.45), Vector2(-0.12, -0.6)]
const FLUTES := 6


static func add(piece: Node3D, id: String, brass: Material, cream: Material, dark: Material) -> void:
	match id:
		"storm_crater":
			# Two bolts into one crater.
			for i in 11:
				var turn := TAU * i / 11.0
				var out := Vector3(sin(turn), 0.0, cos(turn))
				Kit.rod(piece, out * 1.0 + Vector3.DOWN * 2.0, out * 2.2 + Vector3.DOWN * (0.9 if i % 2 == 0 else 1.3), 0.42, 0.24, dark, 6)
			Kit.tin(piece, 1.2, 1.0, 0.3, Vector3(0.0, -2.0, 0.0), brass)
			for side: float in [-1.0, 1.0]:
				Kit.edged(piece, Kit.bolt(0.72), 0.5, Vector3(side * 0.95, 0.45, side * 0.3), brass if side < 0.0 else cream, dark, 0.17)
		"tailwind_spring":
			# An arrow whose shaft is a spring.
			Kit.cord(piece, func(share: float) -> Vector3:
				return Vector3(lerpf(-0.9, 1.0, share), cos(share * TAU * 4.0) * 0.62, sin(share * TAU * 4.0) * 0.62), 52, 0.18, dark)
			Kit.rod(piece, Vector3(-1.6, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), 0.2, 0.2, cream)
			Kit.rod(piece, Vector3(0.95, 0.0, 0.0), Vector3(2.25, 0.0, 0.0), 1.15, 0.03, brass)
			for side: float in [-1.0, 1.0]:
				for i in 3:
					Kit.box(piece, Vector3(1.3, 0.26, 0.3), Vector3(-1.75 + 0.42 * i, side * 0.6, 0.0), brass if i != 1 else dark, side * -0.85)
		"twin_barrel":
			# A shotgun with two barrels, one over the other.
			for y: float in [0.35, 1.15]:
				Kit.rod(piece, Vector3(0.3, y, 0.0), Vector3(-2.1, y, 0.0), 0.42, 0.42, dark)
				Kit.rod(piece, Vector3(-1.9, y, 0.0), Vector3(-2.15, y, 0.0), 0.5, 0.5, cream)
			Kit.box(piece, Vector3(0.35, 1.8, 1.05), Vector3(-1.0, 0.75, 0.0), brass)
			Kit.box(piece, Vector3(1.1, 1.75, 1.0), Vector3(0.4, 0.75, 0.0), brass)
			Kit.slab(piece, PackedVector2Array(GRIP), 0.8, Vector3(0.2, 0.0, 0.0), brass)
			Kit.ring(piece, 0.45, 0.12, Vector3(0.05, -0.55, 0.0), dark)
		"twin_blink":
			# One eye open, one shut.
			var lid := PackedVector2Array()
			for i in 24:
				var turn := TAU * i / 24.0
				lid.append(Vector2(cos(turn) * 1.7, sin(turn) * (0.85 - 0.45 * absf(cos(turn)))))
			Kit.edged(piece, lid, 0.5, Vector3(0.0, 1.1, 0.0), cream, dark, 0.26)
			Kit.stud(piece, 0.6, 0.75, Vector3(0.0, 1.1, 0.0), brass)
			Kit.stud(piece, 0.3, 0.9, Vector3(0.0, 1.1, 0.0), dark)
			Kit.cord(piece, func(share: float) -> Vector3: return Vector3(lerpf(-1.9, 1.9, share), -1.0 - 0.6 * sin(share * PI), 0.0), 18, 0.24, dark)
			for i in 5:
				var x := 0.72 * (i - 2)
				var y := -1.0 - 0.6 * cos(x / 1.9 * PI * 0.5)
				Kit.rod(piece, Vector3(x, y, 0.0), Vector3(x * 1.25, y - 0.75, 0.0), 0.16, 0.1, dark, 8)
		"spare_line":
			# A blasting box, with two lines out of it.
			Kit.box(piece, Vector3(2.0, 1.6, 1.4), Vector3(0.0, -0.3, 0.0), brass)
			Kit.box(piece, Vector3(2.2, 0.3, 1.6), Vector3(0.0, 0.5, 0.0), dark)
			Kit.box(piece, Vector3(1.2, 0.5, 1.5), Vector3(0.0, -0.35, 0.0), cream)
			Kit.tin(piece, 0.18, 0.18, 1.3, Vector3(0.0, 1.2, 0.0), dark)
			Kit.box(piece, Vector3(2.3, 0.42, 0.45), Vector3(0.0, 1.95, 0.0), dark)
			for side: float in [-1.0, 1.0]:
				Kit.cord(piece, func(share: float) -> Vector3:
					return Vector3(side * (1.0 + 0.85 * sin(share * PI * 0.5)), -0.5 - 0.9 * share + 0.35 * sin(share * PI), 0.0), 12, 0.15, dark)
				Kit.tin(piece, 0.36, 0.36, 1.0, Vector3(side * 1.75, -1.75, 0.0), brass)
				Kit.tin(piece, 0.42, 0.42, 0.24, Vector3(side * 1.75, -1.75, 0.0), dark)
		"redjaw_cable":
			# A crane's grab with teeth, open, on its cable.
			Kit.rod(piece, Vector3(0.0, 0.9, 0.0), Vector3(0.0, 2.2, 0.0), 0.2, 0.2, dark)
			Kit.stud(piece, 0.55, 1.0, Vector3(0.0, 0.85, 0.0), dark)
			Kit.stud(piece, 0.26, 1.15, Vector3(0.0, 0.85, 0.0), cream)
			for side: float in [-1.0, 1.0]:
				Kit.cord(piece, func(share: float) -> Vector3:
					var turn := deg_to_rad(lerpf(80.0, -55.0, share))
					return Vector3(side * (0.35 + cos(turn) * 1.35), -0.55 + sin(turn) * 1.35, 0.0), 16, 0.34, brass)
				for i in 3:
					var turn := deg_to_rad(-50.0 + 32.0 * i)
					var from := Vector3(side * (0.35 + cos(turn) * 1.2), -0.55 + sin(turn) * 1.2, 0.0)
					Kit.rod(piece, from, from + Vector3(-side * 0.75, -0.12, 0.0), 0.26, 0.02, dark, 8)
		"twin_jaw":
			# Two jaws, back to back.
			for side: float in [-1.0, 1.0]:
				Kit.jaw(piece, Vector3(side * 0.3, 0.0, 0.0), side, brass, dark, cream, 0.62, 0.95)
		"brass_governor":
			# The two balls that fly out when an engine runs too fast.
			Kit.tin(piece, 0.2, 0.2, 3.8, Vector3(0.0, 0.0, 0.0), dark)
			Kit.tin(piece, 0.95, 1.2, 0.5, Vector3(0.0, -1.95, 0.0), dark)
			Kit.tin(piece, 0.5, 0.5, 0.4, Vector3(0.0, 1.7, 0.0), brass)
			Kit.tin(piece, 0.55, 0.55, 0.45, Vector3(0.0, -0.75, 0.0), brass)
			Kit.tin(piece, 0.62, 0.62, 0.18, Vector3(0.0, -0.75, 0.0), cream)
			for side: float in [-1.0, 1.0]:
				Kit.rod(piece, Vector3(0.0, 1.6, 0.0), Vector3(side * 1.55, 0.35, 0.0), 0.15, 0.15, dark)
				Kit.rod(piece, Vector3(0.0, -0.75, 0.0), Vector3(side * 1.4, 0.35, 0.0), 0.12, 0.12, dark)
				Kit.ball(piece, 0.66, Vector3(side * 1.55, 0.25, 0.0), brass)
		"second_plate":
			# Two round plates, one behind the other.
			for side: float in [-1.0, 1.0]:
				var at := Vector3(side * 0.72, side * 0.62, side * 0.3)
				Kit.stud(piece, 1.4, 0.3, at, brass)
				Kit.ring(piece, 1.35, 0.17, at, dark)
				Kit.ring(piece, 0.8, 0.1, at, dark)
				Kit.stud(piece, 0.34, 0.55, at, cream)
		"hot_breech":
			# A gun's round door, open, and the fire behind it.
			Kit.ring(piece, 1.25, 0.36, Vector3(-0.75, 0.3, 0.0), brass)
			Kit.stud(piece, 1.1, 0.3, Vector3(-0.75, 0.3, 0.0), dark)
			Kit.slab(piece, Kit.flame(0.44), 0.7, Vector3(-0.75, 0.3, 0.0), cream)
			Kit.box(piece, Vector3(0.45, 1.0, 0.8), Vector3(0.85, 0.3, 0.0), dark)
			Kit.rod(piece, Vector3(1.15, 0.3, -0.9), Vector3(1.6, 0.3, 0.9), 0.06, 0.06, dark)
			Kit.tin(piece, 1.05, 1.05, 0.4, Vector3(1.55, 0.3, 0.0), brass).basis = Basis(Vector3.BACK, -PI * 0.5 + 0.35)
			Kit.box(piece, Vector3(2.2, 0.55, 1.3), Vector3(-0.75, -1.45, 0.0), dark)
		"twin_plate":
			# Two shields side by side.
			for side: float in [-1.0, 1.0]:
				var at := Vector3(side * 1.05, side * 0.35, 0.0)
				Kit.edged(piece, PackedVector2Array(SHIELD), 0.5, at, brass, dark, 0.16)
				Kit.box(piece, Vector3(0.28, 2.0, 0.65), at + Vector3(0.0, -0.05, 0.0), cream)
				Kit.box(piece, Vector3(1.5, 0.3, 0.7), at + Vector3(0.0, 0.35, 0.0), dark)
		"storm_collar":
			# A collar with spikes all round, and a bolt for its tag.
			Kit.ring(piece, 1.05, 0.3, Vector3(0.0, 0.6, 0.0), brass)
			for i in 9:
				var way := Vector3.UP.rotated(Vector3.BACK, deg_to_rad(-128.0 + 32.0 * i))
				Kit.rod(piece, Vector3(0.0, 0.6, 0.0) + way * 1.15, Vector3(0.0, 0.6, 0.0) + way * 1.72, 0.27, 0.02, dark, 8)
			Kit.edged(piece, Kit.bolt(0.4), 0.5, Vector3(0.0, -1.2, 0.0), cream, dark, 0.17)
		"double_spool":
			# One axle, two windings and a crank.
			Kit.rod(piece, Vector3(-2.1, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), 0.2, 0.2, dark)
			for x: float in [-1.6, 0.0, 1.6]:
				Kit.rod(piece, Vector3(x - 0.16, 0.0, 0.0), Vector3(x + 0.16, 0.0, 0.0), 1.45, 1.45, dark)
			for x: float in [-0.8, 0.8]:
				Kit.rod(piece, Vector3(x - 0.64, 0.0, 0.0), Vector3(x + 0.64, 0.0, 0.0), 1.05, 1.05, brass)
				Kit.rod(piece, Vector3(x - 0.14, 0.0, 0.0), Vector3(x + 0.14, 0.0, 0.0), 1.13, 1.13, cream)
			Kit.box(piece, Vector3(0.28, 1.6, 0.35), Vector3(2.0, -0.7, 0.0), dark)
		"siege_mortar":
			# A short fat mortar with its shell over the mouth.
			var up := Vector3(-0.6, 0.8, 0.0)
			var foot := Vector3(0.75, -1.5, 0.0)
			Kit.rod(piece, foot, foot + up * 2.4, 0.85, 0.72, brass)
			Kit.ball(piece, 0.88, foot, brass)
			Kit.rod(piece, foot + up * 2.0, foot + up * 2.4, 0.92, 0.92, dark)
			Kit.rod(piece, foot + up * 0.7, foot + up * 0.95, 0.9, 0.9, cream)
			Kit.box(piece, Vector3(3.6, 0.36, 1.7), Vector3(0.1, -2.1, 0.0), dark)
			Kit.rod(piece, Vector3(-1.4, -2.0, 0.0), foot + up * 1.6, 0.17, 0.17, dark)
			Kit.ball(piece, 0.55, foot + up * 3.35, dark)
			Kit.rod(piece, foot + up * 3.4, foot + up * 4.1, 0.5, 0.05, dark)
		"halo_coil":
			# A coil that wears its halo.
			Kit.tin(piece, 1.1, 1.3, 0.5, Vector3(0.0, -1.95, 0.0), dark)
			Kit.coil(piece, 0.55, -1.7, 0.75, 7.0, 0.17, brass)
			Kit.tin(piece, 0.42, 0.42, 2.5, Vector3(0.0, -0.45, 0.0), dark)
			Kit.ball(piece, 0.42, Vector3(0.0, 0.95, 0.0), cream)
			Kit.ring(piece, 1.5, 0.3, Vector3(0.0, 1.45, 0.0), brass).rotation.x = 0.35
			for side: float in [-1.0, 1.0]:
				Kit.slab(piece, Kit.bolt(0.42), 0.3, Vector3(side * 1.45, 0.25, 0.0), dark, side * 0.35)
		"updraft_snare":
			# A noose, and the wind that goes up through it.
			Kit.cord(piece, func(share: float) -> Vector3:
				var turn := share * TAU
				return Vector3(sin(turn) * 1.65, 0.0 - cos(turn) * 1.5 - 0.3, 0.0), 36, 0.24, brass)
			Kit.rod(piece, Vector3(0.0, 1.1, 0.0), Vector3(0.0, 2.2, 0.0), 0.24, 0.24, brass)
			for i in 3:
				Kit.tin(piece, 0.45, 0.45, 0.24, Vector3(0.0, 1.2 + 0.3 * i, 0.0), dark)
			Kit.edged(piece, PackedVector2Array(ARROW), 0.5, Vector3(0.0, -0.55, 0.0), cream, dark, 0.2)
		"hot_cylinder":
			# The drum of a revolver, with one shot fired.
			var line := PackedVector2Array()
			for i in 72:
				var turn := TAU * i / 72.0
				line.append(Vector2.from_angle(turn) * (1.95 - 0.42 * pow(maxf(0.0, cos(turn * FLUTES)), 3.0)))
			Kit.slab(piece, line, 1.3, Vector3.ZERO, brass)
			for i in FLUTES:
				var at := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (i + 0.5) / FLUTES) * 1.25
				Kit.stud(piece, 0.42, 1.4, at, dark)
				if i != 1:
					Kit.stud(piece, 0.2, 1.5, at, cream)
			Kit.stud(piece, 0.36, 1.5, Vector3.ZERO, dark)
		"maul_chain":
			# A maul at the end of a chain that swings through half a circle.
			Kit.chain(piece, func(share: float) -> Vector3:
				var turn := deg_to_rad(lerpf(178.0, 25.0, share))
				return Vector3(-0.35 + cos(turn) * 1.5, 0.5 + sin(turn) * 1.35, 0.0), 6, 0.36, brass)
			Kit.ring(piece, 0.42, 0.17, Vector3(-1.8, 0.2, 0.0), dark)
			Kit.rod(piece, Vector3(1.05, 1.1, 0.0), Vector3(0.75, -0.9, 0.0), 0.24, 0.28, brass)
			Kit.rod(piece, Vector3(-0.75, -1.05, 0.0), Vector3(2.1, -1.45, 0.0), 0.85, 0.85, dark, 8)
			for x: float in [-0.7, 1.75]:
				Kit.rod(piece, Vector3(x, -1.25 - 0.14 * (x - 0.68), 0.0), Vector3(x + 0.28, -1.25 - 0.14 * (x - 0.4), 0.0), 0.96, 0.96, cream, 8)
		"audit_loop":
			# A reading glass that finds every line in order.
			Kit.ring(piece, 1.3, 0.26, Vector3(-0.4, 0.55, 0.0), brass)
			Kit.stud(piece, 1.15, 0.2, Vector3(-0.4, 0.55, 0.0), cream)
			Kit.slab(piece, PackedVector2Array(TICK), 0.5, Vector3(-0.45, 0.45, 0.0), dark)
			Kit.ring(piece, 1.55, 0.1, Vector3(-0.4, 0.55, 0.0), dark)
			Kit.rod(piece, Vector3(0.65, -0.6, 0.0), Vector3(1.8, -1.85, 0.0), 0.36, 0.42, dark)
