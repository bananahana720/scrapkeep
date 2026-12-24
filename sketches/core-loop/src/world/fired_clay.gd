extends RefCounted
# The scanned brick that everything fired is made of: kilns, clay boxes, hearths.

const ALBEDO := preload("res://assets/textures/pbr/w1_brick_albedo.png")
const NORMAL := preload("res://assets/textures/pbr/w1_brick_normal.png")
const ROUGHNESS := preload("res://assets/textures/pbr/w1_brick_roughness.png")
const PER_METRE := 0.4


static func surface(tint: Color, moves := false) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_color = tint
	look.albedo_texture = ALBEDO
	look.normal_enabled = true
	look.normal_texture = NORMAL
	look.roughness_texture = ROUGHNESS
	look.uv1_triplanar = true
	# The grain of a thing that moves travels with it.
	look.uv1_world_triplanar = not moves
	look.uv1_scale = Vector3.ONE * PER_METRE
	return look
