extends RefCounted

const RunFacts := preload("res://src/core/run_facts.gd")

# What the pilots in Camp wish for: one thing each, that stands somewhere in a park and has an empty place in
# the yard. A row is a pilot's id and:
#
#   model    the thing, a scene file; it is drawn to fit the place it hangs in
#   map, at  the park and the spot (x, z) where it hangs on a post, in the open beside the main road
#   yard     {"at": (x, z), "yaw": degrees}, the post in Camp that stands empty until it is home
#   does     what it does in Camp every morning from then on, a name in camp_wish.gd
#   wish, thanks   what the pilot says while it is missing, and on the first morning it is there; "" says nothing
#
# A row without a model waits until there is one: nobody wishes for it yet. Nothing in the game needs a wish, and
# whoever rolls past the thing loses nothing.
const ROWS := {
	"runner_gunner": {"wish": "Post. Wants a whistle.", "thanks": "Whistle. Half flat. Mine."},
	"tarn": {"wish": "An iron seat might hold me, I sometimes think.", "thanks": ""},
	"demolitions_caster": {"wish": "Rain barrel. Half full. About half. I hate about.",
		"thanks": "Forty one point two. Thank you. Point three."},
	"tally": {"wish": "Nobody's told me who's home, post. You want a horn.", "thanks": "Good evening, horn. Who've we got."},
	"remembered_cannon": {"wish": "People knock, I gather. I have no knuckles.",
		"thanks": "I have rung it. I was already in. Sorry."},
	"pylon_engineer": {"wish": "That pole's bald. Not my business.", "thanks": "Didn't ask for it. Don't move it."},
	"line_splicer": {"wish": "Never wanted a coat peg. My blanket likes the floor.",
		"thanks": "Never asked for that. Is it staying up."},
}

const KEY := "wishes"
const CARRYING := "carrying"
const LEFT := "left"
const HOME := "home"

static var _rows: Dictionary = ROWS


# Tests bring their own rows; without an argument the game's come back.
static func use(rows: Dictionary = ROWS) -> void:
	_rows = rows


static func reset_for_tests() -> void:
	_rows = ROWS


# The pilots whose thing exists.
static func ids() -> Array:
	return _rows.keys().filter(func(id: String): return _rows[id].has("model"))


static func row(id: String) -> Dictionary:
	return _rows.get(id, {})


# The one wish that is open now, or "". What was dropped on the way home comes first, then whoever was freed last.
static func open(profile) -> String:
	var there := ids()
	for id: String in there:
		if _kept(profile, id).get("state") == LEFT:
			return id
	var pilots: Array = profile.pilot_ids()
	pilots.reverse()
	for id in pilots:
		if there.has(id) and not is_home(profile, id):
			return id
	return ""


static func is_home(profile, id: String) -> bool:
	return _kept(profile, id).get("state") == HOME


# Where the thing hangs today: {"map", "at"}. After a fall "at" is the full point the ball was last at.
static func place(profile, id: String) -> Dictionary:
	var kept := _kept(profile, id)
	if kept.get("state") == LEFT:
		var at: Array = kept.at
		return {"map": String(kept.map), "at": Vector3(at[0], at[1], at[2])}
	return {"map": String(row(id).get("map", "")), "at": row(id).get("at", Vector2.ZERO)}


static func bring_home(profile, id: String) -> void:
	_keep(profile, id, {"state": HOME})


static func leave(profile, id: String, map: String, at: Vector3) -> void:
	_keep(profile, id, {"state": LEFT, "map": map, "at": [at.x, at.y, at.z]})


static func thanked(profile, id: String) -> bool:
	return bool(_kept(profile, id).get("thanked", false))


static func thank(profile, id: String) -> void:
	var kept := _kept(profile, id)
	kept["thanked"] = true
	_keep(profile, id, kept)


# How many mornings the thing has been home for.
static func mornings(profile, id: String) -> int:
	return int(_kept(profile, id).get("mornings", 0))


static func wake(profile, id: String) -> void:
	var kept := _kept(profile, id)
	kept["mornings"] = int(kept.get("mornings", 0)) + 1
	_keep(profile, id, kept)


static func carried(run) -> String:
	return String(RunFacts.value(run, CARRYING, ""))


static func carry(run, id: String, map := "") -> void:
	RunFacts.note(run, CARRYING, id, map)


# What waits in a park today: {"id", "map", "at"}, or nothing while it rides on the ball already.
static func today(ctx) -> Dictionary:
	if ctx.profile == null or carried(ctx.run) != "":
		return {}
	var id := open(ctx.profile)
	return place(ctx.profile, id).merged({"id": id}) if id != "" else {}


# The run is over: what the ball carried is home when it was won, else it stays at `at` in the park `map`.
static func run_over(ctx, won: bool, map: String, at: Vector3) -> void:
	var id := carried(ctx.run)
	if id == "" or ctx.profile == null:
		return
	ctx.profile.transact(func() -> bool:
		if won:
			bring_home(ctx.profile, id)
		elif map != "":
			leave(ctx.profile, id, map, at)
		return ctx.profile.save())


# A row of the save that makes no sense counts as none: the thing is back on its first post.
static func _kept(profile, id: String) -> Dictionary:
	var all: Variant = profile.camp_get(KEY, {})
	var kept: Variant = all.get(id) if all is Dictionary else null
	if not kept is Dictionary:
		return {}
	if kept.get("state") == HOME:
		return kept
	var at: Variant = kept.get("at")
	var whole: bool = at is Array and at.size() == 3 and at.all(func(part): return part is float or part is int)
	return kept if kept.get("state") == LEFT and whole and String(kept.get("map", "")) != "" else {}


static func _keep(profile, id: String, kept: Dictionary) -> void:
	var all: Variant = profile.camp_get(KEY, {})
	var out: Dictionary = all if all is Dictionary else {}
	out[id] = kept
	profile.camp_set(KEY, out)
