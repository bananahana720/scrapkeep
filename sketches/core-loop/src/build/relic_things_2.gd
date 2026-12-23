extends RefCounted

# The dear pieces of the third and fourth park, each as the thing in its name, by the rules of relic_things.gd.
# "Bank a second" always hangs as two. The walls out there are pale, so every pale bit has a dark edge or a dark neighbour.

const Kit := preload("res://src/build/shape_kit.gd")

const IDS := ["pit_coil", "spare_spring", "hot_barrel", "thin_smoke", "deep_satchel", "spare_cable", "jaw_spring", "spare_flywheel",
	"plate_hinge", "second_kick", "brace_spring", "fault_tap", "reserve_bobbin", "wrecking_chain", "tape_loop", "slotted_rail", "fuse_train",
	"storm_sling", "flare_cluster", "march_lane"]

const SATCHEL := [Vector2(-1.25, 0.9), Vector2(1.25, 0.9), Vector2(1.6, -1.9), Vector2(1.2, -2.2), Vector2(-1.2, -2.2), Vector2(-1.6, -1.9)]
const FLAP := [Vector2(-1.4, 1.05), Vector2(1.4, 1.05), Vector2(1.45, 0.1), Vector2(0.0, -0.75), Vector2(-1.45, 0.1)]
const LEAF := [Vector2(0.2, 1.7), Vector2(2.0, 1.0), Vector2(2.0, -1.0), Vector2(0.2, -1.7)]


