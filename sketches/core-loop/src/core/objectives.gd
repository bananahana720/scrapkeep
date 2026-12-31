extends RefCounted


const MAX_WORDS := 5

const ROWS := {
	"find_activity": {"glyph": "obj_event", "words": "Find an activity"},
	"park_first": {"glyph": "obj_event", "words": "Find an activity"},
	"find_warden": {"glyph": "obj_warden", "words": "Find the Warden"},
	"break_guard": {"glyph": "cat_defense", "words": "Break its guard"},
	"smash_core": {"glyph": "cat_damage", "words": "Smash the core"},
	"grow_return": {"glyph": "res_heft", "words": "Get heavy, then ram it"},
	"break_warden": {"glyph": "obj_warden", "words": "Break the Warden"},
	"charge_beacon": {"glyph": "obj_beacon", "words": "Charge the beacon"},
	"roll_gate": {"glyph": "obj_gate", "words": "Roll through a prize arch"},
	"hold_line": {"glyph": "obj_gate", "words": "Hold your line"},
	"break_brindle": {"glyph": "fac_fleet", "words": "Break Brindle's Requisition"},
	"break_yard_crew": {"glyph": "cat_damage", "words": "Beat crew for a panel"},
	"ride_sheet": {"glyph": "cat_defense", "words": "Ride the water sheet up"},
	"line_fight": {"glyph": "cat_defense", "words": "Swing, release, shoot core"},
	"knock_caisson": {"glyph": "cat_damage", "words": "Ram the iron plate"},
	"hear_tube": {"glyph": "obj_warden", "words": "Listen for the knock"},
	"ride_tube": {"glyph": "obj_warden", "words": "Ride the lit tube"},
	"slam_skip": {"glyph": "cat_damage", "words": "Slam the empty skip"},
	"clear_skip": {"glyph": "cat_defense", "words": "Knock its swarm off"},
	"ram_warden": {"glyph": "obj_warden", "words": "Ram the Warden"},
	"knock_prop": {"glyph": "cat_damage", "words": "Knock out the prop"},
	"cut_rope": {"glyph": "cat_mobility", "words": "Fly through a rope"},
	"mind_dodge": {"glyph": "cat_defense", "words": "Dodge the clock's hand"},
	"mind_strike": {"glyph": "cat_damage", "words": "Hit it now"},
	"mind_run_up": {"glyph": "cat_mobility", "words": "Back up, then ram it"},
	"mind_over": {"glyph": "cat_damage", "words": "Go over the gloves"},
	"mind_side": {"glyph": "cat_damage", "words": "Go under, hit its side"},
	"mind_weight": {"glyph": "cat_damage", "words": "Hook a hanging weight"},
	"mind_behind": {"glyph": "cat_mobility", "words": "Get behind the glove"},
	"shoot_magnets": {"glyph": "fac_fleet", "words": "Swing loads into the furnace"},
	"slam_caps": {"glyph": "fac_fleet", "words": "Roll over the valves"},
	"bait_charge": {"glyph": "fac_fleet", "words": "Lure him into the wall"},
	"bait_twice": {"glyph": "fac_fleet", "words": "Two horns: dodge him twice"},
	"leave_wall": {"glyph": "cat_mobility", "words": "Roll down off the wall"},
	"ram_scooter": {"glyph": "fac_fleet", "words": "Ram the Admiral's scooter"},
}

const ACTIVITY_WORDS := {
	"enemy_camp": "Clear the outpost",
	"ambush_altar": "Break the ambush",
	"cracked_cache": "Crack open the cache",
	"hold_the_relay": "Hold the relay",
	"surge_run": "Outrun the surge",
	"hauler_bounty": "Break the bounty hauler",
	"stocktake_yard": "Survive the stocktake",
	"stocktake_muster": "Survive the stocktake",
	"trade_risk": "The keeper's gamble",
	"curse": "The keeper's gamble",
	"sacrifice": "The keeper's gamble",
	"trade_safe": "The foreman's kindness",
}

# The same place once one that looks like it stands open: the line then means another, and says so.
const OTHER_WORDS := {
	"cracked_cache": "Crack open the other cache",
}

# What the goal line asks for where the lamp shows a thing of the park that is no named activity.
const LEAD_WORDS := {
	"elite_arena": "Win the walled fight",
	"cage": "Break the cage open",
	"guard": "Take the guard's part",
	"prize": "Pick up your part",
}

