extends RefCounted

# What the instruments show, worked out once a frame and drawn by whichever look is on: the needle, the
# glass, and for every tool its filament, its charge and how far it is bolted on.

const Needle := preload("res://src/ui/instruments/needle.gd")

const FIT_S := 0.8
# It rises, is turned into its socket, and sits at this share of the time.
const SEATED := 0.6
const FIT_GAP := 0.35
# In a fight a new tool waits this long after a blow before it is bolted on.
const QUIET_S := 1.0
const WARM := 7.0
const COOL := 11.0
const SCRATCH := 0.05
# How fast a called tool steps forward.
const CALL := 16.0
# A tube comes up from dark in this time, with a stutter.
const WARM_UP_S := 1.5
# How long a tool that has just changed is the one of the moment, and how long the dash stays awake.
const SAID_S := 2.4
# How long a dark tool that was pressed stands at the ball with the time it still needs.
const DENIED_S := 1.4
const AWAKE_S := 3.0
# A tool that was away for less than this is no news when it is back: a gun between two shots.
const AWAY_S := 2.0
const ASLEEP := 0.40
# At full speed the hand trembles this much of its way.
const TREMBLE := 0.010
# The flag comes up below the first share of the hull and goes down above the second.
const LOW := 0.25
const LOW_UNTIL := 0.35
# Hairlines at the rim, up to this. The dense web comes below LOW and is gone above WEB_UNTIL.
const FEW := 0.22
const WEB := 0.6
const WEB_UNTIL := 0.30
# What is left of a crack once the hull is whole again. New glass is put in at Camp, and comes with a new start.
const SCAR := 0.12

enum { EMPTY, FILLING, READY, WORKING }


class Tool extends RefCounted:
	var slot := ""
	var entry := {}
	var state := EMPTY
	var fill := 0.0
	var sections: Array[float] = []
	# 0 cold, 1 burning.
	var glow := 0.0
	# 0 not there, 1 bolted on.
	var fit := 0.0
	var key := 0.0
	var picked := false
	# How much is left of the time it stays picked, 0 for a tool that stays until another is taken.
	var left := 0.0
	var no := 0.0
	# Seconds left in which it answers a press that came too early.
	var denied := 0.0
	var pulse := 0.0
	# What its key does now, "" for the picture it came with.
	var picture := ""
	# The key that does it.
	var plate := ""
	# 1 while the world asks for this one, and 1 in every other one meanwhile.
	var called := 0.0
	var back := 0.0
	var warm := 0.0
	# Seconds since it last changed, and since it was to be had again after a while without it.
	var said := 99.0
	var back_for := 99.0
	var gone_for := 0.0
	# Seconds since anything about it changed, use and refusal too: that wakes the dash, but does not bring it to the ball.
	var stirred := 99.0
	var wake := 1.0
	var _was := []

	# Whether a press would do something now: lit glass, or dark glass with a cold column that climbs.
	func is_lit() -> bool:
		return state >= READY

	# New on the pipe or just to be had again: its key is worth a look.
	func is_news() -> bool:
		return fit > 0.0 and fit < 1.0 or state == READY and back_for < SAID_S

	# Writes into `out` this tool as it stands where another instrument gives the answer: one of those that step back.
	# `elsewhere` is on while its key stands on that other one.
	func stood_back(out: Tool, elsewhere := false) -> void:
		for field: StringName in [&"slot", &"entry", &"state", &"fill", &"sections", &"glow", &"fit", &"picked", &"left", &"no", &"pulse", &"picture", &"plate", &"warm", &"wake"]:
			out.set(field, get(field))
		out.called = 0.0
		out.back = maxf(back, called)
		out.key = key if called < 0.02 and not elsewhere else 0.0


var share := 1.0
var cap := 1.0
var low := false
var lost := Vector2.ZERO
var gift := 0.0
var plates := 0
var beds := 0
var needle := Needle.new()
var shutter := Needle.new(3.2, 0.85)
# 0 whole glass, 1 shattered.
var crack := 0.0
# How far the change of the glass has come: at 1 the old pane is out, at 2 the new one is in and it counts as 0.
var pane := 0.0
# Camp put new glass in, whatever the hull is like.
var _new_glass := false
# Seconds since the last blow.
var unhurt := 99.0
var shake := 0.0
var tools: Array[Tool] = []
var reduced := false
var clunked := ""
# Something is on its way that the eye follows: a tool being fitted, called, lighting up or stepping back.
var lively := true
var clock := 0.0
# The whole board shakes on its screws after a blow, and what hangs swings with the ride.
var rattle := Needle.new(8.5, 0.10)
var sway := Needle.new(1.7, 0.16)
# The flag that springs up when little is left: 0 folded, 1 up.
var flag := Needle.new(3.4, 0.30)
# The one tool of the moment, and how much of it is there.
var focus: Tool
var focus_there := 0.0
# With `dims` on, the board sleeps until something changes.
var dims := false
var wake := 1.0
var _speed := 0.0
var _push := 0.0
# The slot the world asks for, "" for none.
var asked := ""
var _by_slot := {}
var _wait := 0.0
var _began := false


