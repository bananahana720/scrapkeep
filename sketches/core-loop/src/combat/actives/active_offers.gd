extends RefCounted

const ItemGen := preload("res://src/build/item_gen.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const TorchShow := preload("res://src/combat/actives/torch_show.gd")

const PREFIX := "active:"
const SHARE := {"gate": 0.3, "vault": 0.25, "shop": 0.35}
const ICON := "cat_damage"
# The thing itself, as it hangs for show. The ball carries only the nozzle of the torch, so that one is made whole for it.
const SHAPES := {
	"scrap_rocket": "act_scrap_rocket_pod", "silo_battery": "act_silo_battery_missile", "cutting_torch": "",
	"lift_pulse": "act_lift_pulse_coil", "quake_knock": "act_quake_knock_hammer", "glass_lance": "act_glass_lance_spear",
	"slag_mortar": "act_slag_mortar_pod", "magnet_sling": "act_magnet_sling_pod",
}


static func is_offer(id: String) -> bool:
	return id.begins_with(PREFIX)


static func active_of(id: String) -> String:
	return id.substr(PREFIX.length()) if is_offer(id) else ""


static func offer_id(active_id: String) -> String:
	return PREFIX + active_id


static func shape_of(active_id: String) -> Mesh:
	if active_id == "cutting_torch":
		return TorchShow.mesh()
	var model := (load("res://assets/models/actives/%s.glb" % SHAPES[active_id]) as PackedScene).instantiate()
	var mesh := (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	model.free()
	return mesh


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