const DONE_WORDS := {
	"enemy_camp": "Outpost cleared",
	"ambush_altar": "Ambush broken",
	"cracked_cache": "Cache cracked",
	"hold_the_relay": "Relay held",
	"surge_run": "Surge outrun",
	"hauler_bounty": "Bounty hauler broken",
	"stocktake_yard": "Stocktake banked",
	"stocktake_muster": "Stocktake banked",
	"trade_risk": "Gamble taken",
	"curse": "Gamble taken",
	"sacrifice": "Gamble taken",
	"trade_safe": "Kindness taken",
	"yard": "Crew beaten",
	"warden": "Warden broken",
}

const LOST_WORDS := {
	"hold_the_relay": "Relay lost",
	"surge_run": "Surge lost",
	"stocktake_yard": "Stocktake forfeit",
	"stocktake_muster": "Stocktake forfeit",
	"objective_limit": "Pickup expired",
}

const TAGS := {
	"magnet": "LOAD",
	"cap": "VALVE",
	"cockpit": "COCKPIT",
	"scooter": "SCOOTER",
	"latch": "HOOK",
	"bank": "BANK",
	"shoot": "SHOOT",
	"core": "CORE",
	"plate": "RAM",
	"tube": "RIDE",
	"skip": "SLAM",
	"ram": "RAM",
	"prop": "KNOCK OUT",
}

const EMPTY_READING := {"state": "", "sealed": false, "engaged": false, "fight": "plating", "staggered": false,
	"struggling": false, "distance": INF, "card": false, "site_at_hand": false, "lead": false, "yard_locked": false,
	"mount": "", "job": "", "phase": 0, "open": false, "quiet": false, "stuck": false, "asleep": false, "choice": false}


static func glyph(id: String) -> String:
	return ROWS[id]["glyph"] if ROWS.has(id) else ""


static func words(id: String) -> String:
	return ROWS[id]["words"] if ROWS.has(id) else ""


static func lead_words(kind: String, another := false) -> String:
	return String(LEAD_WORDS[kind]) if LEAD_WORDS.has(kind) else activity_words(kind, "", another)


static func activity_words(kind: String, called := "", another := false) -> String:
	if another and OTHER_WORDS.has(kind):
		return String(OTHER_WORDS[kind])
	if ACTIVITY_WORDS.has(kind):
		return String(ACTIVITY_WORDS[kind])
	return called if called != "" else String(ROWS["find_activity"]["words"])


# Rows a place's machine may ask for by name.
# A stretch of a fight with no line and no arrow.
const IN_TUBE := "in_tube"
const MACHINE_ROWS := ["knock_caisson", "hear_tube", "ride_tube", "slam_skip", "clear_skip", "ram_warden", "knock_prop", "cut_rope"]
const JOB_TAGS := {
	"hold_the_relay": "Hold relay",
	"hauler_bounty": "Stop hauler",
	"enemy_camp": "Clear outpost",
}


static func job_tag(target: Dictionary) -> String:
	return "%s  %d/2" % [JOB_TAGS[target.kind], target.step]


static func yard_step(target: Dictionary) -> String:
	return "Double cogs %d/2. %s." % [target.step, activity_words(target.kind)]


static func yard_job(remaining: Array) -> String:
	if remaining.is_empty():
		return ""
	var steps := PackedStringArray()
	for kind in remaining:
		steps.append(activity_words(kind))
	return "For double cogs, %s." % " and ".join(steps).to_lower()


static func done_words(kind: String, called := "") -> String:
	if DONE_WORDS.has(kind):
		return String(DONE_WORDS[kind])
	return called + " done" if called != "" else "Activity done"


static func lost_words(kind: String) -> String:
	return String(LOST_WORDS.get(kind, ""))


const STEPS := {
	"line_fight": ["latch", "shoot", "core"],
}
const COCKPIT_GLYPH := "cat_damage"


static func live_step(id: String, what: String) -> int:
	return maxi(0, STEPS.get(id, []).find(what))


static func tag(what: String) -> String:
	return String(TAGS.get(what, ""))


