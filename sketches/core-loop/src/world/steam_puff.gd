extends MeshInstance3D

# One breath of steam or dust: it goes up, spreads and is gone. All of them share one mesh and one material, so a hit
# that lets one out makes nothing new to draw with.

const PuffShader := preload("res://src/world/steam_puff.gdshader")
const Erosion := preload("res://assets/textures/fx/nb3_fx_erosion_atlas.png")
const Palette := preload("res://src/core/palette.gd")

const LIFE_S := 0.7
const RISE_SPEED := 3.0
const CARDS := 7
const NO_GROUND := -1000.0
const GOLDEN := 0.618034

static var _cards: ArrayMesh
static var _soft: ShaderMaterial

var _age := 0.0


# size: about how far across it is when it goes. ground: the height it lies against.
func _init(size := 1.0, ground := NO_GROUND) -> void:
	if _cards == null:
		_cards = _card_mesh()
		_soft = ShaderMaterial.new()
		_soft.shader = PuffShader
		_soft.set_shader_parameter("erosion", Erosion)
		_soft.set_shader_parameter("tint", Palette.SAND)
	name = "SteamPuff"
	mesh = _cards
	material_override = _soft
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -1.2 * size, Vector3.ONE * 2.4 * size)
	set_instance_shader_parameter("size", size)
	set_instance_shader_parameter("ground", ground)
	set_instance_shader_parameter("age", 0.0)


static func reset_for_tests() -> void:
	_cards = null
	_soft = null


# False once it is gone.
func step(delta: float) -> bool:
	_age += delta
	position.y += delta * RISE_SPEED
	set_instance_shader_parameter("age", clampf(_age / LIFE_S, 0.0, 1.0))
	return _age < LIFE_S


static func _card_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in CARDS:
		var spot := Vector2(k * TAU * GOLDEN, float(k) / (CARDS - 1))
		for at: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			st.set_normal(Vector3.UP)
			st.set_uv(at + Vector2(0.5, 0.5))
			st.set_uv2(spot)
			st.add_vertex(Vector3(at.x, 0.0, at.y))
	return st.commit()
