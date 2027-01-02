extends RefCounted

const Palette := preload("res://src/core/palette.gd")

const TIER_WEIGHTS := {"common": 87.0, "rare": 10.0, "relic": 3.0, "evolved": 0.0}
const RARITY := {
	"common": {"color": Palette.ARC, "weight": TIER_WEIGHTS["common"], "stamp": "FIELD KIT", "rung": 0, "tier": 1, "affix": 1.12},
	"rare": {"color": Palette.COBALT, "weight": TIER_WEIGHTS["rare"], "stamp": "FLEET GRADE", "rung": 1, "tier": 3, "affix": 1.5},
	"relic": {"color": Palette.AMBER, "weight": TIER_WEIGHTS["relic"], "stamp": "RELIC", "rung": 2, "tier": 3, "affix": 2.0},
	"evolved": {"color": Palette.ANCIENT, "weight": TIER_WEIGHTS["evolved"], "stamp": "EVOLVED", "rung": 3, "tier": 3, "affix": 2.0},
}
const RARITIES := ["common", "rare", "relic", "evolved"]
const RARITY_ALIASES := {"uncommon": "common", "rare_plus": "relic", "evolution": "evolved"}
const LEGACY_TIER := {"uncommon": 2}
const MAX_WORDS := 8

const BASES := {
	"weapon": {"icon": "damage", "family": "weapon", "tag": "kinetic"},
	"pattern": {"icon": "transform", "family": "pattern", "tag": "spiral"},
	"mobility": {"icon": "mobility", "family": "mobility", "tag": "speed"},
	"defense": {"icon": "defense", "family": "stat", "tag": "mass"},
	"utility": {"icon": "utility", "family": "stat", "tag": "anchor"},
	"charge": {"icon": "charge", "family": "class", "tag": "arc"},
}
# Compat shims kept for non-owned UI/presentation callers while generated recipes remain retired.
const TRIGGER_WHEN := {}


static func is_generated(_part_id: String) -> bool:
	return false


static func parse(_part_id: String) -> Dictionary:
	return {}


static func resolve_rarity(rarity: String) -> String:
	var id: String = RARITY_ALIASES.get(rarity, rarity)
	return id if RARITY.has(id) else ""


static func resolve_rarities(rarities: Array) -> Array:
	var out: Array = []
	for r in rarities:
		var id := resolve_rarity(String(r))
		if id != "" and not id in out:
			out.append(id)
	return out


static func pick_rarity(rng: RandomNumberGenerator, allowed: Array) -> String:
	allowed = resolve_rarities(allowed)
	if allowed.is_empty():
		return "common"
	var total := 0.0
	for r in allowed:
		total += weight_of(r)
	var x := rng.randf() * total
	for r in allowed:
		x -= weight_of(r)
		if x < 0.0:
			return r
	return allowed[-1]


static func weight_of(rarity: String) -> float:
	return float(TIER_WEIGHTS[resolve_rarity(rarity)])


static func odds(allowed: Array) -> Array:
	var ids := resolve_rarities(allowed)
	var total := 0.0
	for r in ids:
		total += weight_of(r)
	var out: Array = []
	for r in ids:
		out.append({"rarity": r, "weight": weight_of(r), "share": weight_of(r) / total if total > 0.0 else 0.0})
	return out


static func clip(text: String) -> String:
	var words := text.split(" ", false)
	if words.size() <= MAX_WORDS:
		return text
	return " ".join(words.slice(0, MAX_WORDS)) + "..."


static func word_count(text: String) -> int:
	return text.split(" ", false).size()


static func finish(part_id: String, spec: Dictionary) -> Dictionary:
	var row := spec.duplicate(true)
	var base: String = spec.get("base", "utility")
	var b: Dictionary = BASES.get(base, BASES["utility"])
	var raw: String = spec.get("rarity", "common")
	var rarity := resolve_rarity(raw)
	if rarity == "":
		rarity = "common"
	row["rarity"] = rarity
	row["name"] = spec.get("name", part_id.replace("_", " ").capitalize())
	row["tier"] = int(spec.get("tier", LEGACY_TIER.get(raw, RARITY[rarity]["tier"])))
	row["family"] = b["family"]
	row["icon"] = b["icon"]
	row["text"] = clip(spec.get("text", ""))
	if spec.has("class"):
		row["class_id"] = spec["class"]
	var tags: Array = spec.get("tags", [])
	if tags.is_empty():
		var element: String = spec.get("element", "")
		tags = [element] if element != "" else []
		if not b["tag"] in tags:
			tags.append(b["tag"])
	row["tags"] = tags
	return row
