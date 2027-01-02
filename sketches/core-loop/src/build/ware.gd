extends RefCounted

# One thing on a rack's hook. It is of exactly one kind, and every `match` on that kind names all of them: the lint refuses a
# forgotten one (rule L82).

const Ware := preload("res://src/build/ware.gd")
const Parts := preload("res://src/build/parts.gd")

enum Kind { PART, REPAIR, POCKET, DEAR, GIFT }

# What a save and a log call each kind.
const WORDS: Dictionary[Kind, String] = {
	Kind.PART: "part", Kind.REPAIR: "repair", Kind.POCKET: "pocket", Kind.DEAR: "dear", Kind.GIFT: "gift",
}

var kind: Kind
var id: String
# The part this half of a hunted pair stands in for. Empty for all else.
var instead_of: String


func _init(its_kind: Kind, its_id := "", stands_in_for := "") -> void:
	kind = its_kind
	id = its_id
	instead_of = stands_in_for


func word() -> String:
	return WORDS[kind]


func to_doc() -> Dictionary:
	return {"kind": word(), "id": id, "instead_of": instead_of}


# Null for a row that no rack can hang.
static func from_doc(doc: Variant) -> Ware:
	if not doc is Dictionary:
		return null
	var row: Dictionary = doc
	var its_kind: Variant = WORDS.find_key(str(row.get("kind")))
	if its_kind == null or not row.get("id") is String:
		return null
	# An older save holds the whole row of the other part here.
	var other: Dictionary = row["instead_of"] if row.get("instead_of") is Dictionary else {"id": row.get("instead_of", "")}
	var ware := Ware.new(its_kind, row["id"], str(other.get("id")))
	if ware.instead_of != "" and not Parts.has(ware.instead_of):
		return null
	return ware if ware.kind in [Kind.REPAIR, Kind.POCKET] or ware.id == "cogs" or Parts.has(ware.id) else null
