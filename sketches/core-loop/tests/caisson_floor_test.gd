extends SceneTree

# The floor that rises after the Lamp Warden's fall (src/combat/caisson_deck.gd) draws with materials the park warms.
# (a) both of its materials are on the park's warm list by name.
# (b) every surface of every wedge wears one of them, and differs from it in numbers and picture only.
# PLANT --plant-own-shader -> (b) one wedge asks for a shader of its own

const T := preload("res://tests/support/t.gd")
const Deck := preload("res://src/combat/caisson_deck.gd")
const ParkAssets := preload("res://src/presentation/park_assets.gd")
# A material that differs from another only in these is drawn with the same shader.
const NUMBERS := ["albedo_color", "albedo_texture", "metallic", "roughness", "uv1_offset", "uv1_scale"]

var _t := T.new("caisson_floor_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Deck.reset_for_tests()
	var listed := ParkAssets.paths("park_sinkhole")
	for paint: Material in [Deck.WOOD, Deck.IRON]:
		_t.check("(a) %s is on the warm list" % paint.resource_path.get_file(), paint.resource_path in listed)
	var deck := Deck.new()
	root.add_child(deck)
	deck.build(Vector3.ZERO, 40.0)
	var wedges := deck.find_children("FloorWedge", "MeshInstance3D", true, false)
	_t.eq("both floors stand", wedges.size(), 32)
	if T.plant_active("--plant-own-shader"):
		var own := wedges[0].get_active_material(0).duplicate() as StandardMaterial3D
		own.rim_enabled = true
		wedges[0].set_surface_override_material(0, own)
	var cold := {}
	var worn := 0
	for wedge: MeshInstance3D in wedges:
		for i in wedge.mesh.get_surface_count():
			var paint := wedge.get_active_material(i) as BaseMaterial3D
			var other := [Deck.WOOD, Deck.IRON].map(func(warm: BaseMaterial3D) -> Array: return _differs(paint, warm))
			worn += 1
			if not [] in other:
				cold["%s %s" % [wedge.mesh.surface_get_material(i).resource_name, other]] = true
	_t.check("(b) every surface is drawn with a warmed shader", worn >= 32 and cold.is_empty(), "%d surfaces, %s" % [worn, cold.keys()])
	deck.free()
	Deck.reset_for_tests()
	quit(_t.verdict())


static func _differs(paint: BaseMaterial3D, warm: BaseMaterial3D) -> Array:
	var out := []
	for row: Dictionary in warm.get_property_list():
		if row.usage & PROPERTY_USAGE_STORAGE and not row.name.begins_with("resource_") and row.name not in NUMBERS \
				and row.name != "script" and paint.get(row.name) != warm.get(row.name):
			out.append(row.name)
	return out
