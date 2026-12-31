extends "res://src/world/twists/walking_shots.gd"
# Walking Shots with a choice at every step. A charge stands on each side of the way. The poor ones run
# ahead of the ball as in the single row. The rich ones walk at their own slow pace and hurry for nobody: a fast ball finds
# the poor heap open and the rich ground still shut, and whoever wants that one has to wait while the rest cools. How much each holds hangs on its post, and it does not always grow along the row.
# What hangs on the ball cools, too: every second a share of it falls off. So it pays to leave once the posts ahead hold
# less than that costs. The middle of the way is never caught.

# Wide enough that a ball between two blasts touches neither.
const FORK_M := 7.5
# Just beyond the reach of the heaps, so none is taken from outside, and the ground is open that far.
const OUT_M := 12.5
const FORK_NEED := {"gap_m": GAP_M, "lead": 3, "count": MOST, "least": LEAST, "side_m": OUT_M + 0.5, "both": true, "between": true}
# The first rich one goes off this long after the first poor one, the others follow at this speed.
const RICH_LATE_S := 0.6
const RICH_MPS := 14.0
# The rich heap holds this many times what the poor one holds, and a post has room for so many plates.
const RICH_TIMES := 2
const MOST_PLATES := 8
const COOL_S := 0.5
const COOL_SHARE := 0.12
# What the poor heaps hold along the row. One is drawn for each place, and stretched over as many steps as it has.
const ROWS := {
	"rises": [1, 1, 2, 2, 3, 4, 4, 5],
	"falls": [4, 5, 4, 2, 1, 1, 1, 1],
	"swells": [1, 2, 4, 5, 4, 1, 1, 1],
}

signal cooled(cogs: int)

# Which of ROWS lies here. Set `wants` first to have a certain one.
var kind := ""
var wants := ""
var cogs_cooled := 0
var _cools_in := COOL_S


func need() -> Dictionary:
	return FORK_NEED


func leave_m() -> float:
	return OUT_M


func clear() -> void:
	super()
	_cools_in = COOL_S
	cogs_cooled = 0


func setup(ctx_ref) -> void:
	super(ctx_ref)
	name = "ForkedShots"


func _set_charges() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = hash([ctx.run.run_seed, ctx.flow.stage(), Vector3i(_row[0].at)])
	kind = wants if wants != "" else String(ROWS.keys()[luck.randi() % ROWS.size()])
	for step in _row.size():
		var poor: int = ROWS[kind][roundi(step * (MOST - 1.0) / (_row.size() - 1.0))]
		var right: Vector3 = _row[step].way.cross(Vector3.UP)
		var side := 1.0 if luck.randf() < 0.5 else -1.0
		for charge: Array in [[poor, side], [mini(poor * RICH_TIMES, MOST_PLATES), -side]]:
			var outward := right * float(charge[1])
			_shots.append(_build_shot(charge[0], _on_floor(_row[step].at + outward * FORK_M), _row[step].way, outward))


func steps() -> int:
	return _row.size()


# The number of plates on the post of charge `i`: the poor ones are even, the rich one of the same step comes after it.
func plates(i: int) -> int:
	return _shots[i].plates


# How much of a heap still lies there, 0 before it went off and after it was taken.
func lying(i: int) -> int:
	return lumps_lying(_shots[i].age) if went(i) and _shots[i].heap.visible else 0


func _physics_process(delta: float) -> void:
	super(delta)
	if state != "" and at_stake > 0:
		_cool(delta)
	else:
		_cools_in = COOL_S


func _cool(delta: float) -> void:
	_cools_in -= delta
	if _cools_in > 0.0:
		return
	_cools_in += COOL_S
	var gone := mini(at_stake, maxi(1, roundi(at_stake * COOL_SHARE)))
	at_stake -= gone
	cogs_cooled += gone
	_pot_words.text = str(at_stake)
	_sound("scrap_tick_1", ctx.player.shown_position(), -4.0, 0.7)
	cooled.emit(gone)


# The poor ones as in the single row. The rich one goes by the clock, but never before its poor one.
func _light_next(ball: Vector3) -> void:
	for step in _row.size():
		var poor := _shots[step * 2]
		var rich := _shots[step * 2 + 1]
		if poor.lit < INF:
			if rich.lit == INF and _clock >= _shots[0].lit + RICH_LATE_S + step * GAP_M / RICH_MPS:
				rich.lit = _clock
			continue
		var turn: float = FIRST_S if step == 0 else _shots[step * 2 - 2].lit + GAP_M / FRONT_MPS
		if _clock >= turn or _seconds_to(step, ball) <= WARN_S + LEAD_S:
			poor.lit = _clock
		return