static func choose(reading: Dictionary) -> String:
	var r: Dictionary = EMPTY_READING.duplicate()
	r.merge(reading, true)
	match r["state"]:
		"stage", "beacon":
			if r["yard_locked"]:
				return "break_yard_crew"
			if not r["sealed"]:
				return "charge_beacon"
			if not r["engaged"] and r["lead"]:
				return "park_first"
			if not r["engaged"] and r["site_at_hand"]:
				return "find_activity"
			if r["asleep"]:
				return ""
			if r["fight"] == "posture":
				if r["job"] == IN_TUBE:
					return IN_TUBE
				if not r["engaged"]:
					return r["job"] if r["job"] in MACHINE_ROWS else "find_warden"
				if r["job"] in MACHINE_ROWS:
					return r["job"]
				if r["mount"] == "under_island":
					return ""
				if r["mount"] == "dam_face":
					return "ride_sheet" if r["open"] else ""
				if r["mount"] == "flume" and (r["staggered"] or not r["struggling"]):
					return "line_fight"
				if r["staggered"]:
					return "smash_core"
				if r["struggling"]:
					return "grow_return"
				return "break_guard"
			return "break_warden"
		"gates":
			return "roll_gate"
		"victory":
			return "roll_gate" if r["choice"] else ""
		"launch":
			return "" if r["card"] else "hold_line"
		"boss":
			if r["quiet"]:
				return ""
			if r["job"] != "":
				return r["job"]
			match int(r["phase"]):
				1:
					return "shoot_magnets"
				2:
					return "slam_caps"
				3:
					return "bait_charge"
				4:
					return "ram_scooter"
			return "break_brindle"
	return ""


class Done:
	extends RefCounted

	const SECONDS := 1.6

	var words := ""
	var won := true
	var _left := 0.0
	var _under := ""
	var _seen := false

	func note(text: String, good := true, yields := false) -> void:
		if text == "" or (yields and showing()):
			return
		words = text
		won = good
		_left = SECONDS
		_seen = false

	func step(delta: float, under: String) -> void:
		if _left <= 0.0:
			return
		if not _seen:
			_seen = true
			_under = under
		elif under != _under:
			_left = 0.0
			return
		_left -= delta

	func showing() -> bool:
		return _left > 0.0

	func clear() -> void:
		_left = 0.0


class Struggle:
	extends RefCounted

	const GAIN_WINDOW := 3.0
	const TRYING_SECONDS := 10.0
	const CLEAR_AT := 50.0

	var tally := 0.0
	var struggling := false
	var _since_gain := INF
	var _posture := 0.0
	var _cleared := false

	func begin() -> void:
		tally = 0.0
		struggling = false
		_since_gain = INF
		_posture = 0.0
		_cleared = false

	func note_posture(posture: float, staggered: bool) -> void:
		if staggered or posture >= CLEAR_AT:
			_cleared = true
			tally = 0.0
			struggling = false
			return
		if posture > _posture:
			if _since_gain >= TRYING_SECONDS:
				tally = 0.0
				struggling = false
			_since_gain = 0.0
		_posture = posture

	func step(delta: float) -> void:
		if _cleared:
			return
		_since_gain += delta
		if struggling:
			return
		if _since_gain <= GAIN_WINDOW:
			tally += delta
		else:
			tally = 0.0
		if tally >= TRYING_SECONDS:
			struggling = true


# The line a fight writes for a player who is stuck: never while a red mark stands on the ground, and each at
# most once. A boss who leaves fire lying about for long says so in his row ("help_beside_fire"): there only
# a mark that still warns holds the line back. A fight writes one, or as many as the row allows
# ("help_lines") when its phases ask for different things. A line that a warning cuts off
# before it could be read comes back, but not at once, so that it never flickers; one whose phase has
# ended stays away.
class StuckLine:
	extends RefCounted

	const SECONDS := 4.5
	const READ_SECONDS := 1.5
	const AWAY_SECONDS := 3.0

	var saying := false
	var _said := 0.0
	var _away := 0.0
	var _spent := {}
	var _ask := ""

	func begin() -> void:
		saying = false
		_said = 0.0
		_away = 0.0
		_spent = {}

	func step(delta: float, stuck: bool, marked: bool, ask := "", lines := 1) -> void:
		var was := saying
		_away = maxf(0.0, _away - delta)
		if ask != _ask:
			if saying and (lines > 1 or _said >= READ_SECONDS):
				_spent[_ask] = true
			_ask = ask
			_said = 0.0
		var open := _spent.size() < lines and not _spent.has(ask)
		var wanted := stuck and not marked and open and _away == 0.0
		if saying:
			_said += delta
			if _said >= SECONDS or (not wanted and _said >= READ_SECONDS):
				_spent[ask] = true
				_said = 0.0
				open = false
			elif not wanted:
				_said = 0.0
		saying = wanted and open
		if was and not saying:
			_away = AWAY_SECONDS
