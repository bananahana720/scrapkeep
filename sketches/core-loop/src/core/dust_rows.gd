extends RefCounted
## The colour of the dust a rolling ball raises, by park and by the kind of ground.
## Each is the ground's own drawn colour without light, the middle of 24 places measured in that park.
## `paved` names places that look like another kind of ground than they count as, a road on rock, a river bed
## under a crust of earth or sailcloth laced over a deck: the area and the ground it looks like.

const ROWS := {
	"park_dam": {"sand": Color("9c7356"), "sandstone": Color("a07253"), "concrete": Color("a9a08f"),
		"paved": [[Rect2(-150, 640, 300, 23), "concrete"], [Rect2(-130, 440, 190, 165), "sandstone"]]},
	"park_flume": {"sand": Color("ac805c"), "sandstone": Color("a97e5d"), "concrete": Color("a57f5c")},
	"park_pit": {"sand": Color("866f62"), "sandstone": Color("a08878"), "tailings": Color("8f867b"), "basalt": Color("968c80")},
	"park_sinkhole": {"sandstone": Color("554e4b"), "tailings": Color("5a5550"), "basalt": Color("55514e")},
	"park_islands": {"sand": Color("858b93"), "sandstone": Color("979286")},
	"park_crown": {"sand": Color("6d727d"), "sandstone": Color("8d887a"), "canvas": Color("b8aa8e"),
		"paved": [[Rect2(-135, -285, 270, 180), "canvas"], [Rect2(-110, 50, 220, 180), "canvas"]]},
}
## Wood, steel and every floor no row knows.
const PLAIN := Color("8f877c")
# Loose dust is a little paler than the ground it lay on.
const PALE := Color("d8d2c8")
const PALER := 0.35


static func of(map_id: String, surface: String, at: Vector2) -> Color:
	var row: Dictionary = ROWS.get(map_id, {})
	for area: Array in row.get("paved", []):
		if (area[0] as Rect2).has_point(at):
			surface = area[1]
	return (row.get(surface, PLAIN) as Color).lerp(PALE, PALER)


## The dust of the ground below a place nothing has to touch. `other` where no park has measured its ground.
static func under(terrain: Object, at: Vector3, other: Color) -> Color:
	if terrain == null or not terrain.has_method("material_at") or not terrain.has_method("map"):
		return other
	var map: Object = terrain.call("map")
	var ground: Dictionary = terrain.call("material_at", at)
	if ground.is_empty() or map == null or not ROWS.has(str(map.get("title"))):
		return other
	var surface: String = ground.material
	if surface == "water":
		return other
	var land: Object = terrain.call("park_ground", terrain.get("stage")) if terrain.has_method("park_ground") else null
	if land != null and land.has_method("finish_at"):
		surface = land.call("finish_at", Vector3(at.x, float(ground.surface_y), at.z), surface)
	return of(str(map.get("title")), surface, Vector2(at.x, at.z))
