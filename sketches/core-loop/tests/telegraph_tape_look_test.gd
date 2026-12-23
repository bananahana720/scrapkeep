extends SceneTree

const T := preload("res://tests/support/t.gd")
const Palette := preload("res://src/core/palette.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")

# The telegraph row's tape look (UI findings UF-02 and UF-03; Andrew, 13 Nov 2026: keep the
# colours, add shapes). Danger red and the player's own amber read as one colour under red-green
# colour blindness, so a hostile floor must differ from the player's own by shape. Tape is the
# clear look with the hostile stripes back as a faint band of the same red.
# A floor mark is now the ground light's (combat/ground_light.gd), which no look changes: it bars
# a hostile fill and dashes the edge of the player's own. The looks still paint what the mesh
# painter draws, and are read off a bare painter here.
#   - tape is a soft look and a haze look: everything clear changed stays changed;
#   - a hostile ring's fill layers draw the stripe pattern; the player's own amber ring and a
#     harmless bone ring draw none;
#   - the band is the same red, darker, never charcoal: lighter than classic's bar, and narrower;
#   - clear, edges and haze still draw no stripes, and classic still draws its own;
#   - planted: a pattern whose band is as light as the rest carries no shape, and the judge
#     fails it.
#   - the shipping default is lamp, and on the ground the hostile and the owned ring differ by
#     shape.

var _t := T.new("telegraph_tape_look_test")


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0


func _initialize() -> void:
	_run.call_deferred()


# Which of a ring's painter layers that hold any geometry draw with the stripe pattern.
func _striped_layers(world: Node3D, tone: Color) -> Array:
	var ring: Node3D = Telegraph.ring(world, Flat.new(), Threat.Type.INSTANT, Vector3.ZERO, 3.0, 3.5, tone)
	var zone: Dictionary = ring.descriptor()
	ring.free()
	var painter := Threat.Painter.new()
	painter.flat_ground = true
	world.add_child(painter)
	# Unbatched, so every layer is a node of this painter's own to read.
	Threat.Painter.batching_enabled = false
	# As a mark in the air paints an instant ring (telegraph.gd).
	painter.driven = true
	painter.paint(Threat.marks(zone, false) + Threat.driven_marks(zone), Threat.ALL_BUILD_LAYERS)
	Threat.Painter.batching_enabled = true
	var out := []
	for layer in painter._layers:
		var view: MeshInstance3D = painter._layers[layer]
		if view.mesh == null or view.mesh.get_surface_count() == 0:
			continue
		var mat = view.material_override
		if (mat is ShaderMaterial and mat.shader.code.contains("#define STRIPES")) or (mat is StandardMaterial3D and mat.albedo_texture != null):
			out.append(layer)
	painter.free()
	out.sort()
	return out


# The pattern's lightest and darkest value and the dark band's share of a period.
static func _pattern(texture: Texture2D) -> Dictionary:
	var image := texture.get_image()
	var light := 0.0
	var dark := 1.0
	var dark_px := 0
	for x in image.get_width():
		var v := image.get_pixel(x, 0).get_luminance()
		light = maxf(light, v)
		dark = minf(dark, v)
	for x in image.get_width():
		if image.get_pixel(x, 0).get_luminance() < (light + dark) * 0.5:
			dark_px += 1
	return {"light": light, "dark": dark, "share": float(dark_px) / image.get_width()}


# A pattern carries a shape when its band is clearly darker than the rest, and stays faint when
# the band keeps at least half the light and less than half the ground.
static func _faint_but_there(p: Dictionary) -> bool:
	return p["dark"] <= p["light"] * 0.75 and p["dark"] >= p["light"] * 0.5 and p["share"] > 0.2 and p["share"] < 0.5


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	Threat.set_look("tape")
	_t.check("tape is a soft look and a haze look", Threat.soft() and Threat.haze() and Threat.striped())
	var hostile := _striped_layers(world, Palette.HAZARD)
	_t.check("a hostile ring's fills draw the stripe pattern", "stripe" in hostile and "stripe_motion" in hostile, str(hostile))
	_t.eq("the player's own amber ring draws no stripes", _striped_layers(world, Palette.AMBER), [])
	_t.eq("a harmless bone ring draws no stripes", _striped_layers(world, Palette.SAND), [])
	var tape := _pattern(Threat.Painter.stripe_texture())
	_t.check("tape's band is the same red, darker, and narrow", _faint_but_there(tape), str(tape))
	for name in ["haze", "clear", "edges"]:
		Threat.set_look(name)
		_t.eq("%s draws no stripes on a hostile ring" % name, _striped_layers(world, Palette.HAZARD), [])
	Threat.set_look("classic")
	_t.check("classic still stripes a hostile ring", "stripe" in _striped_layers(world, Palette.HAZARD))
	var classic := _pattern(Threat.Painter.stripe_texture())
	_t.check("classic's bar is darker and wider than tape's", classic["dark"] < tape["dark"] and classic["share"] > tape["share"], "%s against %s" % [classic, tape])
	_t.check("planted: a band as light as the rest carries no shape", not _faint_but_there({"light": 1.0, "dark": 1.0, "share": 0.35}))
	_t.check("planted: classic's charcoal bar is not faint", not _faint_but_there(classic))
	Threat.reset_for_tests()
	_t.check("with no look set, the shipping default is lamp", Threat.look() == "lamp", Threat.look())
	var kinds := [Palette.HAZARD, Palette.AMBER, Palette.SAND].map(func(tone: Color) -> int:
		var ring: Node3D = Telegraph.ring(world, Flat.new(), Threat.Type.INSTANT, Vector3.ZERO, 3.0, 3.5, tone)
		ring.set_progress(0.5)
		var kind := int((ring.light().get_instance_shader_parameter("fill") as Vector4).y)
		ring.free()
		return kind)
	_t.eq("on the ground: a barred hostile fill, dashed edges for the player's own and a bone ring",
		kinds, [GroundLight.AREA, GroundLight.DASHED, GroundLight.DASHED])
	quit(_t.verdict())
