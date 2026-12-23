extends RefCounted

# The dear pieces of the first two parks, each as the thing in its name. Aged brass, worn cream and dark iron only:
# the outline alone tells them apart. Every shape uses all three.

const Kit := preload("res://src/build/shape_kit.gd")

const IDS := ["crater_heart", "muzzle_heart", "redline_spring", "rain_heart", "long_fuse", "taut_cable", "vice_heart", "gutter_heart",
	"rake_heart", "oiled_flywheel", "return_spring", "ink_heart", "double_entry", "kick_spring", "brace_pin", "walking_lane", "rush_wake",
	"return_wire", "brass_loop"]

const SOLE := [Vector2(-0.45, -0.75), Vector2(0.45, -0.75), Vector2(0.65, 0.4), Vector2(0.6, 1.25), Vector2(0.15, 1.7), Vector2(-0.4, 1.5), Vector2(-0.7, 0.8), Vector2(-0.6, 0.0)]


static func add(piece: Node3D, id: String, brass: Material, cream: Material, dark: Material) -> void:
	match id:
		"crater_heart":
			# A heart in the crater it made.
			for i in 11:
				var turn := TAU * i / 11.0
				var out := Vector3(sin(turn), 0.0, cos(turn))
				Kit.rod(piece, out * 1.0 + Vector3.DOWN * 1.9, out * 2.2 + Vector3.DOWN * (0.6 if i % 2 == 0 else 1.0), 0.42, 0.24, dark, 6)
			Kit.tin(piece, 1.2, 1.0, 0.3, Vector3(0.0, -1.9, 0.0), brass)
			Kit.slab(piece, Kit.heart(0.1), 0.9, Vector3(0.0, 0.35, 0.0), brass)
			Kit.box(piece, Vector3(0.3, 1.9, 1.05), Vector3(0.0, 0.3, 0.0), cream)
		"muzzle_heart":
			# A wide muzzle, and the blast right in front of it.
			Kit.rod(piece, Vector3(2.1, 0.0, 0.0), Vector3(0.7, 0.0, 0.0), 0.6, 0.7, brass)
			Kit.rod(piece, Vector3(0.7, 0.0, 0.0), Vector3(-0.35, 0.0, 0.0), 0.7, 1.45, brass)
			Kit.rod(piece, Vector3(-0.3, 0.0, 0.0), Vector3(-0.55, 0.0, 0.0), 1.55, 1.55, dark)
			for i in 7:
				var way := Vector3.LEFT.rotated(Vector3.BACK, deg_to_rad(-66.0 + 22.0 * i))
				Kit.rod(piece, Vector3(-0.4, 0.0, 0.0) + way * 0.5, Vector3(-0.4, 0.0, 0.0) + way * (1.9 if i % 2 == 1 else 1.4), 0.3, 0.02, cream, 8)
		"redline_spring":
			# A speed gauge with its needle past the mark, on a spring.
			Kit.slab(piece, _fan(1.9, 0.0, 180.0), 0.6, Vector3(0.0, -0.2, 0.0), cream)
			Kit.cord(piece, func(share: float) -> Vector3: return Vector3(cos(share * PI) * 1.95, sin(share * PI) * 1.95 - 0.2, 0.0), 18, 0.24, brass)
			Kit.box(piece, Vector3(4.2, 0.35, 0.8), Vector3(0.0, -0.3, 0.0), brass)
			Kit.box(piece, Vector3(0.3, 1.6, 0.85), Vector3(0.68, 0.32, 0.0), dark, -1.0)
			Kit.rod(piece, Vector3(0.0, -0.05, -0.45), Vector3(0.0, -0.05, 0.45), 0.36, 0.36, dark)
			Kit.coil(piece, 0.75, -2.1, -0.5, 3.0, 0.17, dark)
		"rain_heart":
			# A cloud that drops three at once.
			for puff: Vector3 in [Vector3(-1.2, 0.6, 0.8), Vector3(-0.2, 1.05, 1.0), Vector3(1.0, 0.7, 0.9), Vector3(0.2, 0.4, 0.85)]:
				Kit.ball(piece, puff.z, Vector3(puff.x, puff.y, 0.0), cream)
			for i in 3:
				var at := Vector3(1.25 * (i - 1), -1.45 if i == 1 else -1.0, 0.0)
				Kit.ball(piece, 0.46, at, brass)
				Kit.rod(piece, at + Vector3.UP * 0.2, at + Vector3.UP * 0.95, 0.4, 0.03, brass)
				Kit.tin(piece, 0.5, 0.5, 0.14, at, dark)
		"long_fuse":
			# Three sticks and a fuse that goes the long way round.
			for i in 3:
				Kit.tin(piece, 0.42, 0.42, 1.9, Vector3(0.84 * (i - 1), -1.2, 0.0), brass)
			Kit.box(piece, Vector3(2.7, 0.35, 1.0), Vector3(0.0, -1.2, 0.0), cream)
			Kit.cord(piece, func(share: float) -> Vector3:
				var turn := share * TAU * 1.75
				return Vector3(sin(turn) * (0.35 + 1.45 * share), -0.3 + 2.2 * share, 0.0), 36, 0.17, dark)
			Kit.ball(piece, 0.36, Vector3(-1.8, 1.9, 0.0), cream)
		"taut_cable":
			# A cable pulled tight between two eyes.
			for side: float in [-1.0, 1.0]:
				Kit.ring(piece, 0.6, 0.26, Vector3(side * 1.6, side * 1.3, 0.0), brass)
				Kit.rod(piece, Vector3(side * 0.45, side * 0.37, 0.0), Vector3(side * 1.15, side * 0.94, 0.0), 0.16, 0.16, cream)
				Kit.rod(piece, Vector3(side * 0.95, side * 0.77, 0.0), Vector3(side * 1.25, side * 1.02, 0.0), 0.34, 0.34, dark)
			Kit.rod(piece, Vector3(-0.7, -0.57, 0.0), Vector3(0.7, 0.57, 0.0), 0.5, 0.5, dark, 6)
			Kit.rod(piece, Vector3(-0.2, -0.16, 0.0), Vector3(0.2, 0.16, 0.0), 0.62, 0.62, brass, 6)
		"vice_heart":
			# A bench vice that holds a heart.
			Kit.box(piece, Vector3(4.0, 0.5, 1.2), Vector3(0.0, -1.85, 0.0), dark)
			Kit.box(piece, Vector3(0.7, 2.6, 1.3), Vector3(-1.45, -0.4, 0.0), dark)
			Kit.box(piece, Vector3(0.7, 2.6, 1.3), Vector3(1.3, -0.4, 0.0), dark)
			Kit.rod(piece, Vector3(1.6, -0.5, 0.0), Vector3(2.25, -0.5, 0.0), 0.28, 0.28, brass)
			Kit.box(piece, Vector3(0.2, 1.7, 0.2), Vector3(2.25, -0.5, 0.0), brass)
			for side: float in [-1.0, 1.0]:
				Kit.box(piece, Vector3(0.24, 2.2, 1.2), Vector3(side * 0.96 - 0.08, -0.2, 0.0), cream)
			Kit.slab(piece, Kit.heart(0.075), 0.9, Vector3(-0.08, 0.4, 0.0), brass)
		"gutter_heart":
			# A drain grate.
			Kit.ring(piece, 1.75, 0.34, Vector3.ZERO, brass)
			for i in 5:
				var x := 0.62 * (i - 2)
				Kit.box(piece, Vector3(0.28, 2.0 * sqrt(1.7 * 1.7 - x * x), 0.4), Vector3(x, 0.0, 0.0), dark)
			Kit.box(piece, Vector3(3.4, 0.36, 0.55), Vector3.ZERO, cream)
		"rake_heart":
			# A rake, teeth down.
			Kit.rod(piece, Vector3(0.0, -0.6, 0.0), Vector3(0.0, 2.2, 0.0), 0.24, 0.2, cream)
			Kit.box(piece, Vector3(4.2, 0.5, 0.6), Vector3(0.0, -0.75, 0.0), brass)
			for i in 6:
				var x := 0.76 * (i - 2.5)
				Kit.rod(piece, Vector3(x, -0.8, 0.0), Vector3(x, -2.2, 0.0), 0.2, 0.06, dark, 8)
			for side: float in [-1.0, 1.0]:
				Kit.rod(piece, Vector3(side * 1.3, -0.7, 0.0), Vector3(0.0, 0.5, 0.0), 0.12, 0.12, dark, 8)
		"oiled_flywheel":
			# A wheel with a fat drop of oil under it.
			Kit.ring(piece, 1.35, 0.32, Vector3(0.0, 0.55, 0.0), brass)
			for i in 2:
				var out := Vector3.UP.rotated(Vector3.BACK, PI * 0.25 + PI * 0.5 * i) * 1.2
				Kit.rod(piece, Vector3(0.0, 0.55, 0.0) - out, Vector3(0.0, 0.55, 0.0) + out, 0.17, 0.17, cream)
			Kit.rod(piece, Vector3(0.0, 0.55, -0.45), Vector3(0.0, 0.55, 0.45), 0.42, 0.42, cream)
			Kit.ball(piece, 0.55, Vector3(0.0, -1.65, 0.0), dark)
			Kit.rod(piece, Vector3(0.0, -1.5, 0.0), Vector3(0.0, -0.65, 0.0), 0.5, 0.02, dark)
		"return_spring":
			# An arrow that comes back.
			Kit.cord(piece, func(share: float) -> Vector3:
				var turn := deg_to_rad(-60.0 + 270.0 * share)
				return Vector3(cos(turn), sin(turn), 0.0) * 1.45, 24, 0.34, brass)
			Kit.rod(piece, Vector3(-1.28, -0.6, 0.0), Vector3(-0.5, -1.75, 0.0), 0.95, 0.03, brass)
			Kit.ball(piece, 0.5, Vector3(0.72, -1.25, 0.0), dark)
			Kit.coil(piece, 0.5, -0.65, 0.7, 3.0, 0.14, cream)
		"ink_heart":
			# An ink pot with its pen.
			Kit.tin(piece, 0.75, 1.45, 1.6, Vector3(-0.2, -1.3, 0.0), brass)
			Kit.tin(piece, 0.62, 0.62, 0.5, Vector3(-0.2, -0.3, 0.0), dark)
			Kit.tin(piece, 0.8, 0.8, 0.22, Vector3(-0.2, -0.02, 0.0), dark)
			Kit.rod(piece, Vector3(-0.2, -0.1, 0.0), Vector3(1.5, 2.1, 0.0), 0.1, 0.1, dark, 8)
			Kit.rod(piece, Vector3(0.2, 0.42, 0.0), Vector3(1.55, 2.2, 0.0), 0.62, 0.1, cream).scale.z = 0.25
		"double_entry":
			# An open book.
			for side: float in [-1.0, 1.0]:
				Kit.box(piece, Vector3(2.2, 2.9, 0.3), Vector3(side * 1.05, 0.0, 0.0), brass, side * 0.14)
				Kit.box(piece, Vector3(1.9, 2.55, 0.5), Vector3(side * 1.05, 0.08, 0.0), cream, side * 0.14)
				for i in 4:
					Kit.box(piece, Vector3(1.4, 0.16, 0.56), Vector3(side * 1.05 - side * 0.14 * (0.6 * i - 0.9), 0.6 * i - 0.9, 0.0), dark, side * 0.14)
			Kit.box(piece, Vector3(0.4, 3.1, 0.6), Vector3(0.0, -0.15, 0.0), brass)
		"kick_spring":
			# A boot on a spring.
			Kit.tin(piece, 0.72, 0.66, 1.9, Vector3(-0.55, 1.05, 0.0), brass)
			Kit.ball(piece, 0.8, Vector3(-0.45, 0.0, 0.0), brass)
			Kit.ball(piece, 0.75, Vector3(0.75, -0.2, 0.0), brass, Vector3(1.5, 0.75, 1.0))
			Kit.box(piece, Vector3(3.0, 0.34, 1.4), Vector3(0.3, -0.75, 0.0), dark)
			Kit.tin(piece, 0.84, 0.84, 0.34, Vector3(-0.55, 1.9, 0.0), cream)
			Kit.coil(piece, 0.75, -2.15, -0.95, 2.5, 0.17, cream)
		"brace_pin":
			# A lock pin with its ring.
			Kit.ring(piece, 0.85, 0.24, Vector3(0.0, 1.35, 0.0), brass)
			Kit.tin(piece, 0.95, 0.95, 0.4, Vector3(0.0, 0.3, 0.0), dark)
			Kit.tin(piece, 0.55, 0.55, 1.6, Vector3(0.0, -0.6, 0.0), cream)
			Kit.tin(piece, 0.55, 0.06, 0.8, Vector3(0.0, -1.8, 0.0), cream)
			Kit.rod(piece, Vector3(-1.1, -1.0, 0.0), Vector3(1.1, -1.0, 0.0), 0.17, 0.17, brass)
		"walking_lane":
			# Two boot prints, one ahead of the other.
			for side: float in [-1.0, 1.0]:
				var at := Vector3(side * 1.0, side * 0.45, 0.0)
				var sole := PackedVector2Array()
				for dot: Vector2 in SOLE:
					sole.append(Vector2(dot.x * side, dot.y))
				Kit.slab(piece, sole, 0.5, at, brass)
				Kit.box(piece, Vector3(0.95, 0.75, 0.5), at + Vector3(0.0, -1.3, 0.0), dark)
				for i in 3:
					Kit.box(piece, Vector3(0.95, 0.2, 0.66), at + Vector3(0.0, 0.05 + 0.5 * i, 0.0), cream)
		"rush_wake":
			# A ball at full speed, and the streaks behind it.
			Kit.ball(piece, 1.05, Vector3(1.2, 0.0, 0.0), brass)
			for i in 3:
				var y := 0.85 * (i - 1)
				var far := -2.3 if i == 1 else -1.6
				Kit.rod(piece, Vector3(0.9, y, 0.0), Vector3(far, y, 0.0), 0.4, 0.24, dark)
			Kit.tin(piece, 1.12, 1.12, 0.3, Vector3(1.2, 0.0, 0.0), cream)
		"return_wire":
			# A wire between two posts, with a spark at both ends.
			for side: float in [-1.0, 1.0]:
				Kit.tin(piece, 0.3, 0.42, 2.9, Vector3(side * 1.55, -0.7, 0.0), brass)
				Kit.ball(piece, 0.36, Vector3(side * 1.55, 0.95, 0.0), dark)
				for i in 5:
					var way := Vector3.UP.rotated(Vector3.BACK, deg_to_rad(-90.0 + 45.0 * i))
					Kit.rod(piece, Vector3(side * 1.55, 0.95, 0.0) + way * 0.3, Vector3(side * 1.55, 0.95, 0.0) + way * 0.85, 0.17, 0.02, cream, 8)
			Kit.cord(piece, func(share: float) -> Vector3: return Vector3(lerpf(-1.5, 1.5, share), 0.9 - 0.8 * sin(share * PI), 0.0), 14, 0.15, dark)
		"brass_loop":
			# Two loops, one through the other.
			Kit.ring(piece, 1.2, 0.34, Vector3(-0.6, 0.6, 0.0), brass)
			Kit.ring(piece, 1.0, 0.28, Vector3(0.75, -0.75, 0.0), cream).rotation.y = 0.9
			Kit.ball(piece, 0.44, Vector3(-1.45, 1.45, 0.0), dark)


static func _fan(far: float, from: float, to: float) -> PackedVector2Array:
	var line := PackedVector2Array([Vector2.ZERO])
	for i in 19:
		line.append(Vector2.from_angle(deg_to_rad(lerpf(from, to, i / 18.0))) * far)
	return line
