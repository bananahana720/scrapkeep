extends RefCounted

# A bet of cogs before a Warden: the player promises to be hit only so many times. The promise kept, a part comes with
# the win; broken, only the cogs are gone. The fight itself never changes. A trial for computer players: nothing in the
# game offers it yet, tools/bet_run.gd places it.

const RingRows := preload("res://src/core/ring_rows.gd")

const SOURCE := "warden_bet"
# "hits": the most blows the promise allows. "price": in shares of what a plain part costs on this park's rack.
# "rarities": what the prize is rolled from, dearer with each step.
const STEPS := [
	{"hits": 4, "price": 0.5, "rarities": ["common"]},
	{"hits": 2, "price": 1.0, "rarities": ["rare"]},
	{"hits": 1, "price": 2.0, "rarities": ["relic"]},
]

# The step that was bet, -1 without a bet.
var step := -1
# How often the player was hit since this park's Warden woke.
var hits := 0
# The last settled bet: {"step", "hits", "kept", "part"}. "part" is "" where nothing was left to win.
var last := {}

var _run: Object
var _roll: Callable
var _fighting := false


# `roll` takes the rarities and returns the id of a part this run can still get, or "".
func setup(run: Object, events: Object, roll: Callable) -> void:
	_run = run
	_roll = roll
	events.stage_entered.connect(func(_stage: int, _retry: bool): _clear())
	events.warden_engaged.connect(func(_stage: int): _fighting = true)
	events.player_hit.connect(func(_amount: float, _source: String): hits += 1 if _fighting else 0)
	events.beacon_unsealed.connect(func(_stage: int): _settle())


static func price(stage: int, wanted: int) -> int:
	return roundi(RingRows.part_price(stage) * float(STEPS[wanted]["price"]))


# One bet for each Warden, and none once the first blow of its fight has landed.
func can_place(wanted: int) -> bool:
	return step < 0 and hits == 0 and last.is_empty() and wanted >= 0 and wanted < STEPS.size() \
		and _run.alive() and _run.cogs >= price(_run.stage, wanted)


func place(wanted: int) -> bool:
	if not can_place(wanted) or not _run.spend_cogs(price(_run.stage, wanted)):
		return false
	step = wanted
	return true


func hits_left() -> int:
	return maxi(0, int(STEPS[step]["hits"]) - hits) if step >= 0 else 0


func broken() -> bool:
	return step >= 0 and hits > int(STEPS[step]["hits"])


func _settle() -> void:
	if not _fighting:
		return
	_fighting = false
	if step < 0:
		return
	last = {"step": step, "hits": hits, "kept": not broken(), "part": ""}
	step = -1
	if last["kept"]:
		last["part"] = _roll.call(STEPS[last["step"]]["rarities"])
		if last["part"] != "":
			_run.add_part(last["part"], SOURCE)


func _clear() -> void:
	step = -1
	hits = 0
	last = {}
	_fighting = false
