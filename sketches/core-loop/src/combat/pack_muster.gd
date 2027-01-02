extends RefCounted

# Every path that brings an ordinary enemy into a park musters it here. A kind
# names its home in the roster; this decides who stands in, who leads and how
# the pack's health and pay are shared between a big leader and its crew.
const Roster := preload("res://src/combat/roster.gd")

const MAX_PACK := 6
const CREW_SIZE := 1.35
const LEAD_SIZE := 1.8
const LEAD_SHARE := 1.6

# A stranger's part in the fight is played by the local machine that does the
# same job, so shared sites can name jobs instead of world tables.
const KIN := {
	1: {"runner": "chaser", "thrower": "lobber", "trapper": "mag_trapper", "heavy": "plated_brute"},
	2: {"runner": "burrower", "thrower": "lamp_swarm", "trapper": "pit_jaw", "heavy": "drill_crew"},
	3: {"runner": "kite_drone", "thrower": "line_cutter", "trapper": "anchor_crew", "heavy": "ballast_heavy"},
}
const CHASSIS_JOB := {"crawler": "runner", "burrower": "runner", "hover": "thrower", "swarm": "thrower",
	"emplacement": "trapper", "heavy": "heavy", "cache": "heavy"}
# First in this list leads: the tallest shape in the pack, so size and shape agree.
const LEADS := ["foreman", "dispatcher", "reactor_relic", "mind_hand", "ballast_heavy", "plated_brute", "prop_crew",
	"drill_crew", "tail_loader", "powder_car", "toller", "pourer", "boom_tender", "gap_net", "hooker", "lobber", "anchor_crew", "lamp_swarm", "mag_trapper",
	"ramp_flipper", "pit_jaw", "kite_drone", "line_cutter", "winch_drone", "chaser", "burrower"]


# Wardens, vaults, site rogues and boss pieces are cast by their own scenes.
static func governs(kind: String) -> bool:
	return Roster.has(kind) and String(Roster.row(kind).get("role", "")) not in ["warden", "cache"] and kind != "miniboss"


static func lives(kind: String, world: int, stage := 0) -> bool:
	if not governs(kind):
		return true
	var row := Roster.row(kind)
	return int(row.get("world", 0)) == world and not row.get("event_only", false) and (stage <= 0 or stage >= int(row.get("from_stage", 1)))


# A machine with no home world: every park sends a local stand-in, so no run meets it.
static func homeless(kind: String) -> bool:
	return governs(kind) and int(Roster.row(kind).get("world", 0)) == 0


static func job(kind: String) -> String:
	var row := Roster.row(kind)
	if int(row.get("telegraph", -1)) == Roster.T_PROJECTILE:
		return "thrower"
	return String(CHASSIS_JOB.get(String(row.get("chassis", "")), "runner"))


static func stand_in(kind: String, world: int, stage := 0) -> String:
	if not KIN.has(world) or lives(kind, world, stage):
		return kind
	return String(KIN[world][job(kind)])


static func runner(world: int) -> String:
	return String(KIN.get(world, KIN[1])["runner"])


static func cast(kinds: Array, world: int, stage := 0, most := MAX_PACK) -> Array:
	var out := kinds.map(func(kind) -> String: return stand_in(String(kind), world, stage))
	while out.size() > most:
		out.remove_at(_last_of_the_crew(out))
	return out


static func _last_of_the_crew(kinds: Array) -> int:
	var last := 0
	for i in kinds.size():
		if _standing(String(kinds[i])) >= _standing(String(kinds[last])):
			last = i
	return last


# Bosses and site machines that ride with a pack always lead it.
static func _standing(kind: String) -> int:
	if not governs(kind):
		return -1
	var at := LEADS.find(kind)
	return at if at >= 0 else LEADS.size()


static func leader_of(kinds: Array) -> int:
	var best := -1
	for i in kinds.size():
		if best < 0 or _standing(String(kinds[i])) < _standing(String(kinds[best])):
			best = i
	return best


static func size_of(kind: String, lead: bool) -> float:
	if not governs(kind):
		return 1.0
	var row := Roster.row(kind)
	return float(row.get("lead_size", LEAD_SIZE)) if lead else float(row.get("crew_size", CREW_SIZE))


# Shares average one across the pack. Growing a body never adds health or pay
# to the pack; it moves both toward the leader. A pack cut down to size keeps
# the health and pay of the bodies it lost.
static func ranks(kinds: Array, owed := 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var leader := leader_of(kinds)
	if leader < 0:
		return out
	var crew := kinds.size() - 1
	var lead_share := LEAD_SHARE if crew > 0 and governs(String(kinds[leader])) else 1.0
	var crew_share := (float(kinds.size()) - lead_share) / float(crew) if crew > 0 else 0.0
	var fuller := maxf(1.0, float(owed) / float(kinds.size()))
	var nth := 0
	for i in kinds.size():
		var lead := i == leader
		out.append({"kind": String(kinds[i]), "lead": lead, "size": size_of(String(kinds[i]), lead),
			"share": (lead_share if lead else crew_share) * fuller, "nth": -1 if lead else nth, "of": kinds.size()})
		if not lead:
			nth += 1
	return out


# A body sent to a leader that is already standing.
static func recruit(kind: String) -> Dictionary:
	return {"kind": kind, "lead": false, "size": size_of(kind, false), "share": 1.0, "nth": 0, "of": 1}


# The next in line takes the place of a leader that never arrived.
static func promote(rank: Dictionary, fallen: Dictionary) -> Dictionary:
	var next := rank.duplicate()
	next["lead"] = true
	next["nth"] = -1
	next["size"] = size_of(String(rank["kind"]), true)
	next["share"] = float(fallen["share"])
	return next


# With an affix of this world it comes as an elite.
static func send(spawner, rank: Dictionary, at: Vector3, health := 1.0, affix := "", world := 0) -> Node3D:
	if spawner.has_method("muster"):
		return spawner.muster(rank, at, affix, Vector3.INF, health, world)
	return spawner.spawn_enemy(String(rank["kind"]), at)


static func form(kinds: Array, world: int, stage := 0) -> Array[Dictionary]:
	return ranks(cast(kinds, world, stage), kinds.size())
