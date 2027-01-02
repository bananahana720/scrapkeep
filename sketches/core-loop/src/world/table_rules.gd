extends RefCounted

# The rules of a park that plays as a pinball table, without a park: docs/DESIGN.md, "The park as a table".
# It counts seconds and ids and knows no node, so the same presses give the same result at every tick rate.

# A ball that only holds the stick settles at 13.0 to 14.4 m/s on flat ground (400 rolls in three parks), so a shot asks
# for a slope, a dash or speed that was kept.
const FAST_MPS := 16.0
const LINK_S := 15.0
const WRECK_S := 1.0
const MOST := 5
const MODE_SHOTS := 3
const MODE_S := 45.0
const PEAK_WRECKS := 6
# So many light machines count as one, as in the horde's own pay.
const LIGHT_ONES := 12
const PEAK_S := 30.0
# What a machine beaten in a chain adds for each step above x1, as a share of its own worth.
const STEP_PAY := 0.5
# What a shot adds for each step the chain has then, in the worth of machines: the park's rate makes 3 cogs or a little
# more of it. At four times this, a round of all shots paid twice as much as a fight. It waits for the next machine beaten in the chain, so that circling
# an empty park pays nothing.
const SHOT_PAY := 0.75
# A machine thrown through makes the shot worth so many times more, and at once: a throw reaches 24 m, a ball any distance.
const THROWN_PAY := 2.0
# A pot below this for each step of its shots can't be banked: a ball that crosses a made shot by chance would lose its
# steps for little.
const BANK_LEAST := 3.0
# So many pieces for the build can be fetched in one park. After them a peak pays its chain alone.
const PIECES := 2
# A landing is good when the ball keeps this much of its level speed, and poor below the second.
const LANDS_WELL := 0.9
const LANDS_BADLY := 0.75

const NONE := ""
const MODE := "mode"
const PEAK := "peak"

var ids: Array = []
# The shots of the running chain, in the order they were made. They are dark until it ends.
var chain: Array[String] = []
# The open shot where the piece of the running peak waits, until it is made or the peak is over.
var prize := ""
# The shot that started the mode: what it shows is what the peak brings.
var closed_by := ""
# Every shot made in this park so far.
var made := {}
var mult := 0
var left_s := 0.0
var phase := NONE
var phase_left_s := 0.0
var wrecks := 0.0
var pot := 0.0
# The kinds of moves in the running chain. A throw on the beat spends them: so many machines that it hits fly on.
var moves: Array[String] = []
# The pay of the shots made since the last machine was beaten.
var waits := 0.0
var peaks := 0


func _init(shot_ids: Array) -> void:
	ids = shot_ids


# A ball went through a shot at speed, or a thrown machine did. False when it is no new one in this chain.
func shoot(id: String, thrown := false) -> bool:
	if not id in ids or id in chain:
		return false
	chain.append(id)
	# All of them are dark: the rest light up again and the chain runs on.
	if chain.size() == ids.size():
		chain = [id]
	made[id] = true
	mult = mini(mult + 1, MOST)
	if not thrown:
		waits += SHOT_PAY * mult
	left_s = LINK_S
	if phase == NONE and mult >= MODE_SHOTS:
		phase = MODE
		phase_left_s = MODE_S
		wrecks = 0.0
		closed_by = id
	return true


# The ball went through a shot that is made: the pot is safe, and the chain starts again from there. Its moves stay.
func bank(id: String) -> float:
	if not banks(id):
		return 0.0
	var pay := pot
	pot = 0.0
	mult = 1
	chain = [id]
	left_s = LINK_S
	return pay


func banks(id: String) -> bool:
	return full_enough() and id in chain


func full_enough() -> bool:
	return mult > 0 and pot >= BANK_LEAST * mult


# A blow that hurts takes what is not banked yet. The shots stay, and so does a mode or peak.
func lose() -> float:
	var lost := pot + waits
	pot = 0.0
	waits = 0.0
	return lost


# The ball did something with skill. Moves carry and shots pay: without a shot they bring no pay, and they start no mode.
func move(kind: String) -> bool:
	if kind in moves:
		return false
	moves.append(kind)
	left_s = LINK_S
	return true


# A poor landing or a hit takes the moves. The shots stay.
func spoil() -> bool:
	var had := not moves.is_empty()
	moves.clear()
	return had


# A poor landing takes the newest move alone.
func stumble() -> bool:
	var had := not moves.is_empty()
	if had:
		moves.remove_at(moves.size() - 1)
	return had


func carried() -> int:
	return moves.size()


# A throw on the beat takes the moves along.
func spend_one() -> int:
	return int(stumble())


func spend() -> int:
	var out := moves.size()
	moves.clear()
	return out


func steps() -> int:
	return mini(mult + moves.size(), MOST)


# What the shot made last pays at once when a machine was thrown through it.
func thrown_pay() -> float:
	return SHOT_PAY * mult * THROWN_PAY


# The next shot decides what the peak brings.
func decides(id: String) -> bool:
	return phase == NONE and mult == MODE_SHOTS - 1 and lit(id)


# The peak brings its piece to this shot, which is open again.
func bring(id: String) -> void:
	prize = id
	chain.erase(id)


# The shot made just now held the piece of the peak.
func take_prize(id: String) -> bool:
	if prize == "" or id != prize:
		return false
	prize = ""
	return true


# Whether what a shot shows can still be won: any open one before the mode, the one that started it until the peak, then
# the one that holds the prize.
func offers(id: String) -> bool:
	if phase == PEAK:
		return id == prize
	return id == closed_by if phase != NONE else lit(id)


# `machines` is below 1 for the light ones of a horde.
func wreck(worth: float, machines := 1.0) -> void:
	if mult > 0:
		left_s = minf(left_s + WRECK_S * machines, LINK_S)
		pot += worth * STEP_PAY * float(steps() - 1) + waits
		waits = 0.0
	if phase == MODE:
		wrecks += machines
		if wrecks >= PEAK_WRECKS:
			phase = PEAK
			peaks += 1
			phase_left_s = PEAK_S


# What the chain that ended just now pays, else 0. A mode that ends lets the next one wait for three new shots.
# A ball the park has thrown can aim at nothing, so its flight takes no time from a chain.
func tick(delta: float, in_flight := false) -> float:
	if phase != NONE:
		phase_left_s -= delta
		if phase_left_s <= 0.0:
			return end()
	# While the mode or its peak runs the chain holds: the player may fight.
	if steps() == 0 or phase != NONE or in_flight:
		return 0.0
	left_s -= delta
	return end() if left_s <= 0.0 else 0.0


# How near the running mode is to its peak, from 0 to 1. Without a mode it is 0.
func peak_share() -> float:
	return clampf(wrecks / PEAK_WRECKS, 0.0, 1.0) if phase == MODE else 0.0


# How much of its time the running chain, mode or peak still has, from 1 down to 0. Without a chain it is 1.
func time_share() -> float:
	if phase != NONE:
		return clampf(phase_left_s / (MODE_S if phase == MODE else PEAK_S), 0.0, 1.0)
	return clampf(left_s / LINK_S, 0.0, 1.0) if steps() > 0 else 1.0


func lit(id: String) -> bool:
	return not id in chain


func all_made() -> bool:
	return not ids.is_empty() and made.size() == ids.size()


# Ends chain, mode and peak now, and gives what the chain pays.
func end() -> float:
	var pay := pot
	phase = NONE
	pot = 0.0
	waits = 0.0
	mult = 0
	left_s = 0.0
	closed_by = ""
	prize = ""
	moves.clear()
	chain.clear()
	return pay
