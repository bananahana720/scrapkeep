extends RefCounted

const ItemGen := preload("res://src/build/item_gen.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const Palette := preload("res://src/core/palette.gd")
const CuttingTorch := preload("res://src/combat/actives/cutting_torch.gd")

const PREFIX := "active:"
const SHARE := {"gate": 0.3, "vault": 0.25, "shop": 0.35}
const ICON := "cat_damage"
# The thing itself, as it hangs for show.
const SHAPES := {
	"scrap_rocket": "act_scrap_rocket_pod", "silo_battery": "act_silo_battery_missile", "cutting_torch": "act_cutting_torch_nozzle",
	"lift_pulse": "act_lift_pulse_coil", "quake_knock": "act_quake_knock_hammer", "glass_lance": "act_glass_lance_spear",
	"slag_mortar": "act_slag_mortar_pod", "magnet_sling": "act_magnet_sling_pod",
}
# The mouth of the torch on its model. The flame is a hot bulb there, and tongues out of it: how far up, how long.
const MUZZLE := Vector3(0.0, 0.337, -0.77)
const FLAME_BULB_M := 0.19
const FLAME_TONGUES: Array[Vector2] = [Vector2(0.0, 0.75), Vector2(0.24, 0.52), Vector2(-0.24, 0.52)]
const FLAME_SIDES := 8
const FLAME_HOT := Color("eafffb")

static var _lit_torch: ArrayMesh


static func reset_for_tests() -> void:
	_lit_torch = null


static func is_offer(id: String) -> bool:
	return id.begins_with(PREFIX)


static func active_of(id: String) -> String:
	return id.substr(PREFIX.length()) if is_offer(id) else ""


static func offer_id(active_id: String) -> String:
	return PREFIX + active_id


static func shape_of(active_id: String) -> Mesh:
	var model := (load("res://assets/models/actives/%s.glb" % SHAPES[active_id]) as PackedScene).instantiate()
	var mesh := (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	model.free()
	return _burning(mesh) if active_id == "cutting_torch" else mesh


# Cold, the torch could be any pump. So it hangs lit, in the color of the flame that it cuts with.
static func _burning(torch: Mesh) -> Mesh:
	if _lit_torch != null:
		return _lit_torch
	var lit := ArrayMesh.new()
	lit.resource_name = torch.resource_name
	for i in torch.get_surface_count():
		lit.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, torch.surface_get_arrays(i))
		lit.surface_set_material(i, torch.surface_get_material(i))
	var mouth := MUZZLE + Vector3.FORWARD * FLAME_BULB_M
	lit = _cone(lit, mouth, MUZZLE, FLAME_BULB_M, FLAME_HOT)
	for tongue in FLAME_TONGUES:
		lit = _cone(lit, mouth + Vector3.UP * tongue.x * 0.4, mouth + Vector3(0.0, tongue.x, -tongue.y), FLAME_BULB_M * (1.0 - absf(tongue.x)), CuttingTorch.COLOR)
	_lit_torch = lit
	return lit


static func _cone(onto: ArrayMesh, foot: Vector3, tip: Vector3, wide: float, color: Color) -> ArrayMesh:
	var part := SurfaceTool.new()
	part.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in FLAME_SIDES:
		var a := Vector3(cos(TAU * side / FLAME_SIDES), sin(TAU * side / FLAME_SIDES), 0.0) * wide
		var b := Vector3(cos(TAU * (side + 1) / FLAME_SIDES), sin(TAU * (side + 1) / FLAME_SIDES), 0.0) * wide
		# From the tip it turns the other way where the tip lies behind the foot.
		for corner: Vector3 in ([foot + a, tip, foot + b] if tip.z > foot.z else [foot + b, tip, foot + a]):
			part.add_vertex(corner)
	part.generate_normals()
	var made := part.commit(onto)
	made.surface_set_material(made.get_surface_count() - 1, Palette.unshaded(color))
	return made


static func pool(rows: Dictionary, rarities: Array, held: Array) -> Array:
	rarities = ItemGen.resolve_rarities(rarities)
	var out: Array = []
	for id in rows:
		if not id in held and ItemGen.resolve_rarity(String(rows[id]["rarity"])) in rarities:
			out.append(id)
	return out


static func roll(rng: RandomNumberGenerator, source: String, rows: Dictionary, rarities: Array, held: Array) -> String:
	var ids := pool(rows, rarities, held)
	if ids.is_empty() or rng.randf() >= float(SHARE.get(source, 0.0)):
		return ""
	return offer_id(ids[rng.randi_range(0, ids.size() - 1)])


static func rarity_of(row: Dictionary) -> String:
	var id := ItemGen.resolve_rarity(String(row.get("rarity", "rare")))
	return id if id != "" else "rare"


static func maker_name(row: Dictionary) -> String:
	return String(row.get("maker", "")).capitalize()


static func mark(row: Dictionary) -> String:
	return "* active, %s *" % maker_name(row)


static func gate_record(id: String, row: Dictionary) -> Dictionary:
	return {
		"part_id": id, "active": active_of(id), "maker": String(row.get("maker", "")),
		"name": row.get("name", ""), "headline": "%s: %s" % [row.get("name", ""), row.get("verb", "")],
		"verb": row.get("verb", ""), "punch": 0.0, "text": row.get("text", ""),
		"rarity": rarity_of(row), "hotwired": false, "tier": int(ItemGen.RARITY[rarity_of(row)]["tier"]),
		"synergy": "", "mark": mark(row), "family": "active", "icon": ICON, "trigger_icon": "", "element_icon": "",
	}


static func price(row: Dictionary, stage: int) -> int:
	return Fabricators.off_shelf_price(int(ItemGen.RARITY[rarity_of(row)]["tier"]), stage)
