extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const ToolTries := preload("res://src/ui/tool_tries.gd")
const T := preload("res://tests/support/t.gd")

# smoke: timeout=420s
# What a new player's tools do is shown at their first use (tool_tries.gd):
#   - the key and the picture stand on a machine the rack reaches, and on the place the hook would bite for the line;
#   - the first use says beside the ball what it did, in four words at most, and only once;
#   - nothing of it before half a minute, under a warning or for who has won a run, and a lost one is none;
#   - an answer that a warning kept back follows it, and in a Warden's fight it comes too;
#   - a key that stood there its whole time never comes back, in a new run neither;
#   - the tool in hand has the trigger under it in the row, the others their number;
#   - no line asks for the key of a tool that is dark, and the ring of a dark tool gives way to red (hurt_mark.gd);
#   - none of it slows or turns the ball.
#
#   --plant-early    the half minute is not waited for
#   --plant-warned   a warning is not looked at
#   --plant-again    the first use is not counted

# The three a player can choose.
const PILOTS := ["pylon_engineer", "runner_gunner", "remembered_cannon"]
const START := Vector3(0.0, 401.5, 0.0)

var _t := T.new("tool_first_use_test")
var _game
var _player
var _profile
var _source := Intent.Scripted.new()
var _saves := 0
var _dark_ticks := 0
var _dark_keys := []
# The ball is fast and stays where it is. One that stands is shown the way out by a rule of its own (stop_warning.gd).
var _rolling := false


func _initialize() -> void:
	_run.call_deferred()


func _plant(flag: String, was: String, now: String) -> void:
	if not T.plant_active(flag):
		return
	var script: GDScript = ToolTries
	_t.check("the plant finds its place", script.source_code.contains(was))
	script.source_code = script.source_code.replace(was, now)
	script.reload()


func _run() -> void:
	_plant("--plant-early", "game.run.run_time >= EARLIEST and ", "")
	_plant("--plant-warned", " \\\n\t\tand not game.hud.key_glyphs.warned() and not LandingBook.due_soon()", "")
	_plant("--plant-again", "profile.uses(DID + id) > 0 or ", "")
	_words()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = _source
	_profile = _game.hud.profile
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	Glyphs.device = "kbm"
	for hz in [60, 90, 120] if not T.plant_active("--short") else []:
		Engine.physics_ticks_per_second = hz
		await _rack(hz)
		await _gives_way(hz)
		await _line(hz)
		for id: String in PILOTS:
			await _special(id, hz)
	Engine.physics_ticks_per_second = 90
	for id: String in PILOTS.slice(1):
		await _own_words(id)
	await _quiet()
	await _once()
	await _row()
	await _won()
	_t.eq("no line ever asked for the key of a dark tool", _dark_keys, [])
	_game.free()
	quit(_t.verdict())


func _words() -> void:
	var rows: Array = ActiveDefs.ROWS.values() + AbilityState.ABILITIES.values().filter(func(row): return row.has("did"))
	_t.check("every rack tool says what it did, and from where it reaches", ActiveDefs.ROWS.values().all(func(row): return row.has("did") and row.has("near")))
	for row in rows:
		for words: String in row["did"].values() if row["did"] is Dictionary else [row["did"]]:
			_t.check("four words at most: %s" % words, words != "" and words.split(" ").size() <= 4)
	for id: String in PILOTS:
		var def = ClassDef.by_id(id)
		for tool in [["weapon", def.weapon_id], ["special", def.special_id], ["line", def.line_id]]:
			_t.check("%s: the %s says it too" % [id, tool[0]], ["body", "world"].all(func(on): return ToolTries.words_of(tool[0], tool[1], on) != ""))


func _hush() -> void:
	var bubble = _game.get_node("Workshop").bubble
	if bubble.greeting():
		bubble.hush()
	var busy = _game.ctx.screen_busy
	busy.claim("test", busy.Rank.VICTORY)
	busy.done("test")
	busy.drop_all()


