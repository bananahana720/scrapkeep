extends SceneTree

const Needle := preload("res://src/ui/instruments/needle.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const Meaning := preload("res://src/ui/instruments/tool_meaning.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const BallLook := preload("res://src/ui/instruments/ball_look.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ClassKit := preload("res://src/ui/class_kit.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const CogCounter := preload("res://src/ui/instruments/cog_counter.gd")

var _failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		push_error("FAIL: " + what)
		print("FAIL: ", what)


func _init() -> void:
	_needle_swings_alike()
	_new_tool_waits_for_quiet()
	_glass_cracks_and_is_replaced()
	_camp_changes_the_glass()
	_a_key_when_it_is_news()
	_a_card_keeps_its_number()
	_a_dark_tool_answers_a_press()
	_one_source_for_both_tubes()
	_the_dial_tells_the_truth()
	_wheels_roll()
	_rest_and_motion()
	_tool_states()
	_one_tool_answers()
	_the_tool_of_the_moment()
	_every_tool_has_its_own_picture()
	_a_pick_burns_down()
	_tubes_warm_up()
	_sign_cut_from_a_sheet()
	_light_of_the_place()
	_the_cards_face_the_camera()
	print("instrument_reading_test: ", "PASS" if _failed == 0 else "FAIL %d" % _failed)
	quit(0 if _failed == 0 else 1)


func _entry(slot: String, state := "ready", cooldown := 0.0) -> Dictionary:
	return {"id": slot, "slot": slot, "icon": "", "key": "key_1", "cooldown_frac": cooldown, "charges": 1 if state == "ready" else 0,
		"max_charges": 1, "state": state}


func _tell(reading: Reading, entries: Array) -> void:
	reading.set_tools(entries, func(e: Dictionary) -> bool: return e["state"] in ["ready", "active"],
		func(_e: Dictionary) -> Array[float]: return [] as Array[float])


func _a_card_keeps_its_number() -> void:
	var tool := Reading.Tool.new()
	for row in [["key_1", "1"], ["key_3", "3"], ["key_lmb", ""], ["key_f", ""], ["key_shift", ""], ["", ""]]:
		tool.plate = row[0]
		check(ToolFace.number(tool) == row[1], "a card taken with '%s' is printed '%s'" % row)


# Pressed while it is dark, a tool comes to the ball with the time it still needs. Nobody else does, and it goes again.
func _a_dark_tool_answers_a_press() -> void:
	for hz: int in [60, 90, 120]:
		for slot: String in ["special", "line", "active"]:
			var reading := Reading.new()
			var told := func(cooling: float) -> void:
				_tell(reading, ["weapon", "special", "line", "active"].map(func(one): return _entry(one, "cooling" if one == slot and cooling > 0.0 else "ready", cooling if one == slot else 0.0)))
			told.call(0.7)
			for i in hz * 8:
				reading.step(1.0 / hz, true)
			check(reading.focus_there < 0.02, "dark and not pressed, %s stays away at %d Hz" % [slot, hz])
			var tool: Reading.Tool = reading.tools.filter(func(one): return one.slot == slot)[0]
			tool.no = 1.0
			reading.step(1.0 / hz, true)
			tool.no = 0.0
			for i in hz / 4:
				reading.step(1.0 / hz, true)
			check(reading.focus == tool and reading.focus_there > 0.9 and tool.denied > 0.0, "pressed dark, %s stands at the ball at %d Hz" % [slot, hz])
			check(absf(ToolFace.level(tool) - 0.3) < 0.01, "with the time it still needs at %d Hz: %.2f" % [hz, ToolFace.level(tool)])
			for i in roundi(hz * (Reading.DENIED_S + 1.5)):
				reading.step(1.0 / hz, true)
			check(tool.denied == 0.0 and reading.focus_there < 0.05, "then %s goes at %d Hz" % [slot, hz])
			tool.no = 1.0
			reading.step(1.0 / hz, true)
			tool.no = 0.0
			told.call(0.0)
			reading.step(1.0 / hz, true)
			check(tool.denied == 0.0 and tool.is_lit(), "ready meanwhile, %s drops the ring at %d Hz" % [slot, hz])
			tool.no = 1.0
			reading.step(1.0 / hz, true)
			check(tool.denied == 0.0, "a lit tool that is refused shows no waiting at %d Hz" % hz)
			_tell(reading, [_entry(slot, "unavailable")])
			tool.no = 1.0
			reading.step(1.0 / hz, true)
			check(tool.state == Reading.EMPTY and tool.denied == 0.0, "nor does %s with nothing to refill at %d Hz" % [slot, hz])


func _needle_swings_alike() -> void:
	var seen := {}
	for hz: int in [60, 90, 120]:
		var needle := Needle.new()
		needle.jump(1.0)
		var least := 1.0
		for i in hz:
			needle.step(0.4, 1.0 / hz)
			least = minf(least, needle.at)
			if i + 1 == hz / 2:
				seen[hz] = needle.at
		check(least < 0.39, "the needle swings past its mark at %d Hz" % hz)
		for i in hz * 2:
			needle.step(0.4, 1.0 / hz)
		check(needle.still(0.4), "the needle comes to rest at %d Hz" % hz)
	check(absf(seen[60] - seen[120]) < 0.0001 and absf(seen[90] - seen[120]) < 0.0001, "the needle is at the same place at every rate: %s" % seen)


func _new_tool_waits_for_quiet() -> void:
	for hz: int in [60, 90, 120]:
		var reading := Reading.new()
		reading.set_health(1.0, 1.0, Vector2.ZERO, 0.0)
		reading.set_health(0.8, 1.0, Vector2.ZERO, 0.0)
		_tell(reading, [_entry("weapon")])
		var clunk_at := -1.0
		var began := -1.0
		var clunks := 0
		for i in hz * 3:
			reading.step(1.0 / hz, true)
			if began < 0.0 and reading.tools[0].fit > 0.0:
				began = float(i + 1) / hz
			if reading.clunked != "":
				clunks += 1
				clunk_at = float(i + 1) / hz
		check(began >= 1.0, "nothing is bolted on in the first second after a blow (%.2f s at %d Hz)" % [began, hz])
		check(clunks == 1, "one clunk, not %d" % clunks)
		check(absf(clunk_at - began - Reading.FIT_S * Reading.SEATED) < 0.03, "the clunk comes when it is screwed home: %.3f" % (clunk_at - began))
		check(reading.tools[0].fit == 1.0, "the tool sits")
	var held := Reading.new()
	held.set_health(1.0, 1.0, Vector2.ZERO, 0.0)
	_tell(held, [_entry("weapon")])
	for i in 90:
		held.step(1.0 / 90.0, false)
	check(held.tools[0].fit == 0.0, "nothing is bolted on while the ball flies")
	var old_run := Reading.new()
	_tell(old_run, [_entry("weapon"), _entry("line"), _entry("special")])
	check(old_run.tools.all(func(t: Reading.Tool) -> bool: return t.fit == 1.0), "an old run finds its tools in place")


func _glass_cracks_and_is_replaced() -> void:
	var reading := Reading.new()
	reading.set_health(1.0, 1.0, Vector2.ZERO, 0.0)
	check(reading.crack == 0.0, "a whole hull has whole glass")
	reading.set_health(0.2, 1.0, Vector2.ZERO, 0.0)
	var worst := reading.crack
	check(worst > 0.6, "little health, broken glass")
	reading.set_health(0.4, 1.0, Vector2.ZERO, 0.0)
	check(reading.crack < worst and is_equal_approx(reading.crack, Reading.FEW), "with the flag down only a few cracks are left, and slow mending does not mend them")
	var half := Reading.new()
	half.set_health(1.0, 1.0, Vector2.ZERO, 0.0)
	half.set_health(0.4, 1.0, Vector2.ZERO, 0.0)
	check(half.crack > 0.1 and half.crack <= Reading.FEW, "at 40 of 100 the glass has a few cracks, not a web")
	reading.set_health(1.0, 1.0, Vector2.ZERO, 0.8)
	check(is_equal_approx(reading.crack, Reading.SCAR), "a whole hull keeps a scar in the glass")
	reading.reset()
	reading.set_health(1.0, 1.0, Vector2.ZERO, 0.0)
	check(reading.crack == 0.0, "a new start brings new glass")


func _camp_changes_the_glass() -> void:
	for hz: int in [60, 90, 120]:
		var reading := Reading.new()
		reading.set_health(1.0, 1.0, Vector2.ZERO, 0.0)
		reading.set_health(0.1, 1.0, Vector2.ZERO, 0.0)
		var clunks := 0
		var old_seen := false
		var bare := false
		for i in hz + 2:
			clunks += int(reading.mend(float(i) / hz))
			old_seen = old_seen or reading.pane > 0.2 and reading.crack > 0.5
			bare = bare or reading.pane >= 1.0 and reading.crack == 0.0
		check(old_seen and bare, "the broken pane goes out before the new one comes at %d Hz" % hz)
		check(clunks == 1 and reading.pane == 0.0 and reading.crack == 0.0, "the new pane sits, with one clunk, at %d Hz: %d" % [hz, clunks])
		reading.reset()
		reading.set_health(0.1, 1.0, Vector2.ZERO, 0.0)
		check(reading.crack == 0.0, "whoever rides on with a weak hull rides on with new glass")
		reading.set_health(0.08, 1.0, Vector2.ZERO, 0.0)
		check(reading.crack > 0.6, "until the next blow")


func _a_key_when_it_is_news() -> void:
	for hz: int in [60, 90, 120]:
		var reading := Reading.new()
		_tell(reading, [_entry("weapon"), _entry("line"), _entry("special")])
		for i in hz * 4:
			reading.step(1.0 / hz, true)
		check(not reading.tools[1].is_news(), "a tool at rest is no news at %d Hz" % hz)
		for away: float in [0.5, 3.0]:
			_tell(reading, [_entry("weapon"), _entry("line", "cooling", 0.5), _entry("special")])
			for i in int(hz * away):
				reading.step(1.0 / hz, true)
			_tell(reading, [_entry("weapon"), _entry("line"), _entry("special")])
			reading.step(1.0 / hz, true)
			check(reading.tools[1].is_news() == (away > Reading.AWAY_S), "back after %.1f s at %d Hz" % [away, hz])
			for i in hz * 3:
				reading.step(1.0 / hz, true)
			check(not reading.tools[1].is_news(), "then its key goes again at %d Hz" % hz)
	var tool := Reading.Tool.new()
	var aside := Reading.Tool.new()
	tool.key = 1.0
	tool.stood_back(aside, true)
	check(aside.key == 0.0, "a key that stands on the ball does not stand on the dash too")


# The tube at the ball and the one on the pipe are drawn from the same answers, for every tool in every state.
func _one_source_for_both_tubes() -> void:
	for slot: String in ["weapon", "line", "special", "movement", "smash", "ultimate", "active"]:
		for uses: int in [1, 2]:
			for how: String in ["ready", "spent", "refilling"]:
				var reading := Reading.new()
				var share: float = {"ready": 1.0, "spent": 0.0, "refilling": 0.4}[how]
				var entry := _entry(slot, "ready" if how == "ready" else "cooling", 1.0 - share)
				entry.merge({"charges": uses if how == "ready" else 0, "max_charges": uses}, true)
				var sections: Array[float] = []
				if uses == 2:
					sections = [share, 1.0 if how == "ready" else 0.0]
				reading.set_tools([entry], func(e: Dictionary) -> bool: return e["state"] == "ready", func(_e: Dictionary) -> Array[float]: return sections)
				for i in 240:
					reading.step(1.0 / 60, true)
				var tool := reading.tools[0]
				var glass := ShaderMaterial.new()
				glass.shader = BallLook.TOOL_SHADER
				BallLook.tell_tube(glass, tool)
				var told := func(what: String) -> Variant: return glass.get_shader_parameter(what)
				var name := "%s with %d, %s" % [slot, uses, how]
				check(told.call("parts") == float(ToolFace.parts(tool)) and is_equal_approx(told.call("levels")[0], share), name + ": the level at the ball is the level on the pipe")
				check(told.call("burns") == ToolFace.burn(tool) and told.call("whole")[0] == float(ToolFace.whole(tool)), name + ": and so is the light")
				check((ToolFace.burn(tool) > 0.3) == (how == "ready") and ToolFace.whole(tool) == (how == "ready"), name + ": lit when it can be used, else dark")
				if how == "ready":
					tool.back = 1.0
					check(ToolFace.burn(tool) > 0.1, name + ": dimmer, not dark, when it steps back")


func _the_dial_tells_the_truth() -> void:
	for share: float in [1.0, 0.75, 0.5, 0.4, 0.25, 0.1]:
		var reading := Reading.new()
		reading.set_health(1.0, 1.0, Vector2.ZERO, 0.0)
		reading.set_health(share, 1.0, Vector2.ZERO, 0.0)
		for i in 600:
			reading.swing(1.0 / 60)
		check(absf(reading.needle.at - share) < 0.005 and absf(reading.shutter.at - share) < 0.005, "hand and field stand at %s" % share)
		check(reading.low == (share < 0.25) and (reading.crack > 0.5) == (share < 0.25), "flag and web only below a quarter, at %s" % share)
	var mended := Reading.new()
	var flags := []
	for share: float in [1.0, 0.30, 0.24, 0.26, 0.29, 0.34, 0.36, 0.30, 0.26, 0.24]:
		mended.set_health(share, 1.0, Vector2.ZERO, 0.0)
		flags.append(mended.low)
		check(share <= 0.30 or mended.crack <= Reading.FEW, "above 30 of 100 only hairlines, at %s" % share)
	check(flags == [false, false, true, true, true, true, false, false, false, true], "the flag goes up below 25 and down above 35: %s" % [flags])


func _wheels_roll() -> void:
	for hz: int in [60, 90, 120]:
		var at := 0.0
		for i in hz * 2:
			at = CogCounter.rolled(at, 137.0, 1.0 / hz)
		check(at == 137.0, "the wheels come home at %d Hz: %s" % [hz, at])
	check(CogCounter.turned(137.0, 0) == Vector2(7, 0) and CogCounter.turned(137.0, 1) == Vector2(3, 0) and CogCounter.turned(137.0, 2) == Vector2(1, 0), "137 reads 1 3 7")
	check(is_equal_approx(CogCounter.turned(139.5, 1).y, 0.5) and CogCounter.turned(138.5, 1).y == 0.0, "the nine takes the next wheel along")


func _the_tool_of_the_moment() -> void:
	for hz: int in [60, 90, 120]:
		var reading := Reading.new()
		reading.dims = true
		reading.set_health(1.0, 1.0, Vector2.ZERO, 0.0)
		_tell(reading, [_entry("weapon"), _entry("line"), _entry("special")])
		for i in hz * 8:
			reading.step(1.0 / hz, true)
		check(reading.focus_there < 0.02 and reading.wake < 0.5, "with nothing to say the ball is bare and the dash sleeps at %d Hz" % hz)
		_tell(reading, [_entry("weapon"), _entry("line", "cooling", 1.0), _entry("special")])
		for i in hz / 2:
			reading.step(1.0 / hz, true)
		check(reading.focus_there < 0.02, "a tool that has just run out does not come to the ball at %d Hz" % hz)
		check(reading.wake > 0.9, "and the dash wakes at %d Hz" % hz)
		for i in hz * 3:
			reading.step(1.0 / hz, true)
		_tell(reading, [_entry("weapon"), _entry("line"), _entry("special")])
		for i in hz / 2:
			reading.step(1.0 / hz, true)
		check(reading.focus != null and reading.focus.slot == "line" and reading.focus_there > 0.9, "once it can be used again it is shown at %d Hz" % hz)
		_tell(reading, [_entry("weapon"), _entry("line", "cooling", 1.0), _entry("special")])
		for i in hz / 2:
			reading.step(1.0 / hz, true)
		check(reading.focus.slot == "line" and ToolFace.burn(reading.focus) == 0.0, "spent while it stands there, it is dark there at %d Hz" % hz)
		reading.ask("special")
		reading.step(1.0 / hz, true)
		check(reading.focus.slot == "special", "what the world asks for goes first")
		reading.ask("")
		for i in hz * 8:
			reading.step(1.0 / hz, true)
		check(reading.focus_there < 0.02 and reading.wake < 0.5, "then it is quiet again at %d Hz" % hz)
		_tell(reading, [_entry("weapon"), _entry("line", "active"), _entry("special")])
		reading.step(1.0 / hz, true)
		reading.hush()
		_tell(reading, [_entry("weapon"), _entry("line", "cooling", 1.0), _entry("special")])
		for i in hz / 2:
			reading.step(1.0 / hz, true)
		check(reading.focus == null, "a tool that ended behind a set piece does not hang dark at the ball at %d Hz" % hz)


# A picked tool stands at the ball for as long as it is in hand, and shows how much of that is left.
func _a_pick_burns_down() -> void:
	for hz: int in [60, 90, 120]:
		var reading := Reading.new()
		reading.set_health(1.0, 1.0, Vector2.ZERO, 0.0)
		var row := func(left: float) -> Array:
			var gun := _entry("weapon")
			var tool := _entry("special")
			gun["selected"] = left <= 0.0
			tool.merge({"selected": left > 0.0, "select_left": left}, true)
			return [gun, _entry("line"), tool]
		_tell(reading, row.call(0.0))
		for i in hz * 8:
			reading.step(1.0 / hz, true)
		var marks := {}
		var gone := 0
		for i in hz * 3:
			_tell(reading, row.call(1.0 - i / (hz * 3.0)))
			reading.step(1.0 / hz, true)
			marks[ToolFace.mark(reading.tools[2])] = true
			gone += int(reading.focus == null or reading.focus.slot != "special")
		check(gone == 0, "a picked tool stays at the ball to its end at %d Hz, missing in %d frames" % [hz, gone])
		check(marks.size() > 20, "and one sees its time run out at %d Hz, %d steps" % [hz, marks.size()])
		_tell(reading, row.call(0.0))
		check(reading.tools[2].left == 0.0 and reading.tools[0].left == 0.0, "the gun has no such time")


func _tubes_warm_up() -> void:
	var reading := Reading.new()
	_tell(reading, [_entry("weapon"), _entry("line"), _entry("special")])
	reading.step(0.1, true)
	check(Reading.filament(reading.tools[0].warm) < 0.1, "a tube starts dark")
	for i in 20:
		reading.step(0.1, true)
	check(Reading.filament(reading.tools[0].warm) == 1.0, "and burns steadily after a while")
	check(reading.tools[0].said > 1.0, "warming up is not news")


# The display looks at the tools less often while nothing moves; what the eye follows makes it look every frame.
func _rest_and_motion() -> void:
	var reading := Reading.new()
	_tell(reading, [_entry("weapon"), _entry("line"), _entry("smash")])
	for i in 180:
		reading.step(1.0 / 60, true)
	check(not reading.lively, "at rest nothing has to be followed")
	reading.ask("smash")
	reading.step(1.0 / 60, true)
	check(reading.lively, "a tool that is called is followed every frame")
	for i in 60:
		reading.step(1.0 / 60, true)
	check(not reading.lively, "and is at rest once it stands there")
	var now := _entry("line", "cooling", 1.0)
	_tell(reading, [_entry("weapon"), now, _entry("smash")])
	reading.step(1.0 / 60, true)
	check(reading.lively, "a tool that goes out is followed too")


func _tool_states() -> void:
	var reading := Reading.new()
	_tell(reading, [_entry("weapon"), _entry("line", "cooling", 0.75), _entry("special", "unavailable")])
	for i in 200:
		reading.step(0.01, true)
	var glow := reading.tools.map(func(t: Reading.Tool) -> float: return t.glow)
	check(glow[0] > 0.95 and glow[1] > 0.2 and glow[1] < 0.5 and glow[2] < 0.02, "ready, filling and empty burn differently: %s" % [glow])
	check(is_equal_approx(reading.tools[1].fill, 0.25), "a quarter is back")
	_tell(reading, [_entry("weapon")])
	check(reading.tools.size() == 1, "a tool that is gone leaves the rail")


func _one_tool_answers() -> void:
	for hz: int in [60, 90, 120]:
		var reading := Reading.new()
		_tell(reading, [_entry("weapon"), _entry("line")])
		reading.step(1.0, true)
		_tell(reading, [_entry("weapon"), _entry("line"), _entry("smash")])
		reading.ask("smash")
		check(reading.tools[2].fit == 1.0 and reading.tools[2].warm == 1.0, "a tool the world asks for is there at once, and burning")
		for i in hz / 4:
			reading.step(1.0 / hz, false)
		var out := reading.tools.filter(func(t: Reading.Tool) -> bool: return t.called > 0.9)
		check(out.size() == 1 and out[0].slot == "smash", "one tool answers at %d Hz" % hz)
		check(reading.tools[0].back > 0.9 and reading.tools[1].back > 0.9 and reading.tools[2].back < 0.01, "all others step back at %d Hz" % hz)
		var aside := Reading.Tool.new()
		reading.tools[2].key = 1.0
		reading.tools[2].stood_back(aside)
		check(aside.slot == "smash" and aside.called == 0.0 and aside.back > 0.9 and aside.key == 0.0, "beside the ball the dash does not answer too at %d Hz" % hz)
		reading.ask("")
		for i in hz / 2:
			reading.step(1.0 / hz, false)
		check(reading.tools.all(func(t: Reading.Tool) -> bool: return t.called < 0.01 and t.back < 0.01), "then all are alike again")
	var said := Meaning.new()
	var smash := _entry("smash")
	said.step(false, true, "boost")
	check(said.picture(smash, false) == Meaning.BRAKE and said.key(smash, Meaning.BRAKE) == "key_ctrl", "on the ground Ctrl brakes")
	said.step(false, false, "boost")
	check(said.key(smash, said.picture(smash, false)) == "", "in the air without a slam no key is named")
	said.step(true, false, "boost")
	check(said.picture(smash, false) == Meaning.SLAM and said.key(smash, Meaning.SLAM) == "key_ctrl", "in the air Ctrl slams")
	said.step(false, false, "boost")
	var falling := _entry("smash", "active")
	check(said.picture(falling, false) == Meaning.SLAM, "a slam on its way down stays the slam")
	said.step(false, true, "boost")
	check(said.picture(falling, false) == Meaning.BRAKE, "landed, it is the brake")
	check(said.picture(smash, true) == Meaning.REEL, "on a line it reels in")
	check(said.key(smash, Meaning.REEL) != "key_ctrl", "the reel has its own key")
	var line := _entry("line")
	line["icon"] = "ab_tarn_line"
	check(said.picture(line, false) == Meaning.HOOK, "the hook is a claw on a line, not an anchor")
	_the_pilots_own_way()


# Picture and key of the tool a pilot moves by belong to the same verb, and no row has two hooks.
func _the_pilots_own_way() -> void:
	const BURSTS := ["sprint", "blink", "claw_pull", "surge", "recoil"]
	for def: Resource in ClassDef.all():
		var icons := AbilityState.icons_for(def)
		var move := _entry("movement")
		move["icon"] = AbilityState.icon_for(icons, "movement", def.movement_id)
		var line := _entry("line")
		line["icon"] = AbilityState.icon_for(icons, "line", def.line_id)
		var gives: Array = AbilityState.ABILITIES[def.movement_id].get("augments", [])
		var bursts := gives.any(func(id: String) -> bool: return id in BURSTS)
		var said := Meaning.new()
		said.step(false, true, ClassKit.slot_verb("movement", def))
		var shown := said.picture(move, false)
		var key := said.key(move, shown)
		check(shown == (Meaning.GO if bursts else Meaning.HOOK), "%s: the picture is the move this pilot has: %s" % [def.display_name, shown])
		check(key == Glyphs.of("boost" if bursts else "harpoon"), "%s: and the key is the same move's: %s" % [def.display_name, key])
		check([shown, said.picture(line, false)].count(Meaning.HOOK) <= 1, "%s: one hook in the row at most" % def.display_name)


# A picture that is not known is drawn as a plain disc, so two of them in one row look the same.
func _every_tool_has_its_own_picture() -> void:
	var disc := Meaning.sign_of("disc").get_image().get_data()
	var unknown := Meaning.sign_of("no such picture").get_image().get_data()
	check(Meaning.sign_of(Meaning.REEL).get_image().get_data() not in [disc, unknown], "the reel has a picture")
	for def: Resource in ClassDef.all():
		var icons := AbilityState.icons_for(def)
		var seen := []
		for slot: String in ["weapon", "special", "line"]:
			var entry := _entry(slot)
			entry["icon"] = AbilityState.icon_for(icons, slot, def.get("line_id" if slot == "line" else slot + "_id"))
			var look := AbilitySlots.sign_of(entry).get_image().get_data()
			check(look not in [disc, unknown], "%s: the %s (%s) has a picture" % [def.display_name, slot, entry["icon"]])
			check(look not in seen, "%s: the %s looks like no other tool in the row" % [def.display_name, slot])
			seen.append(look)


# The tube on the ball shows the sign alone, not the sheet it is cut from.
func _sign_cut_from_a_sheet() -> void:
	var sheet := PlaceholderTexture2D.new()
	sheet.size = Vector2(200, 100)
	check(BallLook.part_of(sheet) == Vector4(0, 0, 1, 1), "a picture of its own is shown whole")
	var cut := AtlasTexture.new()
	cut.atlas = sheet
	cut.region = Rect2(50, 25, 100, 50)
	check(BallLook.part_of(cut) == Vector4(0.25, 0.25, 0.5, 0.5), "a sign from a sheet is shown alone")


func _light_of_the_place() -> void:
	Kit.set_light(Color.WHITE, 1.0, 1.0, Color(0.5, 0.5, 0.5))
	var day := Kit.tint().get_luminance()
	Kit.set_light(Color.WHITE, 1.0, 0.0, Color(0.1, 0.1, 0.12))
	check(Kit.tint().get_luminance() < day * 0.7, "a sign is darker in the dark")
	Kit.reset_for_tests()


# On the flat, on a slope and on a wall, the cards on the ball are upright and lean to the camera, whatever way they turn.
func _the_cards_face_the_camera() -> void:
	var cam := Basis(Vector3.RIGHT, -0.3)
	for bank: Basis in [Basis.IDENTITY, Basis(Vector3.BACK, 0.5), Basis(Vector3.BACK, PI / 2.0), Basis(Vector3.RIGHT, -PI / 2.0)]:
		for turn: float in [0.0, 0.4, 1.4, 2.6]:
			var aim := Basis(Vector3.UP, turn)
			var level := BallLook.level_of(bank * aim, bank)
			var lean := BallLook.lean_of(level, cam, 0.0)
			check(level.is_equal_approx(aim), "a ring lying on a wall leaves the lamps upright")
			check(absf(lean + 0.3) < 0.001, "the lamps lean to the camera, turned aside by %.1f" % turn)
	check(is_equal_approx(BallLook.lean_of(Basis(Vector3.UP, PI), cam, -0.2), -0.2), "with their back to the camera they keep their lean")
