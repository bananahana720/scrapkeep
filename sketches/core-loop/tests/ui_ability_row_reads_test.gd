extends SceneTree

const AbilityState := preload("res://src/core/ability_state.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const ChainCounter := preload("res://src/ui/chain_counter.gd")
const ControlsDiagram := preload("res://src/ui/controls_diagram.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const T := preload("res://tests/support/t.gd")

# W1-06 (PF-21, w37 film 014, 022, 059, 071): the ability row explains itself.
#   a  a slot that cannot fire says why: a cooldown is a clock, an empty charge that only
#      contact refills (Tally's pressure) is "empty", and the published record names the
#      pool it spends and how that pool refills;
#   b  an empty slot shows its pool's pips, all hollow;
#   d  the chain counter: sign and figures fit their rooms, a link for every throw, and its text is still
#      the count;
#   e  the notes' ultimate key wears the meter arc, inside its tile;
#   f  a tool that calls grows without ever covering its neighbour;
#   g  at most four ready tools stand at full size, the picked and the last used ones; what refills
#      is clearly smaller, and one that is ready again after its use comes back to the front;
#   h  while the ball rolls the row shows one key at most, and none while a key stands on a thing.

var _t := T.new("ui_ability_row_reads_test")


func _initialize() -> void:
	await process_frame
	_reasons()
	_chain()
	_notes_arc()
	_no_overlap()
	_ranks()
	quit(_t.verdict())


func _record(state: AbilityState, name: String) -> Dictionary:
	for entry in state.slots():
		if entry["slot"] == name:
			return entry
	return {}


func _reasons() -> void:
	var w: String = AbilityState.WEAPON
	var tally := AbilityState.new()
	tally.swap(w, "ledger_reader")
	for i in 3:
		tally.spend(w)
	var reader := _record(tally, w)
	_t.eq("a: an empty reader publishes its pool and contact refill", [reader["state"], reader["pool"], reader["refill"]], ["cooling", w, "contact"])
	_t.eq("a: and the bar reads it as empty, not a clock", AbilityBar.slot_reason(reader), "empty")
	var sable := AbilityState.new()
	sable.swap(AbilityState.SPECIAL, "detonation_gauge")
	sable.spend(AbilityState.SPECIAL)
	var special := _record(sable, AbilityState.SPECIAL)
	_t.eq("a: a spent special publishes a time refill", [special["state"], special["refill"]], ["cooling", "time"])
	_t.eq("a: and the bar reads it as a clock", AbilityBar.slot_reason(special), "clock")
	sable.refill()
	_t.eq("a: a ready slot needs no reason", AbilityBar.slot_reason(_record(sable, AbilityState.SPECIAL)), "")
	_t.eq("a: a record from before the field reads as a clock", AbilityBar.slot_reason({"state": "cooling"}), "clock")

	var bar := AbilityBar.new()
	bar.slots = tally.slots()
	_t.eq("b: the empty reader shows its pool's three pips", bar.pool_pips(reader), 3)
	_t.eq("b: empty reader pips are all 0.0", bar.pip_fills(reader), [0.0, 0.0, 0.0])
	# Fractional pressure (E2-02, PILOT-CADENCE §3.5): 1.5 pressure keeps `charges` as int 1,
	# publishes `charge_frac` 0.5, validates in AbilitySlots, and partially fills pip 2.
	tally.grant_amount(w, 1.5)
	var half_reader := _record(tally, w)
	bar.slots = tally.slots()
	_t.check("b: fractional pressure keeps charges int 1 and publishes charge_frac 0.5",
		half_reader["charges"] is int and half_reader["charges"] == 1
		and is_equal_approx(float(half_reader.get("charge_frac", -1.0)), 0.5), str(half_reader))
	_t.eq("b: AbilityBar pip_fills shows partial second pip [1.0, 0.5, 0.0]",
		bar.pip_fills(half_reader), [1.0, 0.5, 0.0])
	tally.spend(w, 1.0)
	var sub_one := _record(tally, w)
	bar.slots = tally.slots()
	_t.eq("b: 0.5 pressure shows partial first pip [0.5, 0.0, 0.0]",
		bar.pip_fills(sub_one), [0.5, 0.0, 0.0])
	bar.free()


func _chain() -> void:
	var counter := ChainCounter.new()
	counter.step(0.016, 2)
	_t.eq("d: the counter's text is still the count", counter.text(), "2")
	var wheel := (ChainCounter.SLOT.size.x - ChainCounter.SIGN_W) / ChainCounter.WHEELS
	var figure := UiFonts.width("8", ChainCounter.FIGURE, true)
	_t.check("d: a figure fits its wheel and the times sign its room", figure <= wheel - 2.0
		and UiFonts.width(ChainCounter.TIMES, UiTokens.LABEL, true) <= ChainCounter.SIGN_W, "figure %.1f of %.1f px" % [figure, wheel])
	var lowest := ChainCounter.HOOK.y + ChainCounter.TOP_LINK + ChainCounter.LINK_STEP * (ChainCounter.LINKS - 1) + ChainCounter.CASE_UNDER + ChainCounter.CASE.y * 0.5
	_t.check("d: the longest chain ends inside its box", lowest <= ChainCounter.BOX.y, "%.1f of %.1f px" % [lowest, ChainCounter.BOX.y])
	for combo: int in [2, 3, 6, 9]:
		counter.step(0.016, combo)
		_t.eq("d: a link for every throw, six at most, at %d" % combo, counter.links_drawn(), mini(combo, 6))
	counter.free()


func _notes_arc() -> void:
	var diagram := ControlsDiagram.new()
	_t.eq("e: the arc rides the ultimate's key", ControlsDiagram.arc_key(), "key_q")
	_t.check("e: that key is on the diagram", diagram.shown_keys().has(ControlsDiagram.arc_key()), str(diagram.shown_keys()))
	# The arc rides the picture corner (ICON wide, 4 px from the tile's top, 6 px from its right),
	# centred 2 px low: it must stay inside the tile, whose plate is GAP / 2 in from its slot.
	var reach := ControlsDiagram.ARC_R + ControlsDiagram.ARC_W * 0.5
	var top_room := 4.0 + ControlsDiagram.ICON * 0.5 + 2.0
	var side_room := 6.0 + ControlsDiagram.ICON * 0.5
	_t.check("e: the arc stays inside its tile", reach <= minf(top_room, side_room), "reach %.1f, room %.1f" % [reach, minf(top_room, side_room)])
	diagram.free()


func _no_overlap() -> void:
	var state := AbilityState.new()
	var bar := AbilityBar.new()
	root.add_child(bar)
	bar.slots = state.slots()
	bar.resting = false
	var names := bar.slots.map(AbilityBar.slot_name)
	for i in 60:
		bar.step(1.0 / 60.0)
	var worst := INF
	for i in 40:
		if i == 5:
			for entry in bar.slots:
				entry["selected"] = not entry.get("selected", false)
		bar.step(1.0 / 60.0)
		for n in names.size() - 1:
			worst = minf(worst, bar.socket_on_screen(names[n + 1]).position.x - bar.socket_on_screen(names[n]).end.x)
	_t.check("f: growing discs keep clear of each other", names.size() > 1 and worst > 0.0, "%d tools, least gap %.1f px" % [names.size(), worst])
	bar.free()


func _ranks() -> void:
	var bar := AbilityBar.new()
	root.add_child(bar)
	bar.resting = false
	var row: Array = []
	for i in 6:
		row.append({"id": "tool%d" % i, "slot": "tool%d" % i, "state": "ready", "charges": 1, "max_charges": 1, "cooldown_frac": 0.0, "icon": "", "key": "", "selected": i == 5})
	var settle := func(states: Dictionary) -> void:
		var now := row.duplicate(true)
		for i in states:
			now[i]["state"] = states[i]
			now[i]["charges"] = 0
		bar.update_slots(now, Color.WHITE)
		for k in 200:
			bar.step(1.0 / 60.0)
	settle.call({})
	var size := func(i: int) -> float: return bar.tool_scale("tool%d" % i)
	_t.eq("g: of six ready tools four stand at full size, the picked one among them", bar.front(), ["tool5", "tool0", "tool1", "tool2"] as Array[String])
	var span: Rect2 = bar.drawn_rect()
	_t.check("g: the row covers from its first tool to its last and no further", span.encloses(bar.socket_on_screen("tool0")) and is_equal_approx(span.end.x, bar.socket_on_screen("tool5").end.x), str(span))
	settle.call({0: "cooling"})
	_t.check("g: a refilling tool is clearly smaller than a ready one", size.call(0) < size.call(1) * 0.65, "%.2f against %.2f" % [size.call(0), size.call(1)])
	_t.check("g: and the next ready one takes its place", "tool3" in bar.front() and "tool0" not in bar.front(), str(bar.front()))
	settle.call({3: "cooling"})
	settle.call({})
	_t.eq("g: ready again, what was used last stands in front", bar.front(), ["tool5", "tool3", "tool0", "tool1"] as Array[String])
	settle.call({1: "active", 4: "active"})
	var keys := func() -> int: return range(6).filter(func(i): return bar.key_presence("tool%d" % i) > 0.0).size()
	_t.check("h: two tools call and one key shows", bar.presence("tool1") > 0.0 and bar.presence("tool4") > 0.0 and keys.call() == 1, "%d keys" % keys.call())
	bar.key_elsewhere = true
	_t.eq("h: and none while a key stands on a thing", keys.call(), 0)
	bar.key_elsewhere = false
	bar.resting = true
	settle.call({})
	_t.eq("h: at rest the whole row has its keys", keys.call(), 6)
	bar.free()
