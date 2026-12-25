extends SceneTree

const Needle := preload("res://src/ui/instruments/needle.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const Meaning := preload("res://src/ui/instruments/tool_meaning.gd")
const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const BallLook := preload("res://src/ui/instruments/ball_look.gd")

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
	_rest_and_motion()
	_tool_states()
	_one_tool_answers()
	_the_tool_of_the_moment()
	_tubes_warm_up()
	_sign_cut_from_a_sheet()
	_light_of_the_place()
	print("instrument_reading_test: ", "PASS" if _failed == 0 else "FAIL %d" % _failed)
	quit(0 if _failed == 0 else 1)


func _entry(slot: String, state := "ready", cooldown := 0.0) -> Dictionary:
	return {"id": slot, "slot": slot, "icon": "", "key": "key_1", "cooldown_frac": cooldown, "charges": 1 if state == "ready" else 0,
		"max_charges": 1, "state": state}


func _tell(reading: Reading, entries: Array) -> void:
	reading.set_tools(entries, func(e: Dictionary) -> bool: return e["state"] in ["ready", "active"],
		func(_e: Dictionary) -> Array[float]: return [] as Array[float])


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
		reading.set_health(1.0, 1.0, false, Vector2.ZERO, 0.0)
		reading.set_health(0.8, 1.0, false, Vector2.ZERO, 0.0)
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
	held.set_health(1.0, 1.0, false, Vector2.ZERO, 0.0)
	_tell(held, [_entry("weapon")])
	for i in 90:
		held.step(1.0 / 90.0, false)
	check(held.tools[0].fit == 0.0, "nothing is bolted on while the ball flies")
	var old_run := Reading.new()
	_tell(old_run, [_entry("weapon"), _entry("line"), _entry("special")])
	check(old_run.tools.all(func(t: Reading.Tool) -> bool: return t.fit == 1.0), "an old run finds its tools in place")


func _glass_cracks_and_is_replaced() -> void:
	var reading := Reading.new()
	reading.set_health(1.0, 1.0, false, Vector2.ZERO, 0.0)
	check(reading.crack == 0.0, "a whole hull has whole glass")
	reading.set_health(0.2, 1.0, true, Vector2.ZERO, 0.0)
	var worst := reading.crack
	check(worst > 0.6, "little health, broken glass")
	reading.set_health(0.4, 1.0, false, Vector2.ZERO, 0.0)
	check(reading.crack == worst, "slow mending does not mend glass")
	reading.set_health(1.0, 1.0, false, Vector2.ZERO, 0.8)
	check(is_equal_approx(reading.crack, Reading.SCAR), "a whole hull keeps a scar in the glass")
	reading.reset()
	reading.set_health(1.0, 1.0, false, Vector2.ZERO, 0.0)
	check(reading.crack == 0.0, "a new start brings new glass")


func _the_tool_of_the_moment() -> void:
	for hz: int in [60, 90, 120]:
		var reading := Reading.new()
		reading.dims = true
		reading.set_health(1.0, 1.0, false, Vector2.ZERO, 0.0)
		_tell(reading, [_entry("weapon"), _entry("line"), _entry("special")])
		for i in hz * 8:
			reading.step(1.0 / hz, true)
		check(reading.focus_there < 0.02 and reading.wake < 0.5, "with nothing to say the ball is bare and the dash sleeps at %d Hz" % hz)
		_tell(reading, [_entry("weapon"), _entry("line", "cooling", 1.0), _entry("special")])
		for i in hz / 2:
			reading.step(1.0 / hz, true)
		check(reading.focus != null and reading.focus.slot == "line" and reading.focus_there > 0.9, "the tool that has just run out is the one shown at %d Hz" % hz)
		check(reading.wake > 0.9, "and the dash wakes at %d Hz" % hz)
		reading.ask("special")
		reading.step(1.0 / hz, true)
		check(reading.focus.slot == "special", "what the world asks for goes first")
		reading.ask("")
		for i in hz * 8:
			reading.step(1.0 / hz, true)
		check(reading.focus_there < 0.02 and reading.wake < 0.5, "then it is quiet again at %d Hz" % hz)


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
	said.step(false, true)
	check(said.picture(smash, false) == Meaning.BRAKE and said.key(smash, Meaning.BRAKE) == "key_ctrl", "on the ground Ctrl brakes")
	said.step(false, false)
	check(said.key(smash, said.picture(smash, false)) == "", "in the air without a slam no key is named")
	said.step(true, false)
	check(said.picture(smash, false) == Meaning.SLAM and said.key(smash, Meaning.SLAM) == "key_ctrl", "in the air Ctrl slams")
	check(said.picture(smash, true) == Meaning.REEL, "on a line it reels in")
	check(said.key(smash, Meaning.REEL) != "key_ctrl", "the reel has its own key")
	var line := _entry("line")
	line["icon"] = "ab_tarn_line"
	check(said.picture(line, false) == Meaning.HOOK, "the hook is a claw on a line, not an anchor")
	var shift := _entry("movement")
	shift["icon"] = "ab_sable_move"
	check(said.picture(shift, false) == Meaning.GO, "the anchor never stands for Shift")
	shift["icon"] = "ab_rivet_move"
	check(said.picture(shift, false) == "", "a sprint keeps its own picture")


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
	check(Kit.from_args([Kit.ARG + "mast"]) == Kit.MAST and Kit.from_args([Kit.ARG + "x"]) == Kit.TODAY, "the switch knows its looks")
	Kit.reset_for_tests()
