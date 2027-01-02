extends VisualInstance3D

# Casts a machine's shadow in place of its skin, from a shape of its own (tools/machine_shadow_bake.gd). The skin is cut
# into hundreds of hard-edged pieces, so its steps of detail cannot join across an edge and stay heavy. A shadow needs no
# edges, paint or glass: there the points are joined first, and the steps come out about twice as true for the same triangles.
# It is no GeometryInstance3D on purpose: whoever gathers a machine's drawn parts, to hide, paint or break them, must not
# find a second body.

# How much sooner than for anything that is seen the engine takes the next step.
const SOONER := 0.1
const LINK := "casts_for_it"

# Keeps the shape alive: the engine holds no more than its number.
var _mesh: Mesh


static func stand_in(skin: MeshInstance3D, mesh: Mesh) -> void:
	var body := new()
	body.name = "MachineShadow"
	body._mesh = mesh
	body.set_base(mesh.get_rid())
	RenderingServer.instance_geometry_set_cast_shadows_setting(body.get_instance(), RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	RenderingServer.instance_geometry_set_lod_bias(body.get_instance(), SOONER)
	skin.add_child(body)
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin.set_meta("no_shadow", true)
	skin.set_meta(LINK, body)


# The skin has found its bones by now: it enters the tree before its children.
func _enter_tree() -> void:
	var bones := (get_parent() as MeshInstance3D).get_skin_reference()
	if bones != null:
		RenderingServer.instance_attach_skeleton(get_instance(), bones.get_skeleton())


# Whoever turns a part's shadow on or off calls this. True when something else casts for the part.
static func turn(part: GeometryInstance3D, on: bool) -> bool:
	var body := of(part)
	if body != null:
		body.visible = on
	return body != null


static func of(part: Node) -> VisualInstance3D:
	var body: Variant = part.get_meta(LINK) if part.has_meta(LINK) else null
	return body if is_instance_valid(body) else null


# Whether a drawn part has a shadow, its own or one cast for it.
static func shades(part: GeometryInstance3D) -> bool:
	var body := of(part)
	return part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or body != null and body.visible