# A new save in which only the keys everybody begins with are learned.
func _new_run(seconds := 31.0, pilot := "pylon_engineer") -> void:
	_source.hold = {}
	_game.flow.show_title()
	_t.check("the run starts with " + pilot, _game.flow.launch_from_title(ClassDef.by_id(pilot)) and _game.run.class_id() == pilot, _game.run.class_id())
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	_game.combat.actives.rack(ActiveDefs.STARTER)
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	_player.abilities.refill()
	_player.abilities.snap_back()
	for i in 2 * Engine.physics_ticks_per_second:
		_hush()
		await physics_frame
	_saves += 1
	_profile.path = "user://tool_first_use_test_%d.json" % _saves
	DirAccess.remove_absolute(_profile.path)
	_profile.glyph_uses = {"roll": 99, "slam": 99, "plate": 99}
	for verb: String in KeyGlyphs.RETIRE_AFTER:
		_profile.glyph_uses[verb] = 99
	_game.hud.key_glyphs.new_run()
	_game.run.run_time = seconds


func _machine(at: Vector3) -> Node3D:
	var enemy: Node3D = _game.combat.spawn_enemy("chaser", at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _keys() -> Array:
	var keys = _game.hud.key_glyphs
	return keys.shown_glyphs() if keys.shown_prompts().any(func(id): return id.begins_with(ToolTries.KEY)) else []


func _said() -> PackedStringArray:
	var keys = _game.hud.key_glyphs
	return keys.drawn_words() if KeyGlyphs.ANSWER in keys.shown_prompts() else PackedStringArray()


func _said_at() -> Vector3:
	return _game.hud.key_glyphs.prompt_point(KeyGlyphs.ANSWER)


# Whether `what` was true at any tick of these seconds, or for `first` at which it first was.
func _seen(what: Callable, seconds: float, first := false) -> bool:
	var seen := false
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		_hush()
		if _rolling:
			_player.reset_to(START, Vector3(0.0, 0.0, -12.0))
		await physics_frame
		_watch_keys()
		seen = seen or what.call()
		if seen and first:
			return true
	return seen


# In all of this test: no line at the ball or out there asks for a tool's key for three ticks while the card of that tool
# is dark. Held against the cards, that is what the player sees.
func _watch_keys() -> void:
	var dark := {}
	for entry in _game.hud.ability_bar.slots:
		dark[entry["key"]] = not AbilityBar.usable(entry)
	var bad: Array = _game.hud.key_glyphs.shown_glyphs().filter(func(key): return dark.get(key, false))
	_dark_ticks = _dark_ticks + 1 if not bad.is_empty() else 0
	if _dark_ticks == 3:
		_dark_keys.append("%s with %s" % [bad, _said()])


# The ring of a dark tool and the red of a blow on one place: the ring goes, and comes back when the red is gone.
func _gives_way(hz: int) -> void:
	await _new_run()
	_game.combat.actives.rack(ActiveDefs.STARTER)
	_game.combat.actives.charges = 1
	var display = _game.hud.instrument_display
	var there := func() -> bool: return display.key_there()["there"] > 0.8
	await _press({"active_pressed": true})
	await _seen(there, 1.0)
	await _press({"active_pressed": true})
	_t.check("%d Hz: pressed again too early, the ring stands at the ball" % hz, await _seen(there, 0.6, true), str(display.key_there()))
	var ball: Vector3 = _player.shown_position()
	var mark = _game.hud.hurt_mark
	for i in 24:
		mark.clear()
		mark.take({"hull": 12.0, "side": ball + Vector3(0.0, 0.0, 9.0).rotated(Vector3.UP, TAU * i / 24.0), "source": "chaser", "marked": true})
		if mark.touches(display.key_there()["at"], 10.0):
			break
	_t.check("%d Hz: a blow lays its red on that place" % hz, mark.touches(display.key_there()["at"], 10.0))
	_t.check("%d Hz: the ring gives way" % hz, await _seen(func(): return display.key_there()["there"] < 0.05, 0.3, true), str(display.key_there()))
	mark.clear()
	_t.check("%d Hz: and is back once the red is gone" % hz, await _seen(there, 0.4, true), str(display.key_there()))


func _key_up() -> bool:
	return not _keys().is_empty()


func _answered() -> bool:
	return not _said().is_empty()


func _press(fields: Dictionary) -> void:
	_source.press = fields
	_hush()
	await physics_frame


func _rack(hz: int) -> void:
	await _new_run()
	_profile.glyph_uses[ToolTries.KEY + "line:bank_shot"] = 1
	_t.check("%d Hz: no machine, no key" % hz, not await _seen(_key_up, 1.0))
	var machine := _machine(START + Vector3(3.0, -0.5, 14.0))
	_t.check("%d Hz: one behind the ball neither" % hz, not await _seen(_key_up, 1.0))
	machine.global_position = START + Vector3(3.0, -0.5, -14.0)
	_t.check("%d Hz: one ahead has the key on it" % hz, await _seen(_key_up, 1.5, true))
	_t.eq("%d Hz: it is the rack's" % hz, _keys(), ["key_f"])
	var id := ToolTries.KEY + "active:" + ActiveDefs.STARTER
	_t.check("%d Hz: it stands at the machine" % hz, get_nodes_in_group("enemy").any(func(one):
		return _game.hud.key_glyphs.prompt_point(id).distance_to(one.global_position) < 1.5),
		"key at %s, machine at %s" % [_game.hud.key_glyphs.prompt_point(id), machine.global_position if is_instance_valid(machine) else "gone"])
	_hush()
	await physics_frame
	_hush()
	await process_frame
	await process_frame
	_t.check("%d Hz: with the tool's picture" % hz, _game.hud.key_glyphs.shows_tool_picture())
	var stood: Vector3 = machine.global_position
	machine.free()
	machine = _machine(stood)
	_t.check("%d Hz: that machine gone, the key goes to the next one" % hz, await _seen(_key_up, 1.0, true)
		and _game.hud.key_glyphs.prompt_point(id).distance_to(machine.global_position) < 1.5)
	_player.set_velocity_now(Vector3(0.0, 0.0, -9.0), "test")
	await physics_frame
	var before: Vector3 = _player.state.velocity
	_game.combat.actives.charges = 1
	await _press({"active_pressed": true})
	_t.check("%d Hz: the ball rolls on" % hz, _player.state.velocity.distance_to(before) < 0.6, "%s, was %s" % [_player.state.velocity, before])
	_t.check("%d Hz: the first use says what it did" % hz, await _seen(_answered, 0.5, true))
	_t.check("%d Hz: in its own words" % hz, "Rockets chase machines" in _said(), str(_said()))
	_t.check("%d Hz: the key on the machine is gone" % hz, _keys().is_empty())
	_t.eq("%d Hz: the rack is empty now, so the words stand there without its key" % hz, [_game.combat.actives.ready(), _game.hud.key_glyphs.shown_glyphs()], [false, []])
	await _seen(_answered, 3.5)
	_t.check("%d Hz: and the words go" % hz, not _answered())
	_game.combat.actives.rack(ActiveDefs.STARTER)
	await _press({"active_pressed": true})
	_t.check("%d Hz: the second use says nothing, and the key stays away" % hz, not await _seen(func(): return _answered() or _key_up(), 2.0))
	if is_instance_valid(machine):
		machine.free()


func _line(hz: int) -> void:
	await _new_run()
	var block := _block(START + Vector3(0.0, 4.0, -16.0))
	_t.check("%d Hz: a place to hook has the key" % hz, await _seen(_key_up, 2.0, true), str(_player.kit.aim))
	_t.eq("%d Hz: it is the line tool's number" % hz, _keys(), ["key_3"])
	await _press({"slot_pick": 2})
	_t.eq("%d Hz: the number alone loads it, with the gun in hand" % hz, [_game.combat.line_load().get("id", ""), _player.abilities.selected], ["bank_shot", "weapon"])
	_t.check("%d Hz: loaded, it asks for the hook at the place where it bites" % hz,
		await _seen(_answered, 0.3, true) and ToolTries.asked_of("bank_shot") in _said() and _said_at().distance_to(_player.kit.aim["point"]) < 1.0, str(_said()))
	_t.check("%d Hz: and the cone shows where that would fling the ball" % hz, _player.indicator.shapes.has("bank"))
	_t.eq("%d Hz: with the hook's key" % hz, _game.hud.key_glyphs.shown_glyphs(), ["key_rmb"])
	var kept := {}
	var lost := 0
	for i in hz:
		var away: bool = i % (hz / 2) < 3
		block.position.y = (504.0 if away else 4.0) + START.y
		await _seen(func(): return false, 1.0 / hz)
		lost += int(not _player.kit.aim.get("point", Vector3.INF).is_finite() or not _player.verb_ready("harpoon"))
		kept[[_said(), _game.hud.key_glyphs.shown_glyphs()]] = true
	_t.check("%d Hz: aim lost for three ticks, the words and the key stay" % hz, lost > 0 and kept.size() == 1, "%d ticks lost, %s" % [lost, kept.keys()])
	block.position.y += 500.0
	_t.check("%d Hz: with nothing in reach it says what can be hooked" % hz,
		await _seen(func(): return ToolTries.LOADED in _said(), 1.0, true) and not _game.hud.key_glyphs.on_thing(KeyGlyphs.ANSWER), str(_said()))
	_t.check("%d Hz: and no cone" % hz, not _player.indicator.shapes.has("bank"))
	block.position.y -= 500.0
	_t.check("%d Hz: and the place again" % hz, await _seen(func(): return ToolTries.asked_of("bank_shot") in _said(), 0.5, true), str(_said()))
	await _press({"harpoon_pressed": true})
	_t.check("%d Hz: the throw says that it flings the ball" % hz,
		await _seen(func(): return "Flings you off it" in _said(), 1.5, true), str(_said()))
	block.free()


# The special comes when enough machines stand inside its reach, and by the way a player takes: pick it, then fire.
func _special(pilot: String, hz: int) -> void:
	var at := "%s, %d Hz: " % [pilot, hz]
	await _new_run(31.0, pilot)
	var id: String = _player.abilities.id_of("special")
	_profile.glyph_uses[ToolTries.KEY + "active:" + ActiveDefs.STARTER] = 1
	_profile.glyph_uses[ToolTries.KEY + "line:" + _player.abilities.id_of("line")] = 1
	var reach: float = _game.combat.special_reach()
	var machines: Array[Node3D] = [_machine(START + Vector3(0.0, -0.5, -reach - 6.0)), _machine(START + Vector3(1.5, -0.5, -reach - 6.0))]
	_t.check(at + "two machines out of its reach show no key", reach > 3.0 and not await _seen(_key_up, 1.0), "%.1f m" % reach)
	_t.check(at + "and the row has no number for it yet", not _game.hud.ability_bar.met_tools.met("special") if "met_tools" in _game.hud.ability_bar else true)
	if AbilityState.ABILITIES[id]["crowd"] > 1:
		machines[0].global_position = START + Vector3(0.0, -0.5, -reach * 0.7)
		_t.check(at + "one machine alone neither", not await _seen(_key_up, 1.0))
	for i in 2:
		machines[i].global_position = START + Vector3(1.5 * i, -0.5, -reach * 0.7)
	_t.check(at + "in the middle of them the key comes", await _seen(_key_up, 2.0, true))
	_t.eq(at + "it is its number", _keys(), ["key_2"])
	await _press({"slot_pick": 1})
	await _seen(_key_up, 0.1)
	_t.eq(at + "with the tool in hand the trigger", _keys(), ["key_lmb"])
	var struck := []
	var hears := func(enemy, _how, _much): if enemy in machines: struck.append(enemy)
	_game.events.enemy_struck.connect(hears)
	await _press({"fire_pressed": true, "fire_held": true})
	_t.check(at + "it says what it did", await _seen(func(): return ToolTries.words_of("special", id) in _said(), 1.5, true), str(_said()))
	_t.check(at + "a short press reaches them", await _seen(func(): return not struck.is_empty(), 3.0, true))
	_game.events.enemy_struck.disconnect(hears)
	for machine in machines:
		if is_instance_valid(machine):
			machine.free()


# The other two pilots' gun and line, each in its own words.
func _own_words(pilot: String) -> void:
	await _new_run(31.0, pilot)
	var gun: String = _player.abilities.id_of("weapon")
	await _press({"fire_pressed": true, "fire_held": true})
	_t.check(pilot + ": the gun", await _seen(func(): return ToolTries.words_of("weapon", gun) in _said(), 2.0, true), str(_said()))
	await _new_run(31.0, pilot)
	var line: String = _player.abilities.id_of("line")
	var block := _block(START + Vector3(0.0, 4.0, -16.0))
	_t.check(pilot + ": the line strikes a machine, so a wall alone has no key for it", not await _seen(_key_up, 1.5))
	await _press({"slot_pick": 2})
	_t.check(pilot + ": loaded at a wall it asks for a machine", await _seen(_answered, 0.3, true) and ToolTries.LOADED_PREY in _said(), str(_said()))
	await _waits(pilot, line)
	await _hook_along(pilot, "a wall")
	_t.check(pilot + ": the line on a wall", await _seen(func(): return ToolTries.words_of("line", line, "world") in _said(), 1.5, true), str(_said()))
	block.free()
	await _new_run(31.0, pilot)
	var machine := _machine(START + Vector3(0.0, 0.0, -14.0))
	# The key F is offered on a machine first; here it is known already.
	_profile.add_use(ToolTries.KEY + "active:" + ActiveDefs.STARTER)
	_t.check(pilot + ": on a machine the key comes", await _seen(func(): return _keys() == ["key_3"], 3.0, true), str(_keys()))
	await _press({"slot_pick": 2})
	_t.check(pilot + ": loaded, the machine says what the hook is for", await _seen(func(): return ToolTries.asked_of(line) in _said(), 1.0, true)
		and _said_at().distance_to(machine.global_position) < 4.0, str(_said()))
	await _hook_along(pilot, "a machine")
	_t.check(pilot + ": and then what it did", await _seen(func(): return ToolTries.words_of("line", line, "body") in _said(), 1.5, true), str(_said()))
	_t.eq(pilot + ": beside the key that set it off, not the number that would do nothing now", _game.hud.key_glyphs.shown_glyphs(), ["key_rmb"])
	if is_instance_valid(machine):
		machine.free()


# Right with the tool loaded. The Cannon's lane, drawn before, is the one that then fires.
func _hook_along(pilot: String, what: String) -> void:
	await _seen(func(): return false, 0.2)
	var drawn: Dictionary = _player.indicator.shapes.get("line", {}).duplicate()
	await _press({"harpoon_pressed": true})
	if pilot != "remembered_cannon":
		_t.check("%s: no lane is drawn at %s" % [pilot, what], drawn.is_empty(), str(drawn))
		return
	var fired: Dictionary = _game.combat.line_skill_row("cannon_lane_charge")["geometry"].call(1.0)
	_t.check("%s: at %s the lane drawn while loaded is the one that fires" % [pilot, what], not drawn.is_empty() and _player.kit.hooked
		and drawn["from"].distance_to(fired["from"]) < 1.0 and drawn["to"].distance_to(fired["to"]) < 1.5, "%s, fired %s" % [drawn, fired])


# It stays loaded until the next hook, lit and without a key of its own: the hook's key stands where the hook would bite,
# with this tool's picture as long as the hook would take it along. Its number again puts it away.
func _waits(pilot: String, line: String) -> void:
	await _seen(_answered, ToolTries.ASKED + 1.0)
	_t.check(pilot + ": the words beside the ball go after a while", not _answered(), str(_said()))
	var told := func() -> bool: return _line_tool().state == Reading.WORKING and _line_tool().key < 0.1
	_t.check(pilot + ": the tool stays loaded and has no key of its own", not _game.combat.line_load().is_empty()
		and not await _seen(func(): return not told.call(), 2.0), "%s %s" % [_line_tool().state, _line_tool().plate])
	_t.eq(pilot + ": and it is the tool beside the ball", _display().reading.focus.slot, "line")
	var hook_key := func() -> bool: return _game.hud.key_glyphs.shown_glyphs() == ["key_rmb"] and _game.hud.key_glyphs.on_thing("harpoon")
	_profile.glyph_uses["harpoon"] = KeyGlyphs.RETIRE_AFTER["harpoon"]
	_profile.glyph_uses[ToolTries.DID + line] = 1
	_t.check(pilot + ": for one who knows the hook its key stands there with the tool's picture", await _seen(func() -> bool:
		return hook_key.call() and _game.hud.key_glyphs.shows_tool_picture(), 1.5, true), str(_game.hud.key_glyphs.shown_glyphs()))
	_t.eq(pilot + ": a wall that would stop the ball has its ring, for the one whose tool pulls the ball", _player.indicator.shapes.has("rivet_arrival"), line == "line_drive")
	await _press({"slot_pick": 2})
	await _seen(func(): return false, 0.3)
	_t.check(pilot + ": the marks go with the load", not _player.indicator.shapes.has("rivet_arrival") and not _player.indicator.shapes.has("line"))
	_t.check(pilot + ": a second press puts it away, and nothing asks for the hook", _game.combat.line_load().is_empty() and not told.call()
		and not _answered() and _player.abilities.ready("line"), "%s %s" % [_said(), _line_tool().plate])
	_t.check(pilot + ": and the hook's key, known long since, is gone with it", not hook_key.call())
	_profile.glyph_uses.erase(ToolTries.DID + line)
	await _press({"slot_pick": 2})
	_t.eq(pilot + ": a third loads it again", _game.combat.line_load().get("id", ""), line)


func _display():
	return _game.hud.find_children("*", "", true, false).filter(func(node): return node.get("reading") is Reading)[0]


func _line_tool():
	return _display().reading.tools.filter(func(tool): return tool.slot == "line")[0]


func _block(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.0, 10.0, 2.0)
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at
	return body


func _quiet() -> void:
	await _new_run(10.0)
	var machine := _machine(START + Vector3(3.0, -0.5, -14.0))
	_t.check("nothing in the first half minute", not await _seen(_key_up, 2.0))
	await _press({"active_pressed": true})
	_t.check("a use says nothing then", not await _seen(_answered, 1.0))
	_t.eq("so the next one still will", _profile.uses(ToolTries.DID + ActiveDefs.STARTER), 0)
	machine.free()

	await _new_run()
	machine = _machine(START + Vector3(3.0, -0.5, -14.0))
	_t.check("the key is there", await _seen(_key_up, 1.5, true))
	_rolling = true
	_t.check("and stays with a ball that rolls", not await _seen(func(): return _keys().is_empty(), 0.3))
	# Somebody else's blow: a machine that stands still has its own taken back.
	var striker := Node3D.new()
	root.add_child(striker)
	LandingBook.claim(striker, 0.6)
	_t.check("a blow on its way takes it down", not await _seen(_key_up, 0.05) or _keys().is_empty(), str(LandingBook.next_striker()))
	_t.check("and nothing comes before it has landed", not await _seen(_key_up, 0.4), str(LandingBook.next_striker()))
	_t.check("then it comes back", await _seen(_key_up, 7.0, true))
	LandingBook.claim(striker, 0.6)
	await _press({"active_pressed": true})
	_t.check("a use under a warning says nothing at once", not await _seen(_answered, 0.4))
	_t.check("but once the blow is over", await _seen(_answered, 1.0, true))
	_rolling = false
	striker.free()
	machine.free()

	await _new_run()
	_game.flow.warden = _machine(START + Vector3(3.0, -0.5, -14.0))
	_game.flow.sealed = true
	_game.events.enemy_struck.emit(_game.flow.warden, "arc", 1.0)
	_t.check("in a Warden's fight the key comes too", await _seen(_key_up, 1.5, true) and _game.flow.engaged())
	await _press({"active_pressed": true})
	_t.check("and the answer", await _seen(_answered, 0.5, true))

	await _new_run()
	machine = _machine(START + Vector3(3.0, -0.5, -14.0))
	_game.ctx.profile.add_stat("habit.runs_total", 1.0)
	_game.ctx.profile.add_stat("deaths", 1.0)
	_t.check("one lost run teaches nobody: the key stands on the machine", await _seen(_key_up, 1.5, true))
	await _seen(_key_up, 0.3)
	_t.check("and under the tool, never used", "active_" + ActiveDefs.STARTER in _game.hud.ability_bar.learning, str(_game.hud.ability_bar.learning))
	machine.free()


func _once() -> void:
	await _new_run()
	var machine := _machine(START + Vector3(3.0, -0.5, -14.0))
	_t.check("the key is there again", await _seen(_key_up, 1.5, true))
	await _seen(_key_up, KeyGlyphs.LESSON_SHOWN + 0.5)
	_t.check("after its whole time it is gone", _keys().is_empty())
	var uses: Dictionary = _profile.glyph_uses.duplicate()
	await _new_run()
	_profile.glyph_uses = uses
	_t.check("and in the next run too", not await _seen(_key_up, 2.0))
	if is_instance_valid(machine):
		machine.free()


func _won() -> void:
	await _new_run()
	_game.ctx.profile.earn("first_win", 1.0)
	_machine(START + Vector3(3.0, -0.5, -14.0))
	_t.check("who has won a run is taught nothing", not await _seen(_key_up, 1.5))
	_t.check("nor has any key to learn", _game.hud.ability_bar.learning.is_empty(), str(_game.hud.ability_bar.learning))


func _row() -> void:
	await _new_run()
	_t.eq("the gun in hand has the trigger under it", _row_key("weapon"), "key_lmb")
	_t.eq("the line tool its number", _row_key("line"), "key_3")
	await _press({"slot_pick": 2})
	await physics_frame
	_t.eq("loaded, the line tool leaves the trigger to the gun", [_row_key("weapon"), _row_key("line")], ["key_lmb", "key_3"])
	await _press({"slot_pick": 1})
	await physics_frame
	_t.eq("with the special in hand the gun has its number and the special the trigger", [_row_key("weapon"), _row_key("special")], ["key_1", "key_lmb"])


func _row_key(slot: String) -> String:
	for entry in AbilitySlots.new().slots(_game):
		if entry.get("slot", "") == slot:
			return entry["key"]
	return ""
