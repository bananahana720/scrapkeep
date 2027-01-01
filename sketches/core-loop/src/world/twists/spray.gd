extends MultiMeshInstance3D
# What a blast throws into the air: loose lumps of water or rock, up and out and down again. Where each one is follows
# from the age alone, so it runs the same at any rate and costs nothing between the blasts.

const PIECES := 44
const UP_MPS := Vector2(7.0, 17.0)
const OUT_MPS := Vector2(0.4, 3.2)
const FALL := 22.0
const LIFE_S := 1.6
const SIZE_M := Vector2(0.16, 0.5)
# A step of the circle that never lines two pieces up.
const TURN := 2.39996


static func of(paint: Material, round_ones: bool) -> MultiMeshInstance3D:
	var view: MultiMeshInstance3D = load("res://src/world/twists/spray.gd").new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	if round_ones:
		var drop := SphereMesh.new()
		drop.radius = 0.5
		drop.height = 1.0
		drop.radial_segments = 8
		drop.rings = 4
		many.mesh = drop
	else:
		many.mesh = BoxMesh.new()
	many.instance_count = PIECES
	view.multimesh = many
	view.material_override = paint
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(Vector3(-6.0, -2.0, -6.0), Vector3(12.0, 12.0, 12.0))
	view.visible = false
	return view


func at_age(age: float) -> void:
	visible = age >= 0.0 and age < LIFE_S
	if not visible:
		return
	for i in PIECES:
		# The fast ones go straight up, the slow ones to the side: a jet with a skirt.
		var share := (i + 0.5) / PIECES
		var out := lerpf(OUT_MPS.y, OUT_MPS.x, share) * age
		var up := lerpf(UP_MPS.x, UP_MPS.y, share) * age - 0.5 * FALL * age * age
		var turn := TURN * i
		var size := lerpf(SIZE_M.x, SIZE_M.y, fposmod(share * 7.3, 1.0)) * (1.0 - 0.4 * age / LIFE_S)
		if up < -0.5:
			size = 0.0
		var spin := Basis(Vector3(cos(turn), 0.4, sin(turn)).normalized(), turn + age * 5.0)
		multimesh.set_instance_transform(i, Transform3D(spin.scaled(Vector3.ONE * size), Vector3(cos(turn) * out, up, sin(turn) * out)))