static func add(piece: Node3D, id: String, brass: Material, cream: Material, dark: Material) -> void:
	match id:
		"pit_coil":
			# A coil that rises out of a pit.
			Kit.tin(piece, 1.95, 1.0, 1.2, Vector3(0.0, -1.6, 0.0), dark)
			Kit.ring(piece, 1.85, 0.2, Vector3(0.0, -1.0, 0.0), cream).rotation.x = 0.0
			Kit.coil(piece, 0.95, -0.9, 1.55, 3.5, 0.26, brass)
			Kit.tin(piece, 0.3, 0.3, 3.0, Vector3(0.0, 0.3, 0.0), dark)
			Kit.ball(piece, 0.45, Vector3(0.0, 1.85, 0.0), dark)
		"spare_spring":
			for side: float in [-1.0, 1.0]:
				_spring(piece, Vector3(side * 1.12, 0.0, 0.0), brass, cream, dark)
		"hot_barrel":
			# A gun barrel with cooling rings, and the heat that stands over it.
			Kit.rod(piece, Vector3(2.0, -0.9, 0.0), Vector3(-2.0, -0.9, 0.0), 0.62, 0.5, brass)
			for i in 5:
				Kit.rod(piece, Vector3(1.5 - 0.5 * i, -0.9, 0.0), Vector3(1.3 - 0.5 * i, -0.9, 0.0), 0.98, 0.98, dark)
			Kit.rod(piece, Vector3(-1.6, -0.9, 0.0), Vector3(-2.15, -0.9, 0.0), 0.8, 0.8, dark)
			Kit.rod(piece, Vector3(-1.75, -0.9, 0.0), Vector3(-1.95, -0.9, 0.0), 0.88, 0.88, cream)
			for i in 3:
				Kit.wave(piece, Vector3(1.1 * (i - 1), 0.4, 0.0), 1.7, 0.26, 0.17, dark)
		"thin_smoke":
			# A pot, and one thin line of smoke that curls up on itself.
			Kit.tin(piece, 1.25, 0.85, 1.1, Vector3(0.0, -1.65, 0.0), brass)
			Kit.ring(piece, 1.2, 0.18, Vector3(0.0, -1.1, 0.0), cream).rotation.x = 0.0
			Kit.tin(piece, 1.15, 1.15, 0.2, Vector3(0.0, -1.12, 0.0), dark)
			Kit.rimmed_cord(piece, func(share: float) -> Vector3: return Vector3(sin(share * TAU) * 0.65, -1.0 + 1.9 * share, 0.0), 18, 0.2, dark, cream)
			Kit.rimmed_cord(piece, func(share: float) -> Vector3:
				var turn := share * TAU * 1.4
				return Vector3(0.95 - cos(turn) * 0.95 * (1.0 - 0.75 * share), 0.9 + sin(turn) * 0.95 * (1.0 - 0.75 * share), 0.0), 26, 0.2, dark, cream)
		"deep_satchel":
			# A deep bag with its strap.
			Kit.edged(piece, PackedVector2Array(SATCHEL), 1.3, Vector3.ZERO, brass, cream, 0.14)
			Kit.slab(piece, PackedVector2Array(FLAP), 1.65, Vector3.ZERO, dark)
			for line: PackedVector2Array in Geometry2D.offset_polygon(PackedVector2Array(FLAP), 0.14, Geometry2D.JOIN_MITER):
				Kit.slab(piece, line, 1.45, Vector3.ZERO, cream)
			Kit.box(piece, Vector3(0.6, 0.75, 1.75), Vector3(0.0, -0.4, 0.0), cream)
			Kit.rimmed_cord(piece, func(share: float) -> Vector3: return Vector3(cos(share * PI) * 1.2, 0.95 + sin(share * PI) * 1.12, 0.0), 16, 0.17, dark, cream)
		"spare_cable":
			# Two hooks, each on its own cable.
			for side: float in [-1.0, 1.0]:
				var at := Vector3(side * 1.1 + 0.45, side * 0.2, 0.0)
				Kit.rod(piece, at + Vector3(0.0, 0.5, 0.0), at + Vector3(0.0, 1.9, 0.0), 0.2, 0.2, dark)
				Kit.tin(piece, 0.42, 0.42, 0.5, at + Vector3(0.0, 0.45, 0.0), dark)
				Kit.tin(piece, 0.5, 0.5, 0.2, at + Vector3(0.0, 0.45, 0.0), cream)
				Kit.rod(piece, at + Vector3(0.0, 0.25, 0.0), at + Vector3(0.0, -0.75, 0.0), 0.27, 0.27, brass)
				Kit.cord(piece, func(share: float) -> Vector3:
					var turn := -PI * 1.12 * share
					return at + Vector3(-0.68 + cos(turn) * 0.68, -0.75 + sin(turn) * 0.72, 0.0), 14, 0.27, brass)
				Kit.rod(piece, at + Vector3(-1.3, -0.62, 0.0), at + Vector3(-1.0, 0.1, 0.0), 0.32, 0.03, brass)
		"jaw_spring":
			# A jaw with teeth, and the spring that shuts it.
			Kit.jaw(piece, Vector3(1.6, -0.1, 0.0), -1.0, brass, dark, cream)
			Kit.coil(piece, 0.42, -0.75, 0.6, 3.0, 0.14, dark)
		"spare_flywheel":
			for side: float in [-1.0, 1.0]:
				_wheel(piece, Vector3(side * 0.95, side * 0.85, side * 0.35), brass, cream, dark)
		"plate_hinge":
			# A door hinge, laid open.
			for side: float in [-1.0, 1.0]:
				var leaf := PackedVector2Array()
				for dot: Vector2 in LEAF:
					leaf.append(Vector2(dot.x * side, dot.y))
				Kit.slab(piece, leaf, 0.4, Vector3.ZERO, brass)
				for hole: Vector2 in [Vector2(0.8, 0.95), Vector2(0.8, -0.95), Vector2(1.6, 0.0)]:
					Kit.stud(piece, 0.26, 0.6, Vector3(hole.x * side, hole.y, 0.0), dark)
			for i in 5:
				Kit.tin(piece, 0.4, 0.4, 0.72, Vector3(0.0, 0.74 * (i - 2), 0.0), dark if i % 2 == 0 else cream)
			Kit.ball(piece, 0.46, Vector3(0.0, 1.9, 0.0), dark)
		"second_kick":
			# Two boots, one after the other.
			for side: float in [-1.0, 1.0]:
				_boot(piece, Vector3(side * 0.95 - 0.2, side * 0.75 - 0.1, side * -0.3), brass, cream, dark)
		"brace_spring":
			# A plate that a strong spring holds up against a block.
			Kit.box(piece, Vector3(0.6, 3.9, 1.6), Vector3(-1.75, 0.0, 0.0), brass)
			Kit.box(piece, Vector3(0.8, 0.5, 1.75), Vector3(-1.75, 1.2, 0.0), dark)
			Kit.box(piece, Vector3(0.8, 0.5, 1.75), Vector3(-1.75, -1.2, 0.0), dark)
			Kit.cord(piece, func(share: float) -> Vector3:
				return Vector3(lerpf(-1.4, 1.2, share), cos(share * TAU * 4.0) * 0.85, sin(share * TAU * 4.0) * 0.85), 52, 0.2, dark)
			Kit.rod(piece, Vector3(-1.4, 0.0, 0.0), Vector3(1.4, 0.0, 0.0), 0.26, 0.26, cream)
			Kit.box(piece, Vector3(0.9, 2.3, 1.6), Vector3(1.65, 0.0, 0.0), brass)
		"fault_tap":
			# A water tap that drips a bolt.
			Kit.box(piece, Vector3(2.4, 0.42, 0.42), Vector3(0.5, 1.9, 0.0), dark)
			Kit.tin(piece, 0.24, 0.24, 0.9, Vector3(0.5, 1.4, 0.0), dark)
			Kit.tin(piece, 0.6, 0.6, 1.0, Vector3(0.5, 0.75, 0.0), brass)
			Kit.rod(piece, Vector3(2.0, 0.55, 0.0), Vector3(0.0, 0.55, 0.0), 0.46, 0.46, brass)
			Kit.rod(piece, Vector3(2.1, 0.55, 0.0), Vector3(1.75, 0.55, 0.0), 0.8, 0.8, dark)
			Kit.cord(piece, func(share: float) -> Vector3:
				var turn := PI * 0.5 + PI * 0.5 * share
				return Vector3(-0.1 + cos(turn) * 1.1, -0.55 + sin(turn) * 1.1, 0.0), 10, 0.45, brass)
			Kit.tin(piece, 0.6, 0.6, 0.35, Vector3(-1.2, -0.6, 0.0), dark)
			Kit.edged(piece, Kit.bolt(0.33), 0.5, Vector3(-1.1, -1.4, 0.0), cream, dark, 0.14)
		"reserve_bobbin":
			# Two bobbins, each with a loose end of thread.
			for side: float in [-1.0, 1.0]:
				var x := side * 1.12
				for y: float in [-1.3, 1.3]:
					Kit.tin(piece, 1.0, 1.0, 0.34, Vector3(x, y, 0.0), dark)
				Kit.tin(piece, 0.34, 0.34, 3.5, Vector3(x, 0.0, 0.0), dark)
				for i in 6:
					Kit.ring(piece, 0.6, 0.2, Vector3(x, 0.38 * (i - 2.5), 0.0), brass if i % 3 != 1 else cream).rotation.x = 0.0
				Kit.cord(piece, func(share: float) -> Vector3:
					return Vector3(x + side * (0.75 + 0.22 * sin(share * TAU)), -0.7 - 1.4 * share, 0.7), 12, 0.11, brass)
		"wrecking_chain":
			# The ball of a wrecking crane on its chain.
			Kit.chain(piece, func(share: float) -> Vector3: return Vector3(0.9 - 0.9 * share, 2.0 - 1.6 * share, 0.0), 4, 0.32, brass)
			Kit.ball(piece, 1.35, Vector3(0.0, -0.85, 0.0), dark)
			Kit.tin(piece, 0.5, 0.7, 0.45, Vector3(0.0, 0.45, 0.0), brass)
			Kit.tin(piece, 1.4, 1.4, 0.3, Vector3(0.0, -0.85, 0.0), cream)
		"tape_loop":
			# One tape round two reels.
			Kit.cord(piece, func(share: float) -> Vector3: return Kit.track(share, 1.05, 1.0), 44, 0.2, dark)
			for side: float in [-1.0, 1.0]:
				var at := Vector3(side * 1.05, 0.0, 0.0)
				Kit.stud(piece, 0.74, 0.5, at, brass)
				Kit.stud(piece, 0.3, 0.8, at, dark)
				for i in 3:
					Kit.stud(piece, 0.15, 0.62, at + Vector3.UP.rotated(Vector3.BACK, TAU * i / 3.0) * 0.5, cream)
			Kit.box(piece, Vector3(1.0, 0.55, 0.75), Vector3(0.0, 1.0, 0.0), brass)
		"slotted_rail":
			# A rail with one long slot, and the runner that throws sparks in it.
			var lean := 0.42
			var way := Vector3.RIGHT.rotated(Vector3.BACK, lean)
			var up := Vector3.UP.rotated(Vector3.BACK, lean)
			Kit.box(piece, Vector3(4.3, 1.1, 0.6), up * -0.35, brass, lean)
			for side: float in [-1.0, 1.0]:
				Kit.box(piece, Vector3(4.4, 0.3, 1.4), up * (0.6 * side - 0.35), dark, lean)
			Kit.box(piece, Vector3(3.5, 0.55, 0.7), up * -0.35, cream, lean)
			Kit.box(piece, Vector3(3.3, 0.35, 0.8), up * -0.35, dark, lean)
			var at := way * 0.75 + up * -0.35
			Kit.star(piece, at + up * 0.6, 1.25, 10, dark, brass)
			Kit.stud(piece, 0.55, 1.5, at, brass)
			Kit.stud(piece, 0.27, 1.65, at, cream)
		"fuse_train":
			# A small engine whose chimney burns like a fuse.
			Kit.rod(piece, Vector3(-1.75, -0.45, 0.0), Vector3(0.6, -0.45, 0.0), 0.72, 0.72, brass)
			Kit.rod(piece, Vector3(-1.85, -0.45, 0.0), Vector3(-1.6, -0.45, 0.0), 0.82, 0.82, dark)
			Kit.box(piece, Vector3(1.3, 2.0, 1.5), Vector3(1.2, 0.0, 0.0), brass)
			Kit.box(piece, Vector3(1.7, 0.3, 1.8), Vector3(1.2, 1.1, 0.0), dark)
			Kit.box(piece, Vector3(0.6, 0.6, 1.6), Vector3(1.2, 0.4, 0.0), cream)
			for x: float in [-1.3, -0.1, 1.2]:
				Kit.stud(piece, 0.55, 1.7, Vector3(x, -1.5, 0.0), dark)
				Kit.stud(piece, 0.22, 1.8, Vector3(x, -1.5, 0.0), cream)
			Kit.tin(piece, 0.42, 0.28, 0.9, Vector3(-1.15, 0.6, 0.0), dark)
			Kit.star(piece, Vector3(-1.15, 1.55, 0.0), 0.75, 8, dark, brass)
		"storm_sling":
			# A slingshot with a bolt in it.
			Kit.rod(piece, Vector3(0.0, -2.2, 0.0), Vector3(0.0, -0.6, 0.0), 0.4, 0.36, brass)
			Kit.tin(piece, 0.5, 0.5, 0.8, Vector3(0.0, -1.75, 0.0), dark)
			for side: float in [-1.0, 1.0]:
				Kit.rod(piece, Vector3(0.0, -0.75, 0.0), Vector3(side * 1.6, 0.85, 0.0), 0.36, 0.32, brass)
				Kit.rod(piece, Vector3(side * 1.55, 0.7, 0.0), Vector3(side * 1.55, 1.75, 0.0), 0.32, 0.32, brass)
				Kit.rod(piece, Vector3(side * 1.55, 1.45, 0.0), Vector3(0.0, 0.75, 0.0), 0.14, 0.14, dark)
			Kit.edged(piece, Kit.bolt(0.5), 0.5, Vector3(0.0, 0.95, 0.0), cream, dark, 0.17)
		"flare_cluster":
			# Four flares in one fist.
			for i in 4:
				var way := Vector3.UP.rotated(Vector3.BACK, deg_to_rad(23.0 * (i - 1.5)))
				var foot := Vector3(0.0, -2.1, 0.0)
				Kit.rod(piece, foot, foot + way * 2.7, 0.2, 0.3, brass)
				Kit.star(piece, foot + way * 3.25, 0.66, 7, dark, cream)
			Kit.tin(piece, 0.72, 0.5, 0.7, Vector3(0.0, -1.5, 0.0), dark)
		"march_lane":
			# A marching drum and its two sticks.
			Kit.tin(piece, 1.5, 1.5, 1.7, Vector3(0.0, -1.0, 0.0), brass)
			for y: float in [-1.85, -0.15]:
				Kit.tin(piece, 1.62, 1.62, 0.3, Vector3(0.0, y, 0.0), dark)
			Kit.tin(piece, 1.48, 1.48, 0.12, Vector3(0.0, 0.05, 0.0), cream)
			for i in 12:
				var from := Vector3(sin(TAU * i / 12.0), 0.0, cos(TAU * i / 12.0)) * 1.55
				var to := Vector3(sin(TAU * (i + 1) / 12.0), 0.0, cos(TAU * (i + 1) / 12.0)) * 1.55
				var up := -0.3 if i % 2 == 0 else -1.7
				Kit.rod(piece, from + Vector3.UP * up, to + Vector3.UP * (-2.0 - up), 0.08, 0.08, dark, 6)
			for side: float in [-1.0, 1.0]:
				Kit.rod(piece, Vector3(side * -0.75, 0.2, side * 0.2), Vector3(side * 1.5, 1.8, side * 0.2), 0.17, 0.17, dark)
				Kit.ball(piece, 0.34, Vector3(side * -0.75, 0.32, side * 0.2), dark)


