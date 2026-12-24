extends RefCounted

# Local centre above ground and box size or cylinder (radius, height), in metres. Keep the fighting radius and
# primary capsule independent of the low parts that the rolling ball can catch.
# A leader scales about its feet. Keep the undersides in reach of a rolling
# ball even when the rest of the tool rises above it, and off the ground: the capsule carries the machine. A long box at
# the ground rests on its two ends in a hollow and holds the wheels off it.
const PARTS := {
	"miniboss": [
		[Vector3(-2.45, 0.78, -0.25), Vector3(1.12, 1.35, 1.48)],
		[Vector3(2.45, 0.78, -0.25), Vector3(1.12, 1.35, 1.48)],
	],
	# Catch the suspended disc on +Z and the rear cart body on -Z.
	"mag_trapper": [
		[Vector3(0, 1.29, 1.94), Vector3(2.64, 0.58, 2.64)],
		[Vector3(0, 1.02, -0.64), Vector3(2.08, 1.57, 2.14)],
	],
	# Hull only; thin overhanging davit and harpoon stay free.
	"hooker": [[Vector3(0.05, 1.15, -0.27), Vector3(2.24, 1.70, 2.81)]],
	# Hull only; the tilted flap box is mounted and toggled by ramp_flipper via MachineBody.lend.
	"ramp_flipper": [[Vector3(0, 0.785, -0.41), Vector3(2.38, 0.97, 3.14)]],
	# Stand only; the three hanging lamps stay free.
	"lamp_swarm": [[Vector3(0, 1.12, -0.24), Vector3(2.10, 1.65, 1.85)]],
	"netcaster": [[Vector3(0, 1.55, -0.24), Vector3(2.72, 0.64, 0.54)]],
	"plated_brute": [
		[Vector3(0, 1.15, 0.28), Vector3(3.13, 1.85, 1.75)],
		[Vector3(0, 1.03, 1.25), Vector3(1.8, 1.59, 0.48)],
	],
	"jolt_layer": [[Vector3(0, 1.53, -0.86), Vector3(0.38, 0.6, 0.44)]],
	# The tracks, the hull that hangs out over both of their ends, and its bow. The cab stays free: a box that high on ground
	# that slopes catches under roofs the machine has to pass. The hull reaches a little lower than it is drawn: at a
	# leader's size it would begin over the middle of the ball, press it down and make it leap. Swinging boom and floats
	# are tracked/popped separately.
	"boom_tender": [
		[Vector3(0, 0.74, 0.02), Vector3(2.36, 0.88, 2.44)],
		[Vector3(0, 0.995, 0.11), Vector3(1.92, 0.89, 3.02)],
		[Vector3(0, 1.13, -1.52), Vector3(1.92, 0.37, 0.24)],
	],
	"linker": [
		[Vector3(-0.8, 1.55, 0), Vector3(0.6, 0.44, 0.28)],
		[Vector3(1.73, 1.42, 0.41), Vector3(1.81, 0.48, 0.52)],
	],
	# Hull + hub plus three tapering boxes inside the auger cone so the full drill bit is solid at ball height.
	"drill_crew": [
		[Vector3(0, 1.15, 0.31), Vector3(2.32, 1.70, 3.34)],
		[Vector3(0, 1.02, 2.44), Vector3(0.42, 0.42, 0.92)],
		[Vector3(0, 1.02, 3.40), Vector3(0.24, 0.24, 1.00)],
		[Vector3(0, 1.02, 4.08), Vector3(0.14, 0.14, 0.35)],
	],
	# Hull + skids; overhead crib sits above rolling height and posts stay inside.
	"prop_crew": [[Vector3(0, 0.98, 0.01), Vector3(2.46, 1.36, 2.18)]],
	"pit_jaw": [
		[Vector3(0, 0.38, 0.24), Vector2(1.83, 0.66)],
		[Vector3(0, 0.51, -2.94), Vector3(0.95, 0.83, 1.47)],
	],
	# The deck, the winch, the crewman at the front, and the anchor that hangs out over the back.
	"anchor_crew": [
		[Vector3(0, 0.31, -0.06), Vector3(1.76, 0.15, 2.56)],
		[Vector3(0, 0.98, 0.24), Vector3(1.98, 1.18, 1.34)],
		[Vector3(0, 1.24, -1.11), Vector3(0.75, 1.09, 0.79)],
		[Vector3(0, 1.64, 1.49), Vector3(2.03, 0.47, 0.30)],
	],
	# The cart, its narrow front, the two wheels, and the small wheel out in front.
	"line_cutter": [
		[Vector3(0, 0.85, 0.06), Vector3(1.70, 0.80, 1.12)],
		[Vector3(0, 0.85, -0.825), Vector3(0.90, 0.80, 0.65)],
		[Vector3(0, 0.40, 0.25), Vector3(2.10, 0.40, 0.90)],
		[Vector3(0, 0.30, -1.38), Vector3(0.12, 0.30, 0.44)],
	],
	# The sled, the stone on it, and the winch at the front.
	"ballast_heavy": [
		[Vector3(0, 0.33, 0), Vector3(3.14, 0.15, 2.69)],
		[Vector3(0, 0.94, 0.83), Vector3(1.81, 1.07, 1.16)],
		[Vector3(0, 1.30, -1.04), Vector3(0.82, 1.34, 1.30)],
	],
	# The bed, the roll on it, and the motor at the front.
	"gap_net": [
		[Vector3(0.08, 0.37, 0.09), Vector3(2.94, 0.15, 1.56)],
		[Vector3(0.09, 0.86, 0.53), Vector3(2.73, 0.73, 1.05)],
		[Vector3(-0.71, 1.33, -0.58), Vector3(0.47, 1.24, 0.73)],
	],
	"splitter": [[Vector3(0, 1.17, -1.2), Vector3(0.91, 0.91, 0.55)]],
	"splitter_pod": [[Vector3(0, 0.98, 0.07), Vector2(1.02, 0.89)]],
	"rogue_crane": [[Vector3(0, 0.35, 0), Vector3(3.8, 0.57, 3.8)]],
	"rogue_skip": [
		[Vector3(0, 0.78, -1.85), Vector3(3.64, 1.31, 1.03)],
		[Vector3(0, 0.82, 2.06), Vector3(4.22, 1.43, 1.15)],
	],
	"rogue_tender": [
		[Vector3(0, 0.57, 0), Vector3(3.5, 0.98, 3.32)],
		[Vector3(0, 2.62, -4.32), Vector3(0.49, 0.49, 5.04)],
	],
}


static func attach(body: CharacterBody3D, kind: String, height: float, factor := 1.0) -> Array[int]:
	var owners: Array[int] = []
	if PARTS.has(kind):
		for part in PARTS[kind]:
			var at: Vector3 = part[0] * factor - Vector3.UP * height
			if part[1] is Vector2:
				var drum := CylinderShape3D.new()
				drum.radius = part[1].x * factor
				drum.height = part[1].y * factor
				owners.append(mount(body, at, drum))
			else:
				owners.append(box(body, at, part[1] * factor))
	return owners


static func box(body: CharacterBody3D, at: Vector3, size: Vector3) -> int:
	var shape := BoxShape3D.new()
	shape.size = size
	return mount(body, at, shape)


static func mount(body: CharacterBody3D, at: Vector3, shape: Shape3D) -> int:
	var id := body.create_shape_owner(body)
	body.shape_owner_add_shape(id, shape)
	body.shape_owner_set_transform(id, Transform3D(Basis.IDENTITY, at))
	return id
