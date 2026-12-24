extends RefCounted

# What the instruments show, worked out once a frame and drawn by whichever look is on: the needle, the
# glass, and for every tool its filament, its charge and how far it is bolted on.

const Needle := preload("res://src/ui/instruments/needle.gd")

const FIT_S := 0.6
const FIT_GAP := 0.35
# In a fight a new tool waits this long after a blow before it is bolted on.
const QUIET_S := 1.0
const WARM := 7.0
const COOL := 11.0
const SCRATCH := 0.05
# How fast a called tool steps forward.
const CALL := 16.0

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
	var no := 0.0
	var pulse := 0.0
	# What its key does now, "" for the picture it came with.
	var picture := ""
	# The key that does it.
	var plate := ""
	# 1 while the world asks for this one, and 1 in every other one meanwhile.
	var called := 0.0
	var back := 0.0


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
# Seconds since the last blow.
var unhurt := 99.0
var shake := 0.0
var tools: Array[Tool] = []
var reduced := false
var clunked := ""
var clock := 0.0
# The slot the world asks for, "" for none.
var asked := ""
var _by_slot := {}
var _wait := 0.0
var _began := false


func reset() -> void:
	tools.clear()
	_by_slot.clear()
	crack = 0.0
	unhurt = 99.0
	_began = false


func set_health(now: float, top: float, is_low: bool, torn: Vector2, gift_now: float) -> void:
	if not _began:
		_began = true
		share = now
		needle.jump(now)
		shutter.jump(now)
		crack = _cracked(now)
	var fell := share - now
	if fell > 0.001:
		unhurt = 0.0
		if fell > SCRATCH * 0.4:
			shake = 1.0
			if not reduced:
				needle.kick(-2.0 - fell * 8.0)
		crack = maxf(crack, _cracked(now))
	elif gift_now > 0.0 and _cracked(now) < crack:
		# A mended hull gets new glass, as far as it was mended.
		crack = _cracked(now)
	if now >= 0.98:
		crack = 0.0
	share = now
	cap = top
	low = is_low
	lost = torn
	gift = gift_now


# `list` holds the tools as the row of tools knows them, `say` tells how a tool speaks up.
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
			_by_slot[slot] = tool
		tool.entry = entry
		var state := String(entry["state"])
		tool.state = WORKING if state == "active" else READY if usable.call(entry) else FILLING if state == "cooling" else EMPTY
		tool.fill = 1.0 if tool.state >= READY else clampf(1.0 - float(entry["cooldown_frac"]), 0.0, 1.0) if tool.state == FILLING else 0.0
		tool.sections = sections.call(entry)
		tool.picked = entry.get("selected", false)
		order.append(tool)
	for slot: String in _by_slot.keys():
		if not seen.has(slot):
			_by_slot.erase(slot)
	tools = order


# The tool the world waits for stands there at once; it is an answer, not a prize.
func ask(slot: String) -> void:
	asked = slot
	if slot != "" and _by_slot.has(slot):
		_by_slot[slot].fit = 1.0


func refit() -> String:
	if tools.is_empty():
		return ""
	tools.back().fit = 0.0
	return tools.back().slot


func step(delta: float, may_fit: bool) -> void:
	clock += delta
	unhurt += delta
	shake = maxf(0.0, shake - delta * 3.0)
	clunked = ""
	if reduced:
		needle.jump(share)
		shutter.jump(share)
	else:
		needle.step(share, delta)
		shutter.step(share, delta)
	_wait = maxf(0.0, _wait - delta)
	var near := 1.0 if reduced else 1.0 - exp(-CALL * delta)
	for tool in tools:
		tool.called += ((1.0 if tool.slot == asked else 0.0) - tool.called) * near
		tool.back += ((1.0 if asked != "" and tool.slot != asked else 0.0) - tool.back) * near
		if tool.fit > 0.0 and tool.fit < 1.0:
			var before := tool.fit
			tool.fit = minf(1.0, tool.fit + delta / FIT_S)
			if before < 0.5 and tool.fit >= 0.5:
				clunked = tool.slot
		elif tool.fit == 0.0 and _wait <= 0.0 and may_fit and unhurt >= QUIET_S:
			tool.fit = 1.0 if reduced else 0.0001
			_wait = FIT_GAP
			if reduced:
				clunked = tool.slot
		var want := 0.0
		if tool.fit > 0.6:
			want = [0.0, 0.32, 1.0, 1.0][tool.state]
		var rate := WARM if want > tool.glow else COOL
		tool.glow = want + (tool.glow - want) * exp(-rate * delta)


func bolted() -> float:
	var out := 0.0
	for tool in tools:
		out += smoothstep(0.0, 0.35, tool.fit)
	return out


static func _cracked(health: float) -> float:
	return smoothstep(0.75, 0.05, health)
