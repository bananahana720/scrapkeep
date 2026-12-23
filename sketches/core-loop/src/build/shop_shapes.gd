extends RefCounted

# What the pieces look like that a selling rack hangs most often. Same rules as the gift's: the thing the name says,
# told by its outline alone, one colour of its own, no glow.

const Kit := preload("res://src/build/shape_kit.gd")
const Palette := preload("res://src/core/palette.gd")

const OWN := {
	"pylon_capacitor": Palette.COBALT, "runner_overclock": Palette.OLD_VERDIGRIS, "overpressure": Palette.COPPER, "fast_hands": Palette.LEDGER_CREAM,
	"rivet_seam": Palette.OLD_VERDIGRIS, "brace_frame": Palette.SLATE_INK, "frost_barb": Palette.ICE, "hairline_fracture": Palette.SLATE,
	"pin_setter": Palette.COPPER, "static_burr": Palette.ARC, "halo_rig": Palette.APRICOT, "patch_tether": Palette.COBALT,
	"brass_drum": Palette.BRASS, "barrage_spring": Palette.APRICOT, "glide_vane": Palette.DAWN_VIOLET, "echo_locator": Palette.OLD_VERDIGRIS,
	"flywheel": Palette.SLATE_INK, "beacon_lamp": Palette.COPPER, "domino_wire": Palette.LEDGER_CREAM, "spring_shims": Palette.COPPER,
}
const BURR_SPIKES := 20
const ROUNDS := 6


