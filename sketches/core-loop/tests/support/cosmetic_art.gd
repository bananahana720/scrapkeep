extends RefCounted

const Cosmetics := preload("res://src/core/cosmetics.gd")
const REGISTRY := "res://assets/registry.json"

static var _shipping := {}


static func reset_for_tests() -> void:
	_shipping = {}

const NEGATIVE_ROW := "companion_paint_night"
const NEGATIVES := ["trail_unregistered_probe", NEGATIVE_ROW]


static func shipping_ids() -> Dictionary:
	if _shipping.is_empty():
		var registry = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY))
		if registry is Dictionary:
			for entry in registry.get("assets", []):
				if entry is Dictionary and entry.has("id") and entry.get("ships", false) == true:
					_shipping[entry["id"]] = true
	return _shipping


static func accounted(id: String) -> bool:
	if Cosmetics.PENDING_ART.has(id):
		return true
	var row := Cosmetics.row(id)
	if row.get("slot", "") == "paint":
		return true
	return shipping_ids().has(String(row.get("asset", "-")))


static func unaccounted(ids: Array) -> Array:
	return ids.filter(func(id): return not accounted(String(id)))
