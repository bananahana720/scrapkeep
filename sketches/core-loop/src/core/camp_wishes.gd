extends RefCounted

const ParkDefs := preload("res://src/core/park_defs.gd")
const RunFacts := preload("res://src/core/run_facts.gd")

# What the pilots in Camp wish for: one thing each, that stands somewhere in a park and has an empty place in
# the yard. A row is a pilot's id and:
#
#   model    the thing, a scene file; it is drawn to fit the place it hangs in
#   map, at  the park and the spot (x, z) where it hangs on a post, in the open beside the main road; "post" is how high
#            that post is, in metres
#   yard     {"at": (x, z), "yaw": degrees}, the post in Camp that stands empty until it is home, in sight of the start
#            and off the ways the ball takes from there, for nothing on it is solid; "tall" makes post and
#            thing so much larger there, "pole" is how high a bare pole is before that, in metres
#   stands   true when it sits on top of a bare pole instead of hanging from an arm
#   face     where a seat on its pole looks, in degrees: 0 is along +z, 90 along +x
#   glints   true when its metal catches the light while it hangs, in the park and in Camp
#   does     what it does in Camp every morning from then on, a name in camp_wish.gd; "sit" puts it on a sprung arm there
#            and the pilot on top, looking away from the arm's foot
#   wish, thanks   what the pilot says while it is missing, and on the first morning it is there; "" says nothing
#
# A row without a model, or one with a part missing, waits until it is whole: nobody wishes for it yet. Nothing in the game needs a wish, and
# whoever rolls past the thing loses nothing.
const ROWS := {
	"runner_gunner": {"model": "res://assets/models/camp/steam_whistle.glb", "map": ParkDefs.PARKS[1]["map"], "at": Vector2(122.0, 376.0), "post": 4.6,
		"glints": true, "yard": {"at": Vector2(8.0, -5.0), "yaw": 0.0, "tall": 1.34, "pole": 3.6}, "does": "whistle",
		"wish": "Post. Wants a whistle.", "thanks": "Whistle. Half flat. Mine."},
	"tarn": {"model": "res://assets/models/camp/tractor_seat.glb", "map": ParkDefs.PARKS[1]["map"], "at": Vector2(111.0, 245.0), "post": 2.0, "stands": true,
		"glints": true, "face": -95.0, "yard": {"at": Vector2(-6.5, -6.0), "yaw": 110.0, "tall": 1.5}, "does": "sit",
		"wish": "An iron seat might hold me, I sometimes think.", "thanks": ""},
	"demolitions_caster": {"model": "res://assets/models/park/props/sinkhole/rain_gauge_a.glb", "map": ParkDefs.PARKS[3]["map"], "at": Vector2(135.0, 195.0), "post": 4.2,
		"glints": true, "coat": "brass", "yard": {"at": Vector2(14.0, -6.0), "yaw": -20.0, "tall": 1.34, "pole": 3.4}, "does": "gauge",
		"wish": "Rain barrel. Half full. About half. I hate about.",
		"thanks": "Forty one point two. Thank you. Point three."},
	"tally": {"model": "res://assets/models/camp/story/signal_horns.glb", "map": ParkDefs.PARKS[4]["map"], "at": Vector2(-35.0, -675.0), "post": 4.5,
		"glints": true, "coat": "brass", "yard": {"at": Vector2(14.0, 0.0), "yaw": -35.0, "tall": 1.34, "pole": 3.8}, "does": "horn",
		"wish": "Nobody's told me who's home, post. You want a horn.", "thanks": "Good evening, horn. Who've we got."},
	"remembered_cannon": {"model": "res://assets/models/world_one/flume_pump_bell.glb", "map": ParkDefs.PARKS[2]["map"], "at": Vector2(-30.0, -515.0), "post": 4.4,
		"glints": true, "coat": "copper", "yard": {"at": Vector2(12.0, 10.0), "yaw": -15.0, "tall": 1.34, "pole": 3.5}, "does": "bell",
		"wish": "People knock, I gather. I have no knuckles.",
		"thanks": "I have rung it. I was already in. Sorry."},
	"pylon_engineer": {"model": "res://assets/models/camp/needle_cap.glb", "map": ParkDefs.PARKS[5]["map"], "at": Vector2(9.0, -512.0), "stands": true,
		"yard": {"at": Vector2(10.0, 4.0), "yaw": 0.0, "tall": 1.34, "pole": 4.3}, "does": "spin",
		"wish": "That pole's bald. Not my business.", "thanks": "Didn't ask for it. Don't move it."},
	"line_splicer": {"model": "res://assets/models/park/props/sinkhole/coat_hooks_a.glb", "map": ParkDefs.PARKS[0]["map"], "at": Vector2(155.0, -430.0), "post": 1.0, "stands": true,
		"glints": true, "coat": "iron", "yard": {"at": Vector2(-2.0, -6.0), "yaw": 25.0, "tall": 1.34, "pole": 0.5}, "does": "peg",
		"wish": "Never wanted a coat peg. My blanket likes the floor.",
		"thanks": "Never asked for that. Is it staying up."},
}

