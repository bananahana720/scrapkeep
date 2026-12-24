extends RefCounted
## The rock faces a player can blast in a park, one row each. They lie beside the layout and not in it: the
## slope under a face is part of the layout, but its siren and its block shape no ground, so moving them
## makes no baked map stale.

const PATH := "res://src/world/park/blasts/%s.json"
const SCHEMA := "scrapkeep-blasts/1"
## "at" is the middle of a face's back edge, "size" how deep, high and wide it is.
## Each field and how many numbers it holds, 0 for a word. "ground" is what the top is painted with, a finish
## of park_terrain.gd.
const FIELDS := {"id": 0, "at": 2, "yaw_deg": 1, "size": 3, "post": 2, "siren_s": 1, "ground": 0}


static func of(map_id: String) -> Array:
	var path := PATH % map_id
	return read(path).get("blast_rows", []) if FileAccess.file_exists(path) else []


static func read(path: String) -> Dictionary:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


## What is wrong with a file of rows for `map_id`, in words. Empty when it can be built.
static func faults(data: Dictionary, map_id: String) -> Array[String]:
	var out: Array[String] = []
	for key in data:
		if not key in ["schema", "map", "blast_rows"]:
			out.append("%s is no part of the file" % key)
	if data.get("schema") != SCHEMA or data.get("map") != map_id:
		out.append("the file is not marked as %s for %s" % [SCHEMA, map_id])
	var rows = data.get("blast_rows")
	if not rows is Array or rows.is_empty():
		return out + (["the file has no rows"] as Array[String])
	var ids := []
	for row in rows:
		if not row is Dictionary:
			out.append("a row is not an object")
			continue
		var name := str(row.get("id", "?"))
		if name in ids:
			out.append("%s stands twice" % name)
		ids.append(name)
		for key in row:
			if not FIELDS.has(key):
				out.append("%s has a field %s that nothing reads" % [name, key])
		for key: String in FIELDS:
			if not _fits(row.get(key), FIELDS[key]):
				out.append("%s has no proper %s" % [name, key])
	return out


static func _fits(value: Variant, many: int) -> bool:
	if many == 0:
		return value is String and value != ""
	if many == 1:
		return value is float and is_finite(value)
	return value is Array and value.size() == many and value.all(func(part: Variant) -> bool: return part is float)
