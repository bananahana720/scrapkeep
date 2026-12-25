extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const MetTools := preload("res://src/ui/met_tools.gd")
const AimReticle := preload("res://src/ui/aim_reticle.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const FieldNotes := preload("res://src/ui/field_notes.gd")
const Palette := preload("res://src/core/palette.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const DashLook := preload("res://src/ui/instruments/dash_look.gd")

# The skill bar's HUD (design-v3/SKILL-BAR.md sections 5 and 10, unit B2), on the real game:
#   - the bar draws three numbered slots and two chips at 0.75 scale, 24 px right of slot 3, and
#     the chain counter hangs from the end of the pipe;
#   - the gun in hand and a tool at work are drawn differently on the dash (instruments/tool_face.gd);
#   - a refused pick shakes the slot 3 px and flashes slate; a loaded
#     line skill wears the hook badge on slot 3;
#   - the ring round the sight sweeps 270 degrees clockwise round a gap at six o'clock and shows only
#     how long the big one still runs; whether it is ready stands on its disc in the row;
#   - the Q prompt follows LEGIBILITY's rules: first full meter of a run, retired after 3 uses,
#     back after a refused press and after 90 s unused;
#   - during the set piece the tools are put away;
#   - Q does nothing on the pause menu and X held 0.6 s only asks;
#   - the field notes retire the special row and add select and ultimate;
#   - with a full meter in a fight the HUD reads 25 words or fewer.

const FIGHT_BUDGET := 25


# A stand-in for B3's UltimateMeter: only what ability_state.ultimate() reads.
class FakeMeter:
	extends RefCounted
	var value := 0.0
	var locked := false

	func fraction() -> float:
		return clampf(value, 0.0, 1.0)

	func full() -> bool:
		return value >= 1.0


class _Nobody:
	func discovered(_id: String) -> bool:
		return false

	func mark_discovered(_id: String) -> void:
		pass


var _game
var _failures := 0
var _phase := "boot"
var _wait := 0
var _quits := 0


func _initialize() -> void:
	# One physics tick a frame, as on an idle box: a loaded box otherwise packs several ticks into one
	# frame and the frame-paced checks drift (w33 gate, red only under load). The game just runs slower.
	Engine.max_physics_steps_per_frame = 1
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_wait += 1
	match _phase:
		"boot":
			_game.ctx.calm = true
			_game.player.source = Intent.Scripted.new()
			_game.flow.press_start()
			_game.flow.choose_class(0)
			_phase = "play"
			_wait = 0
		"play":
			if _wait < 10:
				return false
			_meet_the_row()
			_check_layout()
			_check_looks()
			_check_refusal()
			_check_meter_static()
			_check_meter_live()
			_check_prompt()
			_check_fight_words()
			_check_picked_joins()
			_check_set_piece()
			_check_notes()
			_phase = "pause"
			_wait = 0
		"pause":
			if _wait == 1:
				_open_pause()
			if _wait == 6:
				_check_pause()
				print("ui_skill_bar_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
				quit(0 if _failures == 0 else 1)
				return true
	return false


func _bar() -> AbilityBar:
	return _game.hud.ability_bar


# A new player's row fills as the tools are met; these checks are about the whole row.
func _meet_the_row() -> void:
	for slot in ["weapon", "special", "line", "movement", "smash", "active_scrap_rocket"]:
		_game.hud.key_glyphs.profile.mark_discovered(MetTools.KEY + slot)
	_refresh()


func _check_layout() -> void:
	var bar = _bar()
	var rects: Dictionary = bar.slot_rects()
	var order: Array = bar.slots.map(func(e): return e.get("slot", ""))
	var w: Rect2 = rects.get("weapon", Rect2())
	var s: Rect2 = rects.get("special", Rect2())
	var l: Rect2 = rects.get("line", Rect2())
	var m: Rect2 = rects.get("movement", Rect2())
	var k: Rect2 = rects.get("smash", Rect2())
	# Re-pinned 2026-10-24 (#445, actives on by default): the racked active's chip follows the
	# Ctrl chip, one more chip at the bar's end, keyed by its id.
	var f: Rect2 = rects.get("active_scrap_rocket", Rect2())
	var chip := AbilityBar.SLOT * AbilityBar.CHIP_SCALE
	var size_ok: bool = absf(AbilityBar.bar_size(6).x - f.end.x) < 0.5 and is_equal_approx(f.size.x, chip) and f.position.x > k.end.x
	_report("bar shape", order.slice(0, 5) == ["weapon", "special", "line", "movement", "smash"] and bar.slots.size() == 6
			and String(bar.slots[5].get("id", "")) == "active_scrap_rocket" and w.size.x == AbilityBar.SLOT
			and l.size.x == AbilityBar.SLOT and is_equal_approx(m.size.x, chip) and is_equal_approx(k.size.x, chip)
			and absf(m.position.x - l.end.x - AbilityBar.CHIP_GAP) < 0.5 and w.end.x < s.position.x and s.end.x < l.position.x
			and size_ok,
		"order %s; slot %.0f px, chip %.0f px, chip gap %.0f px, bar width %.0f vs last chip edge %.0f"
			% [order, w.size.x, m.size.x, m.position.x - l.end.x, AbilityBar.bar_size(6).x, f.end.x])
	var keys: Array = bar.slots.map(func(e): return e["key"])
	# A prompt on screen hides its key on the bar; read it bare.
	var none: Array[String] = []
	var source: Callable = bar.hidden_source
	bar.hidden_source = Callable()
	bar.hide_keys(none)
	# The slam's key is written once the ball has been in the air for a moment.
	bar._physics_process(AbilityBar.SLAM_WRITE_S)
	var bare: PackedStringArray = bar.drawn_words()
	bar.hidden_source = func() -> Array[String]:
		var ctrl: Array[String] = ["key_ctrl"]
		return ctrl
	var hidden: PackedStringArray = bar.drawn_words()
	bar.hidden_source = source
	_report("bar keys", keys == ["key_1", "key_2", "key_3", "key_rmb", "key_ctrl", "key_f"]
			and bare == PackedStringArray(["1", "2", "3", "Ctrl", "F"]) and hidden == PackedStringArray(["1", "2", "3", "F"]),
		"keys %s, words %s, with a live Ctrl prompt %s" % [keys, bare, hidden])
	var chain: Control = _game.hud.chain_counter
	var pipe: Rect2 = _game.hud.instrument_display.tools_rect()
	_report("the chain hangs from the end of the pipe, right of every tool", pipe.has_area() and is_equal_approx(chain.position.x, pipe.end.x),
		"chain at x %.0f, the pipe ends at %.0f" % [chain.position.x, pipe.end.x])


# The gun in hand and a tool at work are two things on the dash: a cradle, and burning glass.
func _check_looks() -> void:
	var base := {"slot": "special", "id": "x", "icon": "ab_sable_special", "key": "key_2", "cooldown_frac": 0.0,
		"charges": 1, "max_charges": 1, "number": 2, "group": "bar", "select_left": 1.0}
	var marks := {}
	for look: Array in [["plain", "ready", false], ["picked", "ready", true], ["active", "active", false], ["both", "active", true]]:
		var entry: Dictionary = base.duplicate()
		entry.merge({"state": look[1], "selected": look[2]})
		var reading := Reading.new()
		reading.set_tools([entry], AbilityBar.usable, _bar().charge_sections)
		marks[look[0]] = {"tool": reading.tools[0], "mark": ToolFace.mark(reading.tools[0])}
	_report("selected reads", marks["picked"].tool.picked and marks["both"].tool.picked and not marks["active"].tool.picked, "the gun in hand has the cradle")
	_report("active reads", marks["active"].tool.state == Reading.WORKING and marks["both"].tool.state == Reading.WORKING and marks["picked"].tool.state == Reading.READY, "a tool at work burns")
	var seen := {}
	for look: String in marks:
		seen[marks[look].mark] = true
	_report("selected and active distinct", seen.size() == 4, "%d different drawings of four" % seen.size())


func _check_refusal() -> void:
	var bar = _bar()
	bar.step(1.0)
	var events = _game.events
	_game.player.intent.slot_pick = 2
	events.verb_failed.emit("select", "cooling", Vector3.ZERO)
	_game.player.intent.slot_pick = -1
	var widest := 0.0
	for i in 8:
		bar.step(0.01)
		widest = maxf(widest, absf(bar.shake_offset("line").x))
	var flash: Color = bar.flash_color("line")
	var other: float = bar.shake_offset("special").length()
	_report("refused pick", widest > 1.0 and widest <= AbilityBar.SHAKE + 0.01 and Color(flash, 1.0).is_equal_approx(Palette.SLATE)
			and flash.a > 0.0 and other == 0.0,
		"slot 3 shook %.1f px (cap %.0f), flash %s, slot 2 still"
			% [widest, AbilityBar.SHAKE, flash.to_html()])
	bar.step(1.0)
	_report("refusal ends", bar.shake_offset("line") == Vector2.ZERO and bar.flash_color("line").a == 0.0, "after 1 s the slot is still")
	bar.line_loaded = true
	var badge: bool = bar.badge_shown()
	bar.line_loaded = false
	_report("hook badge", badge and not bar.badge_shown(), "a loaded line skill wears the badge on slot 3")


func _check_meter_static() -> void:
	var span: Vector2 = AimReticle.meter_span(1.0)
	var half: Vector2 = AimReticle.meter_span(0.5)
	var gap_mid := fposmod((span.x + span.y) * 0.5 + PI, TAU)
	_report("arc geometry", is_equal_approx(AimReticle.meter_radius(), AimReticle.GAUGE_RING + 12.0) and AimReticle.METER_WIDTH == 4.0
			and is_equal_approx(span.y - span.x, TAU * 0.75) and absf(gap_mid - PI * 0.5) < 0.001 and is_equal_approx(half.y - half.x, TAU * 0.375)
			and half.x == span.x,
		"radius %.0f, width %.0f, sweep %.0f deg, gap centred at %.0f deg (90 is six o'clock), half fill %.0f deg"
			% [AimReticle.meter_radius(), AimReticle.METER_WIDTH, rad_to_deg(span.y - span.x), rad_to_deg(gap_mid), rad_to_deg(half.y - half.x)])
	var rivet := Color("b77843")
	var mint := Palette.live()
	var fill_rivet: Color = AimReticle.meter_fill_color(rivet)
	var fill_sable: Color = AimReticle.meter_fill_color(mint)
	_report("arc colours", fill_rivet == rivet and fill_sable != mint and fill_sable == Palette.SAND.lightened(0.25),
		"fill %s for copper, %s for the mint class" % [fill_rivet.to_html(false), fill_sable.to_html(false)])


# The big one is a tool of the row: dark while it fills, cream when it is ready, and the ring round the
# sight runs only while it works.
func _check_meter_live() -> void:
	var reticle = _game.hud.reticle
	var profile = _game.hud.key_glyphs.profile
	_refresh()
	_report("a big one nobody has met is not on the row", _big() == {}, "%s" % [_big()])
	profile.mark_discovered(MetTools.KEY + "ultimate")
	var meter := FakeMeter.new()
	meter.value = 0.4
	_game.player.abilities.meter = meter
	_refresh()
	var part := _big()
	meter.value = 1.0
	_refresh()
	var full := _big()
	_report("the disc fills", part.get("state") == "cooling" and is_equal_approx(_bar().charge_sections(part)[0], 0.4) and full.get("state") == "ready",
		"at 0.4: %s; full: %s" % [part, full])
	_report("no ring round the sight while it fills or waits", reticle.meter == 0.0 and not reticle.meter_active, "ring %.2f" % reticle.meter)


func _big() -> Dictionary:
	for entry in _bar().slots:
		if AbilityBar.slot_name(entry) == "ultimate":
			return entry
	return {}


func _check_prompt() -> void:
	var glyphs = _game.hud.key_glyphs
	var view := {"ready": {"haul": false, "interact": false, "jump": false, "harpoon": false, "boost": false, "ultimate": true},
		"jump_possible": false, "line": "", "charging": false, "mounted": false, "airborne": false, "winching": false,
		"points": {}}
	var profile = glyphs.profile
	glyphs.new_run()
	# A profile that has never fired the ultimate meets its prompt outside a fight (pass E): a live
	# fight holds the first full meter's prompt, and the prompt shows once the fight lets go.
	var unused: bool = profile.uses("ultimate") == 0
	view["fight"] = true
	glyphs.step(0.016, view)
	var held: bool = not "ultimate" in glyphs.shown_verbs()
	view.erase("fight")
	glyphs.step(0.016, view)
	var first: bool = "ultimate" in glyphs.shown_verbs()
	_report("a first ultimate prompt waits out a fight", unused and held and first, "unused %s, held %s, after %s" % [unused, held, first])
	var word: String = glyphs.shown[0]["word"] if first else ""
	for i in KeyGlyphs.RETIRE_AFTER["ultimate"]:
		profile.add_use("ultimate")
	glyphs.step(KeyGlyphs.FAIL_RETURN + 0.1, view)
	glyphs.step(0.016, view)
	var retired: bool = not "ultimate" in glyphs.shown_verbs()
	glyphs.returned("ultimate")
	glyphs.step(0.016, view)
	var back: bool = "ultimate" in glyphs.shown_verbs()
	glyphs.step(KeyGlyphs.FAIL_RETURN + 0.1, view)
	glyphs.step(0.016, view)
	var gone: bool = not "ultimate" in glyphs.shown_verbs()
	view["ready"]["ultimate"] = false
	glyphs.step(KeyGlyphs.IDLE_RETURN + 0.1, view)
	view["ready"]["ultimate"] = true
	glyphs.step(0.016, view)
	var idle: bool = "ultimate" in glyphs.shown_verbs()
	_report("Q prompt rules", first and word == "ULTIMATE" and retired and back and gone and idle and KeyGlyphs.glyph_of("ultimate") == "key_q",
		"first full meter %s (word %s), retired after 3 uses %s, back on a refusal %s, gone again %s, back after 90 s %s"
			% [first, word, retired, back, gone, idle])
	glyphs.new_run()


func _check_fight_words() -> void:
	var meter = _game.player.abilities.meter
	meter.value = 1.0
	_refresh()
	_game.hud.key_glyphs.step(0.016, KeyGlyphs.view_of(_game.player))
	_refresh()
	var seen: Dictionary = WordBudget.count(_game.hud)
	print("  fight words: %s" % " | ".join(seen["items"].map(func(i): return "%s %d \"%s\"" % [i["node"], i["words"], i["text"]])))
	_report("fight budget", seen["hud"] <= FIGHT_BUDGET, "%d HUD words with a full meter (budget %d)" % [seen["hud"], FIGHT_BUDGET])


# A tool nobody has met is not on the dash, until it is picked: then one sees what is in hand.
func _check_picked_joins() -> void:
	var met := MetTools.new()
	met.setup(_Nobody.new(), null, Callable())
	var row := func(picked: bool) -> Array:
		return [{"id": "w", "slot": "weapon", "state": "ready", "charges": 1, "selected": not picked},
			{"id": "x", "slot": "special", "state": "ready", "charges": 1, "selected": picked}]
	var before: int = met.known(row.call(false)).size()
	var during: Array = met.known(row.call(true)).map(func(e): return e.slot)
	_report("a picked tool joins the dash", before == 0 and during == ["special"], "%d tools before the pick, %s with it" % [before, during])


func _check_set_piece() -> void:
	var meter = _game.player.abilities.meter
	var before := _tools_shown()
	meter.locked = true
	_refresh()
	var during := _tools_shown()
	var lit: Array = _game.hud.instrument_display.reading.tools.filter(func(tool): return tool.is_lit()).map(func(tool): return tool.slot)
	meter.locked = false
	meter.value = 0.0
	_refresh()
	var after := _tools_shown()
	# None of the tools answers during a set piece, so none burns but the one at work. All stay where they are.
	_report("every tool stays during a set piece, and only the big one burns", before > 0 and during == before and lit == ["ultimate"] and after == before,
		"%d tools on the dash before, %d during the set piece, %d after, lit %s" % [before, during, after, lit])
	_game.player.abilities.meter = null
	_refresh()


func _check_notes() -> void:
	var verbs: Array = FieldNotes.VERB_ROWS.map(func(r): return r[0])
	var rows := {}
	for r in FieldNotes.VERB_ROWS:
		rows[r[0]] = r[1]
	var menu: String = ""
	for r in FieldNotes.MENU_ROWS:
		if String(r["keys"]).begins_with("P"):
			menu = r["does"]
	_report("field notes", not "special" in verbs and "select" in verbs and "ultimate" in verbs
			and String(rows.get("fire", "")).contains("picked") and String(rows.get("harpoon", "")).contains("line skill loaded")
			and menu.contains("X (twice)"),
		"verbs %s; pause row \"%s\"" % [verbs, menu])


# Two bars and the reticle in a fixed 1920x1080 SubViewport, so the window's size never
# changes the frame: bar A has slot 2 selected and ready, bar B has slot 2 active with slot 1
# selected; the reticle shows the gauge and the meter both full.
func _tools_shown() -> int:
	# The ball's own tube comes first, the dash a frame later.
	for i in 3:
		_game.hud.instrument_display.call("_process", 0.1)
	var shown := 0
	for node in _game.hud.instrument_display.find_children("*", "Node2D", true, false):
		shown += int(node is DashLook.Hanger and node.is_visible_in_tree() and not node.is_queued_for_deletion())
	return shown


func _open_pause() -> void:
	var menu = _game.get_node("PauseMenu")
	menu.quit_chosen.connect(func(): _quits += 1)
	menu.open()


func _key(code: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	root.push_input(event)


func _check_pause() -> void:
	var menu = _game.get_node("PauseMenu")
	var open_before: bool = menu.is_open()
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	var q_quit := _quits
	_key(KEY_X, true)
	menu.step_arm(0.6)
	var echo := InputEventKey.new()
	echo.physical_keycode = KEY_X
	echo.keycode = KEY_X
	echo.pressed = true
	echo.echo = true
	root.push_input(echo)
	_key(KEY_X, false)
	_report("pause quit", open_before and q_quit == 0 and _quits == 0 and menu.armed() == "quit" and menu.row("quit").key == "key_x",
		"Q quit %d; X held 0.6 s with its echo: quits %d, armed '%s'" % [q_quit, _quits, menu.armed()])
	menu.step_arm(menu.ARM_SECONDS)


# One HUD tick: the bar and the reticle read the record now.
func _refresh() -> void:
	_game.hud._process(0.0)
