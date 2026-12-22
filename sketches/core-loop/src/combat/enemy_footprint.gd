extends RefCounted

# Local centre above ground and box size or cylinder (radius, height), in metres. Keep the fighting radius and
# primary capsule independent of the low parts that the rolling ball can catch.
# A leader scales about its feet. Keep the undersides in reach of a rolling
# ball even when the rest of the tool rises above it.
const PARTS := {
	"miniboss": [
		[Vector3(-2.45, 0.78, -0.25), Vector3(1.12, 1.35, 1.48)],
		[Vector3(2.45, 0.78, -0.25), Vector3(1.12, 1.35, 1.48)],
	],
	# Catch the suspended disc, leaving the wheels to carry the cart up slopes.
	"mag_trapper": [[Vector3(0, 1.26, -1.94), Vector3(2.76, 0.96, 2.12)]],
	"hooker": [[Vector3(0.94, 1.30, 0), Vector3(0.48, 0.85, 0.44)]],
	"netcaster": [[Vector3(0, 1.55, -0.24), Vector3(2.72, 0.64, 0.54)]],
	"plated_brute": [
		[Vector3(0, 1.15, 0.28), Vector3(3.13, 1.85, 1.75)],
		[Vector3(0, 1.03, 1.25), Vector3(1.8, 1.59, 0.48)],
	],
	"jolt_layer": [[Vector3(0, 1.53, -0.86), Vector3(0.38, 0.6, 0.44)]],
	"boom_tender": [[Vector3(0, 0.76, 0), Vector3(2.27, 1.28, 3.02)]],
	"linker": [
		[Vector3(-0.8, 1.55, 0), Vector3(0.6, 0.44, 0.28)],
		[Vector3(1.73, 1.42, 0.41), Vector3(1.81, 0.48, 0.52)],
	],
	"drill_crew": [
		[Vector3(0, 1.35, 0.22), Vector3(2.22, 1.22, 2.56)],
		[Vector3(0, 0.94, 1.72), Vector3(0.8, 0.95, 0.80)],
		[Vector3(0, 1.56, 2.29), Vector3(0.63, 0.63, 2.24)],
	],
	"prop_crew": [
		[Vector3(0, 0.66, 0.41), Vector3(1.66, 1.08, 0.84)],
		[Vector3(-2.22, 1.59, -2.94), Vector3(0.52, 3.0, 0.52)],
		[Vector3(2.22, 1.59, -2.94), Vector3(0.52, 3.0, 0.52)],
	],
	"pit_jaw": [
		[Vector3(0, 0.38, 0.24), Vector2(1.83, 0.66)],
		[Vector3(0, 0.51, -2.94), Vector3(0.95, 0.83, 1.47)],
	],
	"anchor_crew": [
		[Vector3(0, 0.85, 0), Vector2(1.07, 1.05)],
		[Vector3(0, 1.37, -1.08), Vector3(0.81, 0.85, 0.77)],
	],
	"ballast_heavy": [[Vector3(0, 0.84, 0.115), Vector3(3.22, 1.28, 2.62)]],
	"gap_net": [[Vector3(-0.20, 1.13, 0.24), Vector3(3.0, 1.29, 1.68)]],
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
				owners.append(_mount(body, at, drum))
			else:
				owners.append(box(body, at, part[1] * factor))
	return owners


static func box(body: CharacterBody3D, at: Vector3, size: Vector3) -> int:
	var shape := BoxShape3D.new()
	shape.size = size
	return _mount(body, at, shape)


static func _mount(body: CharacterBody3D, at: Vector3, shape: Shape3D) -> int:
	var id := body.create_shape_owner(body)
	body.shape_owner_add_shape(id, shape)
	body.shape_owner_set_transform(id, Transform3D(Basis.IDENTITY, at))
	return id
