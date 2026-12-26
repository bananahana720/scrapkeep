# smoke: timeout=600s (the real Pit, the real ball, headless)
extends SceneTree

# The slam's key in the Pit fight, in the running game. Over a free skip in the air one key stands at the skip,
# Ctrl, and the tool row shows none. On the ground and beside the skip there is none. A real press hits and
# counts, a slam beside the skip does not, and after three hits the key stays away. Somebody who passes it by
# three times gets it at once, beside the ball.

const T := preload("res://tests/support/t.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Icons := preload("res://src/ui/icons.gd")
const Bindings := preload("res://src/core/bindings.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ClassKit := preload("res://src/ui/class_kit.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")

const UP := 12.0
const BESIDE := 16.0
# The key's fifth of a second and the frames of a slow machine.
const KEY_DUE := 0.45
const STEP_RATES := [60, 90, 120]

# Looks when everything of a frame has been placed: how far the ball's key was from its tool at most.
class LastLook extends Node:
	var display: Control
	var drift := 0.0

	func _init() -> void:
		process_priority = 10000

	func _process(_delta: float) -> void:
		drift = maxf(drift, display.key_drift())


var t := T.new("slam_key_test")
var game
var player
var warden
var pit
var lessons
var bar
var profile
var keyboard


func _initialize() -> void:
	await _open()
	if t.check("the Pit's Warden rides the hoist", pit != null):
		await _cage_first()
		_signs()
		await _over_the_skip()
		await _no_key()
		await _after_a_moment()
		await _passed_by()
		await _three_hits()
		await _pressed()
		await _ridden()
		await _never_fired()
		await _one_place()
	quit(t.verdict())


func _open() -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(3):
			break
	game.run.set_max_hp(99999.0)
	warden = game.flow.warden
	pit = warden.mount_driver.pit if is_instance_valid(warden) and warden.mount_driver != null else null
	lessons = game.hud.first_steps
	bar = game.hud.ability_bar
	profile = game.hud.profile
	# A test game has no keyboard of its own.
	keyboard = Intent.Keyboard.new()
	keyboard.tuning = game.tuning


func _skip_at(skip: int) -> Vector3:
	return pit.rig.skip_mark(skip)


func _fresh() -> void:
	pit.hoist.phase = Hoist.Phase.SKIP
	pit.hoist.height = 0.0
	pit.hoist.speed = 0.0
	pit.hoist.open_left = 0.0
	warden.posture_model().chunks = 4
	warden.posture_model().step(99.0)
	for i in pit.perches.size():
		if pit.perches[i] != null:
			for drone in pit.perches[i].alive():
				drone.queue_free()
			pit.perches[i] = null


# The ball sets its own gravity from the tuning at every tick.
func _weightless(on: bool) -> void:
	game.tuning.set_mod("gravity", 0.0 if on else 1.0)


# Held still in the air at `at`, seen from outside the skip.
func _hover(at: Vector3, skip: int, seconds: float) -> void:
	player.source.hold = {}
	_weightless(true)
	player.reset_to(at, Vector3.ZERO)
	game.camera.snap(-pit.rig.bearings[skip])
	await _wait(seconds)


# What the fight offers right now, for a check that failed.
func _offer() -> String:
	var guarded := range(pit.perches.size()).filter(func(i): return pit.guarded(i))
	var off: Vector3 = player.shown_position() - _skip_at(0)
	return "%d marks offered, kept to skip %d, guarded %s, ball at %s going %s, grounded %s, slam key busy %s" % [
		pit.targets(warden).size(), pit.mark_on.held, guarded, off.snappedf(0.1), Vector3(player.state.velocity).snappedf(0.1),
		player.state.grounded, player.slam_key_busy()]


# At rest on the ground at `from`, `seconds` long.
func _ground(from: Vector3, seconds: float) -> void:
	player.source.hold = {}
	_weightless(false)
	from.y = game.ctx.terrain.height(from.x, from.z) + 1.05
	player.reset_to(from, Vector3.ZERO)
	await _wait(seconds)


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame
	await process_frame


func _beside(skip: int) -> Vector3:
	return _skip_at(skip) + pit.rig.bearings[skip].cross(Vector3.UP) * BESIDE


# Every key the four places that draw keys during a fight have on the screen.
func _keys() -> Dictionary:
	var out := {}
	for piece in [lessons, bar, game.hud.key_glyphs, game.hud.instrument_display]:
		out[piece] = Array(piece.drawn_words()) if piece.is_visible_in_tree() else []
	return {"thing": out[lessons], "row": out[bar], "prompts": out[game.hud.key_glyphs], "ball": out[game.hud.instrument_display]}


# Frame by frame from beside the skip to over it: before the first slam that hit, the key stands at the thing and never
# on the ball; after it on the ball and never at the thing. Never in both, and it is there for as long as the skip has
# been free a little longer than the key takes to come (drones that land on a skip take it away).
func _one_place() -> void:
	for hits in 2:
		_fresh()
		profile.glyph_uses["slam"] = hits
		lessons.new_run()
		await _hover(_beside(0) + Vector3.UP * UP, 0, 0.6)
		_fresh()
		_weightless(false)
		player.reset_to(_skip_at(0) + Vector3.UP * UP, Vector3.ZERO)
		var seen := {"thing": 0, "ball": 0, "both": 0, "missing": 0, "wrong": 0, "free": 0}
		var look := LastLook.new()
		look.display = game.hud.instrument_display
		root.add_child(look)
		var from := Engine.get_physics_frames()
		var taken := from
		while Engine.get_physics_frames() - from < Engine.physics_ticks_per_second:
			await process_frame
			# Down on the skip there is nothing left to slam.
			if player.state.grounded:
				break
			var keys := _keys()
			var thing: bool = keys["thing"].has("Ctrl")
			var ball: bool = keys["ball"].has("Ctrl")
			seen["thing"] += int(thing)
			seen["ball"] += int(ball)
			seen["both"] += int(thing and ball)
			seen["wrong"] += int(ball if hits == 0 else thing)
			if pit.guarded(0):
				taken = Engine.get_physics_frames()
			var free: bool = Engine.get_physics_frames() - taken > KEY_DUE * Engine.physics_ticks_per_second
			seen["free"] += int(free)
			seen["missing"] += int(free and not (thing or ball))
		var place := "thing" if hits == 0 else "ball"
		t.check("%d hits: the key stands at the %s alone, in one place, without a gap" % [hits, place],
			seen["free"] > 3 and seen["wrong"] == 0 and seen["both"] == 0 and seen["missing"] == 0, str(seen))
		if hits > 0:
			t.check("in the fall the key on the ball stays with its tool", look.drift < 2.0, "%.1f px off" % look.drift)
		look.queue_free()
	profile.glyph_uses.erase("slam")


# A ride that has the ball takes the slam's key with it, off the row and off the thing, and gives it back after.
func _ridden() -> void:
	_fresh()
	profile.glyph_uses.erase("slam")
	lessons.new_run()
	var at := _skip_at(0) + Vector3.UP * UP
	await _hover(at, 0, 0.8)
	var before: bool = lessons.asking()
	# The world's own cable ride, slow enough to stay over the skip while it is looked at.
	game.world.ride = RideRail.line("grapple_line", player.shown_position(), at + pit.rig.bearings[0] * 20.0, 4.0, 4.0)
	await _wait(0.3)
	var keys := _keys()
	t.check("carried over the skip: no sign, no slam key in the row",
		before and game.world.carries_ball() and not player.state.grounded and not lessons.asking() and keys["thing"].is_empty()
		and _row_keys()["smash"] == "" and not keys["row"].has("Ctrl"), "%s, asked before %s, %s" % [keys, before, _offer()])
	game.world.ride = null
	await _hover(at, 0, 0.8)
	t.check("after the ride the key is back", lessons.asking() and _keys()["thing"] == ["Ctrl"], "%s %s" % [_keys(), _offer()])


# A player who has never fired, with a machine far off in view, which is when the trigger is taught, and the slam's key at
# the thing still stands, down to the last metres of the fall.
func _never_fired() -> void:
	_fresh()
	profile.glyph_uses.erase("slam")
	profile.glyph_uses.erase("fire")
	lessons.new_run()
	await _hover(_beside(0) + Vector3.UP * UP, 0, 0.3)
	var cam: Camera3D = game.camera.cam
	var prey: Node3D = game.combat.spawn_enemy("chaser", cam.global_position - cam.global_basis.z * 45.0)
	await _wait(0.1)
	var far: float = prey.global_position.distance_to(player.shown_position()) if is_instance_valid(prey) else 0.0
	var due: bool = profile.uses("fire") == 0 and far > game.hud.key_glyphs.SHOOT_FROM and far < game.hud.key_glyphs.SHOOT_TO \
		and cam.global_position.direction_to(prey.global_position).dot(-cam.global_basis.z) > game.hud.key_glyphs.SHOOT_CONE
	await _hover(_skip_at(0) + Vector3.UP * UP, 0, 0.6)
	var keys := _keys()
	t.check("never fired, a far machine in view: Ctrl stands at the thing, and no other hint",
		due and keys["thing"] == ["Ctrl"] and keys["prompts"].is_empty(),
		"a far machine in view %s at %.0f m, over the skip %s" % [due, far, keys])
	await _hover(_skip_at(0) + Vector3.UP * 3.0, 0, 0.3)
	t.check("low over it, just before the ball lands, the key is still there",
		not player.state.grounded and _keys()["thing"] == ["Ctrl"], "%s grounded %s, %s" % [_keys()["thing"], player.state.grounded, _offer()])
	if is_instance_valid(prey):
		prey.queue_free()


func _ball_box() -> Rect2:
	var cam: Camera3D = game.camera.cam
	var at: Vector3 = player.shown_position()
	var middle := cam.unproject_position(at)
	var radius := middle.distance_to(cam.unproject_position(at + cam.global_basis.x * Tuning.RADIUS))
	return Rect2(middle - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)


func _signs() -> void:
	var hooked := []
	var slams := []
	for def in ClassDef.all():
		for row in ClassKit.keys(def):
			if row["slot"] == "movement" and row["key"] == Bindings.glyph("boost") and Icons.glyph_of(row["icon"]) == "hook":
				hooked.append(def.display_name)
			if row["slot"] == "smash":
				slams.append(Icons.glyph_of(row["icon"]))
	t.eq("no pilot's Shift wears the hook", hooked, [])
	t.eq("every pilot's slam wears the one picture", slams.filter(func(glyph): return glyph != "slam"), [])
	t.check("and the seven are all there", slams.size() == 7, str(slams))


# What the row would write under each tool, met or not.
func _row_keys() -> Dictionary:
	var out := {}
	for entry in AbilitySlots.new().slots(game):
		out[entry.get("slot", entry["id"])] = entry["key"]
	return out


# While the fight's first step is a ram on the cage no skip asks for a slam. Everything after this is the later part.
func _cage_first() -> void:
	pit.begin_with_cage(warden, true)
	await _hover(_skip_at(0) + Vector3.UP * UP, 0, 0.8)
	t.check("while the cage is what to ram, no slam key stands over a skip", not lessons.asking(), str(lessons.shown_ids()))
	pit.begin_with_cage(warden, false)
	await _ground(_beside(0), 0.5)


func _over_the_skip() -> void:
	_fresh()
	await _hover(_skip_at(0) + Vector3.UP * UP, 0, 0.1)
	await _ground(_beside(0), 1.0)
	var row := _row_keys()
	t.eq("Sable's throw wears the hook's button, and on the ground the slam has no key", [row.get("movement"), row.get("smash")],
		[Glyphs.of("harpoon"), ""])
	for skip in pit.rig.skips.size():
		_fresh()
		profile.glyph_uses.erase("slam")
		lessons.new_run()
		# A move used just before, so that its disc is calling when the thing asks. The ball is then set back.
		player.source.press["shift_pressed"] = true
		await _hover(_skip_at(skip) + Vector3.UP * UP, skip, 0.1)
		await _hover(_skip_at(skip) + Vector3.UP * UP, skip, 0.8)
		var keys := _keys()
		t.check("skip %d: in the air over it the key stands, on the screen" % skip,
			lessons.is_visible_in_tree() and lessons.asking() and keys["thing"] == ["Ctrl"],
			"%s %s" % [keys, _offer()])
		t.check("skip %d: and it is the only one, the row shows none" % skip,
			bar.is_visible_in_tree() and keys["row"].is_empty() and keys["prompts"].is_empty() and keys["ball"].is_empty(), str(keys))
		t.check("skip %d: the slam's tool alone comes forward" % skip,
			bar.front() == ["smash"] and bar.presence("smash") > 0.9 and bar.presence("movement") == 0.0
			and bar.tool_scale("smash") > bar.tool_scale("movement"),
			"front %s, smash %.2f, movement %.2f" % [bar.front(), bar.presence("smash"), bar.presence("movement")])
		var at: Array[Rect2] = lessons.word_rects()
		var room: Rect2 = game.hud.edge_markers.mark_room(pit.rig.crest_mark(skip))
		t.check("skip %d: the key is on the screen, off the ball and off the mark" % skip,
			at.size() == 1 and root.get_visible_rect().encloses(at[0]) and not at[0].intersects(_ball_box())
			and not at[0].intersects(room), "key %s, ball %s, mark %s" % [at, _ball_box(), room])


# What stands at the thing or beside the ball besides the keys to roll with: those stay until a new player has rolled,
# and the Warden sleeps until he is touched, so here nobody has.
func _slam_words() -> Array:
	return _keys()["thing"].filter(func(word: String) -> bool: return not lessons.shown_ids().has("roll") or not word in ["W", "A", "S", "D"])


func _no_key() -> void:
	_fresh()
	lessons.new_run()
	await _ground(_beside(0), 1.0)
	t.eq("on the ground beside the skip, no slam key", _slam_words(), [])
	await _hover(_beside(0) + Vector3.UP * UP, 0, 0.8)
	t.eq("in the air beside the skip, none either", _slam_words(), [])
	await _hover(_skip_at(0) + Vector3.UP * UP, 0, 0.8)
	player.kit.hooked = true
	lessons.step(0.05)
	t.check("on a held line, none", not lessons.asking(), str(lessons.shown_ids()))
	player.kit.hooked = false
	await _ground(_beside(0), 0.5)


func _after_a_moment() -> void:
	lessons.set_physics_process(false)
	for hz: int in STEP_RATES:
		_fresh()
		await _hover(_skip_at(0) + Vector3.UP * UP, 0, 0.2)
		lessons.new_run()
		var ticks := 0
		while not lessons.asking() and ticks < hz:
			lessons.step(1.0 / hz)
			ticks += 1
		t.check("%d Hz: the key comes after a fifth of a second" % hz, absf(float(ticks) / hz - lessons.SLAM_SETTLE) <= 1.0 / hz + 0.001,
			"%d ticks" % ticks)
	lessons.set_physics_process(true)


func _passed_by() -> void:
	lessons.new_run()
	var far := 0.0
	for i in lessons.SLAM_MISSES:
		_fresh()
		await _hover(_skip_at(0) + Vector3.UP * UP, 0, 0.6)
		far = lessons.word_rects()[0].get_center().distance_to(_ball_box().get_center())
		await _ground(_beside(0), 0.8)
	lessons.set_physics_process(false)
	_fresh()
	await _hover(_skip_at(0) + Vector3.UP * UP, 0, 0.2)
	lessons.step(1.0 / STEP_RATES[0])
	lessons._process(0.05)
	var at: Array[Rect2] = lessons.word_rects()
	var near := at[0].get_center().distance_to(_ball_box().get_center()) if not at.is_empty() else INF
	t.check("passed by three times, it comes at once", lessons.insisting() and lessons.asking(), str(lessons.shown_ids()))
	t.check("and stands closer to the ball, not over it", near <= far and not at.is_empty() and not at[0].intersects(_ball_box()),
		"%.0f px from the ball, before %.0f" % [near, far])
	lessons.set_physics_process(true)


func _slam_from(at: Vector3, skip: int) -> void:
	_fresh()
	await _hover(at, skip, 0.4)
	_weightless(false)
	player.source.hold = {"brake_held": true}
	await _wait(1.5)
	player.source.hold = {}


# The keys as a player presses them: what is written on the cap, through the game's own keyboard reading.
func _press(glyph: String, down: bool) -> void:
	var event: InputEvent
	if glyph in ["key_lmb", "key_rmb"]:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT if glyph == "key_lmb" else MOUSE_BUTTON_RIGHT
	else:
		event = InputEventKey.new()
		event.physical_keycode = OS.find_keycode_from_string(glyph.trim_prefix("key_").replace("_", " "))
		event.keycode = event.physical_keycode
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


# Whether holding this key, in the air over the skip with no line, slams.
func _slams(glyph: String) -> bool:
	_fresh()
	await _hover(_skip_at(0) + Vector3.UP * UP, 0, 0.3)
	player.source = keyboard
	await _wait(0.1)
	_weightless(false)
	_press(glyph, true)
	var slammed := false
	for i in Engine.physics_ticks_per_second / 4:
		await physics_frame
		slammed = slammed or player.kit.slamming
	_press(glyph, false)
	await _wait(1.0)
	player.source = Intent.Scripted.new()
	return slammed


# The key the row writes under the slam and the key at the skip both slam when pressed, and no other key the row
# writes does. Also with the slam moved to another key.
func _pressed() -> void:
	var kept := InputMap.action_get_events("cl_haul")
	for moved in [false, true]:
		if moved:
			var other := InputEventKey.new()
			other.physical_keycode = KEY_G
			InputMap.action_erase_events("cl_haul")
			InputMap.action_add_event("cl_haul", other)
		profile.glyph_uses.erase("slam")
		lessons.new_run()
		_fresh()
		await _hover(_skip_at(0) + Vector3.UP * UP, 0, 0.8)
		var row := _row_keys()
		var sign_words: Array = _keys()["thing"]
		var written: String = row["smash"]
		t.check("the slam is moved, and the cap says so" if moved else "the cap says the slam's own key",
			(written == "key_g") == moved and sign_words == [written.trim_prefix("key_").capitalize()],
			"row %s, at the skip %s" % [written, sign_words])
		t.check("pressing %s slams" % written, await _slams(written), written)
		var others := {}
		for slot in row:
			if slot != "smash" and row[slot] != written:
				others[row[slot]] = true
		for glyph: String in others:
			t.check("pressing %s does not slam" % glyph, not await _slams(glyph), glyph)
	InputMap.action_erase_events("cl_haul")
	for event in kept:
		InputMap.action_add_event("cl_haul", event)
	player.kit.hooked = true
	var held := {}
	for entry in AbilitySlots.new().slots(game):
		held[entry.get("slot", entry["id"])] = entry
	player.kit.hooked = false
	t.check("on a held line that tool is the winch: its key, its picture, no slam key",
		held["smash"]["key"] == Glyphs.of("winch") and held["smash"].get("shape", "") == "reel",
		"%s %s" % [held["smash"]["key"], held["smash"].get("shape", "")])


func _three_hits() -> void:
	lessons.new_run()
	profile.glyph_uses.erase("slam")
	await _slam_from(_beside(0) + Vector3.UP * UP, 0)
	t.eq("a slam beside the skip does not count", profile.uses("slam"), 0)
	for i in 3:
		var before: int = profile.uses("slam")
		await _slam_from(_skip_at(i % 2) + Vector3.UP * UP, i % 2)
		t.eq("hit %d: the press at the key hits and counts" % (i + 1), profile.uses("slam"), before + 1)
		t.check("hit %d: and the key is gone with the press" % (i + 1), not lessons.asking(), str(lessons.shown_ids()))
	_fresh()
	await _hover(_skip_at(0) + Vector3.UP * UP, 0, 0.8)
	var keys := _keys()
	t.check("after three hits it stays away, and the row is its old self", keys["thing"].is_empty() and bar.asked == "", str(keys))