const KEY := "wishes"
const CARRYING := "carrying"
const HOME := "home"
# A wish is said once, and then on every third visit to Camp only.
const SAID_AGAIN := 3

static var _rows: Dictionary = ROWS


# Tests bring their own rows; without an argument the game's come back.
static func use(rows: Dictionary = ROWS) -> void:
	_rows = rows


static func reset_for_tests() -> void:
	_rows = ROWS


# The pilots whose thing exists.
static func ids() -> Array:
	return _rows.keys().filter(func(id: String): return _whole(_rows[id]))


static func _whole(what: Dictionary) -> bool:
	var yard: Variant = what.get("yard")
	return what.get("model") is String and what.get("at") is Vector2 and yard is Dictionary and yard.get("at") is Vector2 \
		and (yard.get("yaw") is float or yard.get("yaw") is int) and ParkDefs.PARKS.any(func(park): return park["map"] == str(what.get("map")))


static func row(id: String) -> Dictionary:
	return _rows.get(id, {})


# The one wish that is open now, or "": of whoever was freed last.
static func open(profile) -> String:
	var there := ids()
	var pilots: Array = profile.pilot_ids()
	pilots.reverse()
	for id in pilots:
		if there.has(id) and not is_home(profile, id):
			return id
	return ""


static func is_home(profile, id: String) -> bool:
	return _kept(profile, id).get("state") == HOME


static func bring_home(profile, id: String) -> void:
	if not is_home(profile, id):
		_keep(profile, id, {"state": HOME, "slept": true})


static func thanked(profile, id: String) -> bool:
	return bool(_kept(profile, id).get("thanked", false))


static func thank(profile, id: String) -> void:
	var kept := _kept(profile, id)
	kept["thanked"] = true
	_keep(profile, id, kept)


# Whether the wish is said on this visit to Camp.
static func due(profile, id: String) -> bool:
	var kept := _kept(profile, id)
	return not kept.has("since") or int(kept["since"]) >= SAID_AGAIN


static func visit(profile, id: String) -> void:
	var kept := _kept(profile, id)
	if kept.has("since"):
		kept["since"] = int(kept["since"]) + 1
		_keep(profile, id, kept)


static func heard(profile, id: String) -> void:
	var kept := _kept(profile, id)
	kept["since"] = 0
	_keep(profile, id, kept)


# How many mornings the thing has been home for. A morning comes after a run, not with every walk through Camp.
static func mornings(profile, id: String) -> int:
	return int(_kept(profile, id).get("mornings", 0))


static func wake(profile, id: String) -> void:
	var kept := _kept(profile, id)
	if not bool(kept.get("slept", false)):
		return
	kept["slept"] = false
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
	return {"id": id, "map": row(id)["map"], "at": row(id)["at"]} if id != "" else {}


# The run is over: what the ball carried is home when it was won, else it is back on its post in the park.
static func run_over(ctx, won: bool) -> void:
	if ctx.profile == null:
		return
	var id := carried(ctx.run) if won else ""
	var homes := ids().filter(func(other: String): return is_home(ctx.profile, other))
	if id == "" and homes.is_empty():
		return
	ctx.profile.transact(func() -> bool:
		for other: String in homes:
			var kept := _kept(ctx.profile, other)
			kept["slept"] = true
			_keep(ctx.profile, other, kept)
		if id != "":
			bring_home(ctx.profile, id)
		return ctx.profile.save())


# What the save says about a wish. What makes no sense in it counts as never written.
static func _kept(profile, id: String) -> Dictionary:
	var all: Variant = profile.camp_get(KEY, {})
	var kept: Variant = all.get(id) if all is Dictionary else null
	if not kept is Dictionary:
		return {}
	var out: Dictionary = kept.duplicate()
	if not out.get("state") is String:
		out.erase("state")
	for count: String in ["since", "mornings"]:
		if out.has(count) and not (out[count] is float or out[count] is int):
			out.erase(count)
	for fact: String in ["slept", "thanked"]:
		if out.has(fact) and not out[fact] is bool:
			out.erase(fact)
	return out


static func _keep(profile, id: String, kept: Dictionary) -> void:
	var all: Variant = profile.camp_get(KEY, {})
	var out: Dictionary = all if all is Dictionary else {}
	out[id] = kept
	profile.camp_set(KEY, out)