static func _spring(piece: Node3D, at: Vector3, brass: Material, cream: Material, dark: Material) -> void:
	Kit.cord(piece, func(share: float) -> Vector3:
		return at + Vector3(cos(share * TAU * 4.0) * 0.66, lerpf(-1.6, 1.6, share), sin(share * TAU * 4.0) * 0.66), 52, 0.2, brass)
	for y: float in [-1.8, 1.8]:
		Kit.tin(piece, 0.98, 0.98, 0.36, at + Vector3(0.0, y, 0.0), dark)
	Kit.tin(piece, 0.26, 0.26, 3.4, at, cream)


static func _wheel(piece: Node3D, at: Vector3, brass: Material, cream: Material, dark: Material) -> void:
	Kit.ring(piece, 1.02, 0.25, at, brass)
	for i in 3:
		var out := Vector3.UP.rotated(Vector3.BACK, PI * i / 3.0)
		Kit.rod(piece, at - out, at + out, 0.13, 0.13, dark)
	Kit.stud(piece, 0.34, 0.6, at, dark)
	Kit.stud(piece, 0.2, 0.7, at, cream)


static func _boot(piece: Node3D, at: Vector3, brass: Material, cream: Material, dark: Material) -> void:
	Kit.tin(piece, 0.5, 0.46, 1.25, at + Vector3(-0.4, 0.5, 0.0), brass)
	Kit.ball(piece, 0.55, at + Vector3(-0.35, -0.2, 0.0), brass)
	Kit.ball(piece, 0.52, at + Vector3(0.45, -0.32, 0.0), brass, Vector3(1.5, 0.75, 1.0))
	Kit.box(piece, Vector3(2.05, 0.26, 1.0), at + Vector3(0.15, -0.72, 0.0), dark)
	Kit.box(piece, Vector3(0.6, 0.35, 1.0), at + Vector3(-0.55, -0.95, 0.0), dark)
	Kit.tin(piece, 0.6, 0.6, 0.3, at + Vector3(-0.4, 1.15, 0.0), dark)
	Kit.tin(piece, 0.54, 0.54, 0.2, at + Vector3(-0.4, 0.75, 0.0), cream)