func reset() -> void:
	tools.clear()
	_by_slot.clear()
	low = false
	crack = 0.0
	pane = 0.0
	unhurt = 99.0
	_began = false
	focus = null
	focus_there = 0.0


func set_health(now: float, top: float, torn: Vector2, gift_now: float) -> void:
	if not _began:
		_began = true
		share = now
		needle.jump(now)
		shutter.jump(now)
		crack = 0.0 if _new_glass else _cracked(now)
		_new_glass = false
	var fell := share - now
	if fell > 0.001:
		unhurt = 0.0
		if fell > SCRATCH * 0.4:
			shake = 1.0
			if not reduced:
				rattle.kick(40.0 + fell * 260.0)
			if not reduced:
				needle.kick(-2.0 - fell * 8.0)
		crack = maxf(crack, _cracked(now))
	elif gift_now > 0.0 and _cracked(now) < crack:
		crack = maxf(minf(crack, SCAR), _cracked(now))
	share = now
	cap = top
	low = now < (LOW_UNTIL if low else LOW)
	if now > WEB_UNTIL:
		crack = minf(crack, FEW)
	lost = torn
	gift = gift_now


# `list` holds the tools as the row of tools knows them, `say` tells how a tool speaks up.
# How the ball rides: its speed as a share of the most, the push to the side in g, and a knock from 0 to 1.
func ride(speed: float, push: float, knock: float) -> void:
	_speed = speed
	_push = push
	if knock > 0.0 and not reduced:
		rattle.kick(knock * 60.0)


# Where the hand stands now: the health, and the tremble of the ride on it.
func hand() -> float:
	if reduced:
		return needle.at
	var hum := sin(clock * 47.0) * 0.55 + sin(clock * 71.0 + 1.3) * 0.3 + sin(clock * 113.0) * 0.15
	return needle.at + TREMBLE * _speed * hum + rattle.at * 0.006


func set_tools(list: Array, usable: Callable, sections: Callable) -> void:
	var seen := {}
	var order: Array[Tool] = []
	var first := tools.is_empty() and list.size() > 2
	for entry: Dictionary in list:
		var slot := String(entry.get("slot", entry["id"]))
		seen[slot] = true
		var tool: Tool = _by_slot.get(slot)
		if tool == null:
			tool = Tool.new()
			tool.slot = slot
			# Whoever goes on with an old run finds its tools in place.
			tool.fit = 1.0 if first else 0.0
			tool.warm = 0.0 if not reduced else 1.0
			_by_slot[slot] = tool
		tool.entry = entry
		var state := String(entry["state"])
		tool.state = WORKING if state == "active" else READY if usable.call(entry) else FILLING if state == "cooling" else EMPTY
		tool.fill = 1.0 if tool.state >= READY else clampf(1.0 - float(entry["cooldown_frac"]), 0.0, 1.0) if tool.state == FILLING else 0.0
		tool.sections = sections.call(entry)
		tool.picked = entry.get("selected", false)
		tool.left = float(entry.get("select_left", 0.0)) if tool.picked else 0.0
		order.append(tool)
	for slot: String in _by_slot.keys():
		if not seen.has(slot):
			_by_slot.erase(slot)
	tools = order


# The tool the world waits for stands there at once, and burning; it is an answer, not a prize.
func ask(slot: String) -> void:
	asked = slot
	if slot != "" and _by_slot.has(slot):
		_by_slot[slot].fit = 1.0
		_by_slot[slot].warm = 1.0


func refit() -> String:
	if tools.is_empty():
		return ""
	tools.back().fit = 0.0
	return tools.back().slot


func step(delta: float, may_fit: bool) -> void:
	swing(delta)
	step_tools(delta, may_fit)


# What hangs on springs, for every frame.
func swing(delta: float) -> void:
	clock += delta
	unhurt += delta
	shake = maxf(0.0, shake - delta * 3.0)
	if reduced:
		needle.jump(share)
		shutter.jump(share)
		flag.jump(1.0 if low else 0.0)
		sway.jump(0.0)
		rattle.jump(0.0)
	else:
		needle.step(share, delta)
		shutter.step(share, delta)
		flag.step(1.0 if low else 0.0, delta)
		sway.step(clampf(-_push * 0.10, -0.20, 0.20), delta)
		rattle.step(0.0, delta)