static func add(piece: Node3D, id: String, own: Material, brass: Material, cream: Material, dark: Material) -> void:
	match id:
		"pylon_capacitor":
			# A power pylon with its insulators.
			for side: float in [-1.0, 1.0]:
				Kit.rod(piece, Vector3(side * 1.15, -2.1, 0.0), Vector3(side * 0.2, 1.9, 0.0), 0.2, 0.16, brass)
				Kit.rod(piece, Vector3(side * 0.95, -1.3, 0.0), Vector3(side * -0.62, 0.1, 0.0), 0.13, 0.13, brass)
				for arm: Vector2 in [Vector2(1.9, 1.35), Vector2(1.45, 0.3)]:
					Kit.tin(piece, 0.16, 0.16, 0.4, Vector3(side * arm.x, arm.y - 0.2, 0.0), dark)
					Kit.ball(piece, 0.38, Vector3(side * arm.x, arm.y - 0.6, 0.0), own)
			Kit.box(piece, Vector3(4.2, 0.28, 0.4), Vector3(0.0, 1.35, 0.0), brass)
			Kit.box(piece, Vector3(3.3, 0.28, 0.4), Vector3(0.0, 0.3, 0.0), brass)
		"runner_overclock":
			# A stopwatch.
			Kit.rod(piece, Vector3(0.0, -0.4, -0.3), Vector3(0.0, -0.4, 0.3), 1.5, 1.5, cream)
			Kit.ring(piece, 1.55, 0.32, Vector3(0.0, -0.4, 0.0), own)
			Kit.tin(piece, 0.28, 0.28, 0.6, Vector3(0.0, 1.55, 0.0), brass)
			Kit.tin(piece, 0.55, 0.55, 0.4, Vector3(0.0, 1.95, 0.0), brass)
			for side: float in [-1.0, 1.0]:
				Kit.rod(piece, Vector3(side * 1.15, 0.9, 0.0), Vector3(side * 1.6, 1.4, 0.0), 0.24, 0.3, brass)
			for hand: Vector2 in [Vector2(0.0, 1.15), Vector2(0.75, 0.45)]:
				Kit.box(piece, Vector3(0.26, hand.length(), 0.8), Vector3(hand.x, hand.y, 0.0) * 0.5 + Vector3(0.0, -0.4, 0.0), dark, -atan2(hand.x, hand.y))
		"overpressure":
			# A round boiler that blows off steam.
			Kit.ball(piece, 1.4, Vector3(0.0, -0.75, 0.0), own)
			Kit.tin(piece, 1.62, 1.62, 0.34, Vector3(0.0, -0.75, 0.0), dark)
			Kit.tin(piece, 0.42, 0.42, 0.9, Vector3(0.0, 0.85, 0.0), brass)
			Kit.tin(piece, 0.6, 0.6, 0.22, Vector3(0.0, 1.2, 0.0), brass)
			for puff: Vector3 in [Vector3(0.0, 1.65, 0.45), Vector3(0.62, 1.95, 0.5), Vector3(-0.6, 2.05, 0.55)]:
				Kit.ball(piece, puff.z, Vector3(puff.x, puff.y, 0.0), cream)
		"fast_hands":
			# An open hand with a coin in it.
			Kit.box(piece, Vector3(1.75, 1.6, 0.7), Vector3(0.0, -0.6, 0.0), own)
			for i in 4:
				var lean := deg_to_rad(-19.0 + 12.6 * i)
				var out := Vector3(sin(lean), cos(lean), 0.0)
				var foot := Vector3(-0.66 + 0.44 * i, 0.1, 0.0)
				Kit.rod(piece, foot, foot + out * [1.5, 1.95, 1.85, 1.35][i], 0.24, 0.2, own)
			Kit.rod(piece, Vector3(0.6, -1.0, 0.0), Vector3(1.75, 0.0, 0.0), 0.32, 0.24, own)
			Kit.tin(piece, 0.95, 0.8, 0.75, Vector3(0.0, -1.7, 0.0), dark)
			Kit.rod(piece, Vector3(0.0, -0.55, -0.5), Vector3(0.0, -0.55, 0.5), 0.55, 0.55, brass)
		"rivet_seam":
			# A heart of plate, riveted down the middle.
			var heart := PackedVector2Array()
			for i in 28:
				var turn := TAU * i / 28.0
				heart.append(Vector2(16.0 * pow(sin(turn), 3.0), 13.0 * cos(turn) - 5.0 * cos(2.0 * turn) - 2.0 * cos(3.0 * turn) - cos(4.0 * turn) + 2.5) * 0.125)
			Kit.slab(piece, heart, 0.7, Vector3.ZERO, own)
			Kit.box(piece, Vector3(0.75, 2.5, 0.9), Vector3(0.0, -0.1, 0.0), brass)
			for i in 3:
				Kit.ball(piece, 0.27, Vector3(0.0, 0.8 * (i - 1) - 0.1, 0.0), cream, Vector3(1.0, 1.0, 2.2))
		"brace_frame":
			# A square frame with its cross.
			for side: float in [-1.0, 1.0]:
				Kit.box(piece, Vector3(0.55, 4.0, 0.7), Vector3(side * 1.72, 0.0, 0.0), brass)
				Kit.box(piece, Vector3(4.0, 0.55, 0.7), Vector3(0.0, side * 1.72, 0.0), brass)
				Kit.box(piece, Vector3(0.42, 4.5, 0.4), Vector3.ZERO, own, side * PI * 0.25)
			Kit.rod(piece, Vector3(0.0, 0.0, -0.4), Vector3(0.0, 0.0, 0.4), 0.6, 0.6, dark)
		"frost_barb":
			# A flake with a barb on every arm.
			for i in 6:
				var out := Vector3.UP.rotated(Vector3.BACK, TAU * i / 6.0)
				Kit.rod(piece, Vector3.ZERO, out * 2.1, 0.24, 0.17, own, 8)
				for side: float in [-1.0, 1.0]:
					Kit.rod(piece, out * 1.0, out * 1.0 + out.rotated(Vector3.BACK, side * PI * 0.3) * 0.85, 0.18, 0.1, own, 8)
			Kit.rod(piece, Vector3(0.0, 0.0, -0.35), Vector3(0.0, 0.0, 0.35), 0.5, 0.5, dark, 6)
		"hairline_fracture":
			# A plate broken in two: the light shows in the crack.
			var crack := [Vector2(0.75, 2.0), Vector2(-0.35, 0.85), Vector2(0.5, 0.2), Vector2(-0.6, -0.8), Vector2(0.0, -2.0)]
			for side: float in [-1.0, 1.0]:
				Kit.slab(piece, PackedVector2Array(crack + [Vector2(side * 1.8, -2.0), Vector2(side * 1.8, 2.0)]), 0.6, Vector3(side * 0.3, side * -0.12, 0.0), own, side * -0.07)
				for y: float in [-1.5, 1.5]:
					Kit.ball(piece, 0.24, Vector3(side * 1.65, y, 0.0), brass, Vector3(1.0, 1.0, 1.7))
		"pin_setter":
			# A skittle.
			var waist := [Vector2(-2.1, 0.58), Vector2(-1.5, 0.88), Vector2(-0.7, 0.98), Vector2(0.1, 0.72), Vector2(0.8, 0.42), Vector2(1.2, 0.42), Vector2(1.6, 0.55)]
			for i in waist.size() - 1:
				var low: Vector2 = waist[i]
				var high: Vector2 = waist[i + 1]
				Kit.tin(piece, high.y, low.y, high.x - low.x, Vector3(0.0, (low.x + high.x) * 0.5, 0.0), cream)
			Kit.ball(piece, 0.57, Vector3(0.0, 1.65, 0.0), cream)
			for y: float in [0.72, 1.12]:
				Kit.tin(piece, 0.5, 0.5, 0.22, Vector3(0.0, y, 0.0), own)
		"static_burr":
			# A burr: spikes all round.
			Kit.ball(piece, 0.95, Vector3.ZERO, dark)
			for i in BURR_SPIKES:
				var y := 1.0 - 2.0 * (i + 0.5) / BURR_SPIKES
				var turn := i * PI * (3.0 - sqrt(5.0))
				var out := Vector3(cos(turn) * sqrt(1.0 - y * y), y, sin(turn) * sqrt(1.0 - y * y))
				Kit.rod(piece, out * 0.8, out * 2.0, 0.3, 0.03, own, 8)
		"halo_rig":
			# A ball in a wide ring of shots.
			Kit.ball(piece, 1.05, Vector3.ZERO, brass)
			var tilt := Basis.from_euler(Vector3(0.45, 0.0, 0.35))
			Kit.ring(piece, 1.85, 0.2, Vector3.ZERO, own).basis = tilt
			for i in 8:
				var turn := TAU * i / 8.0
				Kit.ball(piece, 0.36, tilt * Vector3(cos(turn), 0.0, sin(turn)) * 1.85, cream)
		"patch_tether":
			# A spanner on a cord.
			var slant := Vector3(0.707, 0.707, 0.0)
			Kit.rod(piece, slant * -1.5, slant * 0.9, 0.34, 0.34, own)
			Kit.cord(piece, func(share: float) -> Vector3:
				var turn := PI * 0.25 + deg_to_rad(48.0 + 264.0 * share)
				return slant * 1.55 + Vector3(cos(turn), sin(turn), 0.0) * 0.72, 14, 0.34, own)
			Kit.ring(piece, 0.55, 0.28, slant * -1.8, own)
			Kit.cord(piece, func(share: float) -> Vector3:
				return slant * -1.8 + Vector3(2.9 * share, -0.35 * sin(share * TAU), 0.25 * sin(share * PI)), 14, 0.13, cream)
		"brass_drum":
			# A drum of rounds, seen from its open end.
			Kit.rod(piece, Vector3(0.0, 0.0, -0.55), Vector3(0.0, 0.0, 0.55), 1.95, 1.95, own, 28)
			for i in ROUNDS:
				var out := Vector3.UP.rotated(Vector3.BACK, TAU * i / ROUNDS) * 1.22
				Kit.rod(piece, out + Vector3(0.0, 0.0, -0.62), out + Vector3(0.0, 0.0, 0.62), 0.46, 0.46, dark)
				Kit.rod(piece, out + Vector3(0.0, 0.0, -0.7), out + Vector3(0.0, 0.0, 0.7), 0.24, 0.24, cream)
			Kit.rod(piece, Vector3(0.0, 0.0, -0.7), Vector3(0.0, 0.0, 0.7), 0.4, 0.4, dark, 6)
		"barrage_spring":
			# Three rounds that a spring pushes up.
			for i in 3:
				var at := Vector3(1.15 * (i - 1), 0.35 if i == 1 else -0.05, 0.0)
				Kit.tin(piece, 0.46, 0.46, 1.3, at, brass)
				Kit.tin(piece, 0.03, 0.46, 1.1, at + Vector3(0.0, 1.2, 0.0), own)
			Kit.box(piece, Vector3(3.6, 0.35, 1.2), Vector3(0.0, -0.7, 0.0), cream)
			_coil(piece, 0.8, -2.1, -0.85, 3.0, 0.17, dark)
		"glide_vane":
			# A bird of tin with its wings out.
			Kit.rod(piece, Vector3(0.0, -1.5, 0.0), Vector3(0.0, 1.0, 0.0), 0.2, 0.42, brass)
			Kit.rod(piece, Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.8, 0.0), 0.42, 0.05, brass)
			for side: float in [-1.0, 1.0]:
				Kit.rod(piece, Vector3(side * 0.1, 0.6, 0.0), Vector3(side * 2.4, -0.55, 0.0), 0.85, 0.12, own).scale.z = 0.25
				Kit.rod(piece, Vector3(0.0, -1.2, 0.0), Vector3(side * 0.95, -1.85, 0.0), 0.42, 0.08, own).scale.z = 0.3
		"echo_locator":
			# A call that goes out in rings.
			Kit.ball(piece, 0.5, Vector3(0.0, -1.6, 0.0), brass)
			for i in 3:
				var far := 1.15 + 0.95 * i
				Kit.cord(piece, func(share: float) -> Vector3:
					var turn := deg_to_rad(42.0 + 96.0 * share)
					return Vector3(cos(turn) * far, sin(turn) * far - 1.6, 0.0), 12, 0.27, own)
		"flywheel":
			# A heavy rim on six spokes.
			Kit.ring(piece, 1.65, 0.42, Vector3.ZERO, own)
			for i in 3:
				var out := Vector3.UP.rotated(Vector3.BACK, PI * i / 3.0) * 1.5
				Kit.rod(piece, -out, out, 0.2, 0.2, brass)
			Kit.rod(piece, Vector3(0.0, 0.0, -0.6), Vector3(0.0, 0.0, 0.6), 0.5, 0.5, dark)
		"beacon_lamp":
			# A lighthouse with its two beams.
			Kit.tin(piece, 0.42, 0.85, 3.0, Vector3(0.0, -0.75, 0.0), cream)
			for band: Vector2 in [Vector2(-1.55, 0.78), Vector2(-0.35, 0.6)]:
				Kit.tin(piece, band.y - 0.04, band.y + 0.06, 0.6, Vector3(0.0, band.x, 0.0), own)
			Kit.tin(piece, 0.8, 0.8, 0.2, Vector3(0.0, 0.8, 0.0), dark)
			Kit.tin(piece, 0.42, 0.42, 0.7, Vector3(0.0, 1.2, 0.0), brass)
			Kit.tin(piece, 0.05, 0.72, 0.65, Vector3(0.0, 1.85, 0.0), own)
			for side: float in [-1.0, 1.0]:
				Kit.rod(piece, Vector3(side * 0.4, 1.2, 0.0), Vector3(side * 2.1, 1.2, 0.0), 0.12, 0.6, cream)
		"domino_wire":
			# Three stones, the first already leaning on the next.
			for i in 3:
				var lean := [0.75, 0.42, 0.0][i] as float
				var up := Vector3(sin(lean), cos(lean), 0.0)
				var foot := Vector3([-2.3, -0.6, 1.3][i], -1.6, 0.0)
				Kit.box(piece, Vector3(0.5, 3.0, 1.0), foot + up * 1.5, own, -lean)
				Kit.box(piece, Vector3(0.56, 0.24, 1.06), foot + up * 1.5, dark, -lean)
			Kit.box(piece, Vector3(4.6, 0.3, 1.3), Vector3(-0.35, -1.75, 0.0), brass)
		"spring_shims":
			# A spring between two plates.
			for side: float in [-1.0, 1.0]:
				Kit.box(piece, Vector3(3.0, 0.4, 1.7), Vector3(0.0, side * 1.85, 0.0), brass)
			_coil(piece, 1.05, -1.7, 1.7, 3.5, 0.26, own)


static func _coil(piece: Node3D, wide: float, low: float, high: float, turns: float, thick: float, mat: Material) -> void:
	Kit.cord(piece, func(share: float) -> Vector3:
		return Vector3(cos(share * TAU * turns) * wide, lerpf(low, high, share), sin(share * TAU * turns) * wide), roundi(turns * 14.0), thick, mat)
