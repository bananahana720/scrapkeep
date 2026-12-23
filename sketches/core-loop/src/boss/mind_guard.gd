extends RefCounted

# What it takes to break one piece of the Mind: which way its gloves cover, which blows count, and how many are left.

const BLOWS := 3
const LAST_BLOWS := 2
const HEAVY := 2
const GLOVES := 4
const SIDES := "sides"
const TOP := "top"
const OVER := 2.3
const STUCK_CYCLES := 3
const SLOW_CYCLES := 5

var blows := 0
var _given := 0
var cover := ""
var gloves := GLOVES
var idle_cycles := 0


# The last piece wants only `wants` blows.
func start_piece(wants := BLOWS) -> void:
	_given = BLOWS - wants
	blows = _given
	idle_cycles = 0


# Only one way in is ever covered, so the other always works.
func cover_habit(habits) -> void:
	var over: float = habits.count("stomp") + habits.count("smash") + habits.count("vault") if habits != null else 0.0
	var side: float = habits.count("ram") + habits.count("rebound") if habits != null else 0.0
	cover = TOP if over > side else SIDES


func uncover() -> void:
	cover = ""


# Which way in a blow took. The gloves stand as high as OVER, so a ball that comes in above them goes over the top.
static func way_of(kind: String, ball_up: float) -> String:
	return TOP if kind != "ram" or ball_up >= OVER else SIDES


# Returns "blocked", "blow" or "broken" for a hit on the open Mind.
func strike(way: String, heavy: bool) -> String:
	if way == cover:
		return "blocked"
	blows += HEAVY if heavy else 1
	idle_cycles = 0
	if cover != "":
		gloves = maxi(1, gloves - 1)
		cover = way
	return "broken" if blows >= BLOWS else "blow"


# How many blows this piece wants, and how many have landed.
func fields() -> Dictionary:
	var of := BLOWS - _given
	return {"of": of, "done": clampi(blows - _given, 0, of)}


func share() -> float:
	var now := fields()
	return float(now["done"]) / now["of"]


# A player who cannot find the way in gets a longer open spell, never a free blow.
func end_cycle(struck: bool) -> void:
	idle_cycles = 0 if struck else idle_cycles + 1


func open_counts(base: int) -> int:
	return base + (4 if idle_cycles >= SLOW_CYCLES else 2 if idle_cycles >= STUCK_CYCLES else 0)
