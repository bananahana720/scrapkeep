extends RefCounted

const BANDS := {
	"expert": {"reaction_first": 0.25, "reaction_last": 0.25, "read_first": 1.0, "read_last": 1.0,
		"window_first": 0.85, "window_last": 0.85, "learn_attempts": 1, "kit": "full", "lines_up": true},
	"learner": {"reaction_first": 0.45, "reaction_last": 0.30, "read_first": 0.65, "read_last": 0.92,
		"window_first": 0.25, "window_last": 0.45, "learn_attempts": 5, "kit": "base", "lines_up": true},
	"novice": {"reaction_first": 0.70, "reaction_last": 0.70, "read_first": 0.35, "read_last": 0.35,
		"window_first": 0.15, "window_last": 0.15, "learn_attempts": 1, "kit": "basic"},
	# Somebody's first evening: each danger is answered after 0.4 to 0.8 s, nothing is timed to the beat, the aim wanders,
	# the cards are read, and each Warden is only rammed until the player has seen what else there is to do.
	"newcomer": {"reaction_first": 0.60, "reaction_last": 0.60, "read_first": 0.65, "read_last": 0.80,
		"window_first": 0.0, "window_last": 0.0, "learn_attempts": 4, "kit": "base",
		"reaction_spread": 0.2, "aim_off_deg": 5.0, "look_s": 3.0, "cards_s": 8.0, "guess_s": 20.0, "rams": true},
}

const BASE_VERBS := ["special", "line_cast", "plant", "harpoon", "weak_points", "ultimate"]

var name := "expert"
var attempt := 1
var reaction_s := 0.25
var read_chance := 1.0
var window_share := 0.85
var kit := "full"
var aim_off := 0.0
var look_s := 0.0
var cards_s := 0.0
var guess_s := 0.0
# Takes a run-up along a cable before it goes through the ring, where others go straight for the ring.
var lines_up := false
# Whether it rams the machines on its road and throws them (bot_ram_hand.gd).
var rams := false

var _spread := 0.0
var _seed := 1
var _rng := RandomNumberGenerator.new()
var _read := {}

static var quiet := false
static var last_refusal := ""


static func make(band_name: String, attempt_number: int, seed_value: int) -> Variant:
	var key := band_name
	if not BANDS.has(key):
		var message := "skill_band: unknown band '%s'; use expert, learner, novice or newcomer" % band_name
		last_refusal = message
		if not quiet:
			push_error(message)
		key = "expert"
	var row: Dictionary = BANDS[key]
	var band = new()
	band.name = key
	band.attempt = maxi(attempt_number, 1)
	var span := maxi(int(row["learn_attempts"]) - 1, 1)
	var t := clampf(float(band.attempt - 1) / float(span), 0.0, 1.0)
	band.reaction_s = lerpf(float(row["reaction_first"]), float(row["reaction_last"]), t)
	band.read_chance = lerpf(float(row["read_first"]), float(row["read_last"]), t)
	band.window_share = lerpf(float(row["window_first"]), float(row["window_last"]), t)
	band.kit = String(row["kit"])
	band.lines_up = bool(row.get("lines_up", false))
	band._spread = float(row.get("reaction_spread", 0.0))
	band.aim_off = deg_to_rad(float(row.get("aim_off_deg", 0.0)))
	band.look_s = float(row.get("look_s", 0.0))
	band.rams = bool(row.get("rams", false))
	band.cards_s = float(row.get("cards_s", 0.0))
	band.guess_s = float(row.get("guess_s", 0.0))
	band._seed = seed_value
	band._rng.seed = hash(["band", key, band.attempt, seed_value])
	return band


# How long this danger goes unanswered. The number comes from the danger's place in the run, never from its id.
func reaction_to(nth: int) -> float:
	if _spread <= 0.0:
		return reaction_s
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["reaction", _seed, attempt, nth])
	return reaction_s + rng.randf_range(-_spread, _spread)


# How far the aim is off just now, in radians: it drifts, it does not jump.
func aim_error(seconds: float) -> float:
	return aim_off * (0.6 * sin(seconds * 1.7 + _seed) + 0.4 * sin(seconds * 4.3))


static func roll_window(seed_value: int, index: int, share: float) -> bool:
	if share <= 0.0:
		return false
	if share >= 1.0:
		return true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["window", seed_value, index])
	return rng.randf() < share


func hits_window(index: int) -> bool:
	return roll_window(_seed, index, window_share)


func reads(key: int) -> bool:
	if read_chance >= 1.0:
		return true
	if not _read.has(key):
		_read[key] = _rng.randf() < read_chance
	return _read[key]


func forget(live: Dictionary) -> void:
	if _read.size() > 64:
		for key in _read.keys():
			if not live.has(key):
				_read.erase(key)


func allows(verb: String) -> bool:
	if kit == "full":
		return true
	if kit == "base":
		return verb in BASE_VERBS
	return false


func timed_ultimate() -> bool:
	return kit == "full"


func timed_sheet() -> bool:
	return kit == "full"


func describe() -> Dictionary:
	return {"name": name, "attempt": attempt, "reaction_s": snappedf(reaction_s, 0.001),
		"read_chance": snappedf(read_chance, 0.001), "window_share": snappedf(window_share, 0.001), "kit": kit}
