extends RefCounted
## The colour of the dust a rolling ball raises, by park and by the kind of ground.
## Each is the ground's own drawn colour without light, the middle of 24 places measured in that park.

const ROWS := {
	"park_dam": {"sand": Color("9c7356"), "sandstone": Color("a07253"), "concrete": Color("a9a08f")},
	"park_flume": {"sand": Color("ac805c"), "sandstone": Color("a97e5d"), "concrete": Color("a57f5c")},
	"park_pit": {"sand": Color("866f62"), "sandstone": Color("a08878"), "tailings": Color("8f867b"), "basalt": Color("968c80")},
	"park_sinkhole": {"sandstone": Color("554e4b"), "tailings": Color("5a5550"), "basalt": Color("55514e")},
	"park_islands": {"sand": Color("858b93"), "sandstone": Color("979286")},
	"park_crown": {"sand": Color("6d727d"), "sandstone": Color("8d887a")},
}
## Places that look like another kind of ground than they count as, a road on rock or a river bed
## under a crust of earth: the area and the ground it looks like.
const PAVED := {
	"park_dam": [[Rect2(-150, 640, 300, 23), "concrete"], [Rect2(-130, 440, 190, 165), "sandstone"]],
}
## Wood, steel and every floor no row knows.
const PLAIN := Color("8f877c")
# Loose dust is a little paler than the ground it lay on.
const PALE := Color("d8d2c8")
const PALER := 0.35


static func of(map_id: String, surface: String, at: Vector2) -> Color:
	for area: Array in PAVED.get(map_id, []):
		if (area[0] as Rect2).has_point(at):
			surface = area[1]
	return (ROWS.get(map_id, {}).get(surface, PLAIN) as Color).lerp(PALE, PALER)