# The tools, for as long a step as one likes.
func step_tools(delta: float, may_fit: bool) -> void:
	clunked = ""
	lively = false
	_wait = maxf(0.0, _wait - delta)
	var near := 1.0 if reduced else 1.0 - exp(-CALL * delta)
	for tool in tools:
		tool.called += ((1.0 if tool.slot == asked else 0.0) - tool.called) * near
		tool.back += ((1.0 if asked != "" and tool.slot != asked else 0.0) - tool.back) * near
		if tool.fit > 0.0 and tool.fit < 1.0:
			var before := tool.fit
			tool.fit = minf(1.0, tool.fit + delta / FIT_S)
			if before < SEATED and tool.fit >= SEATED:
				clunked = tool.slot
				tool.said = 0.0
				rattle.kick(22.0)
		elif tool.fit == 0.0 and _wait <= 0.0 and may_fit and unhurt >= QUIET_S:
			tool.fit = 1.0 if reduced else 0.0001
			_wait = FIT_GAP
			if reduced:
				clunked = tool.slot
		var want := 0.0
		if tool.fit >= SEATED:
			tool.warm = minf(1.0, tool.warm + delta / WARM_UP_S)
			want = [0.0, 0.32, 1.0, 1.0][tool.state]
		var rate := WARM if want > tool.glow else COOL
		tool.glow = want + (tool.glow - want) * exp(-rate * delta)
		if absf(tool.glow - want) > 0.02 or tool.fit < 1.0 and tool.fit > 0.0 or tool.fit >= SEATED and tool.warm < 1.0 \
				or absf(tool.called - roundf(tool.called)) > 0.02 or absf(tool.back - roundf(tool.back)) > 0.02 or tool.no > 0.0 or tool.pulse > 0.0 or tool.denied > 0.0:
			lively = true
		_listen(tool, delta)
	_choose(delta)


# A filament that comes up: a stutter, then steady.
static func filament(warm: float) -> float:
	if warm >= 1.0:
		return 1.0
	var stutter := 0.55 + 0.45 * signf(sin(warm * 41.0) + 0.4) if warm < 0.45 else 1.0
	return warm * warm * (3.0 - 2.0 * warm) * stutter


# Has this tool something to say beside the ball? Being picked, at work, or to be had again; never that it was used.
func _listen(tool: Tool, delta: float) -> void:
	tool.said += delta
	tool.back_for += delta
	if tool.state >= READY:
		if tool.gone_for > AWAY_S:
			tool.back_for = 0.0
		tool.gone_for = 0.0
	else:
		tool.gone_for += delta
	tool.stirred += delta
	# To be had again, it says so itself.
	# One that is refused with nothing to refill, a pull on a Warden who still stands firm, only shakes: waiting would not help.
	tool.denied = 0.0 if tool.is_lit() else DENIED_S if tool.no > 0.5 and tool.state == FILLING else maxf(0.0, tool.denied - delta)
	var now := [tool.picture, tool.state, tool.picked, int(tool.entry.get("charges", 0))]
	if not tool._was.is_empty() and tool.warm >= 1.0:
		if now != tool._was and now[0] == tool._was[0] or tool.no > 0.5 or tool.state == WORKING:
			tool.stirred = 0.0
		if tool.is_lit() and (tool.back_for == 0.0 or tool.picked and not tool._was[2] or tool.left > 0.0 or tool.state == WORKING):
			tool.said = 0.0
	tool._was = now


func _choose(delta: float) -> void:
	var best: Tool = null
	for tool in tools:
		if tool.slot == asked:
			best = tool
			break
		# A press on a dark tool is answered where the player looks, before anything else is said there.
		if tool.denied > 0.0 and asked == "" and (best == null or tool.denied > best.denied):
			best = tool
			continue
		if best != null and best.denied > 0.0:
			continue
		# A spent tool does not come to the ball. One that is spent while it stands there goes dark there.
		if asked == "" and tool.fit >= SEATED and tool.said < SAID_S and (tool.is_lit() or tool == focus) and (best == null or tool.said < best.said):
			best = tool
	if best != null:
		focus = best
	elif focus != null and not focus in tools:
		focus = null
	var step_by := 1.0 if reduced else 1.0 - exp(-(16.0 if best != null else 5.0) * delta)
	focus_there += ((1.0 if best != null else 0.0) - focus_there) * step_by
	var stirred := not dims or best != null or low or unhurt < AWAKE_S or tools.any(func(tool: Tool) -> bool: return tool.stirred < SAID_S)
	wake += ((1.0 if stirred else ASLEEP) - wake) * (1.0 if reduced else 1.0 - exp(-(12.0 if stirred else 2.0) * delta))
	if absf(focus_there - (1.0 if best != null else 0.0)) > 0.02 or absf(wake - (1.0 if stirred else ASLEEP)) > 0.02:
		lively = true
	for tool in tools:
		tool.wake = wake


# Nothing that happened until now is news any more: after a set piece no tool comes to the ball.
func hush() -> void:
	focus = null
	for tool in tools:
		tool.said = 99.0


# Everything that eases is where it is going: for a look that is put on while the game stands still.
func settle() -> void:
	_choose(10.0)


func bolted() -> float:
	var out := 0.0
	for tool in tools:
		out += smoothstep(0.0, 0.35, tool.fit)
	return out


# Camp changes the glass; `share_done` runs from 0 to 1. True at the moment the new pane sits.
func mend(share_done: float) -> bool:
	_new_glass = true
	var at_work := pane > 0.0 or crack > 0.0
	pane = clampf(share_done, 0.0, 1.0) * 2.0
	if pane >= 1.0:
		crack = 0.0
	if pane < 2.0:
		return false
	pane = 0.0
	return at_work


static func _cracked(health: float) -> float:
	return lerpf(WEB, 0.92, clampf((LOW - health) / 0.15, 0.0, 1.0)) if health < LOW else FEW * smoothstep(0.80, 0.45, health)
