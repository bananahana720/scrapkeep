extends SceneTree
# guards: src/presentation/player_fx.gd overdrive_out setup
# guards: src/ui/last_hit.gd _measure

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Profile := preload("res://src/core/profile.gd")
const LastDay := preload("res://src/core/last_day.gd")
const MossMornings := preload("res://src/core/moss_mornings.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const NextMorning := preload("res://src/ui/next_morning.gd")
const MorningCard := preload("res://src/ui/morning_card.gd")
const FoeShapes := preload("res://src/ui/foe_shapes.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const LastPart := preload("res://src/build/last_part.gd")
const LeftDays := preload("res://src/core/left_days.gd")
const Parts := preload("res://src/build/parts.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

# From the last hit to rolling again.
#   M1 every run that ends is one more morning, however often it is reported, and it survives a launch.
#   M2 what did it and where is kept; ten days at most; a damaged or older profile reads as "never".
#   M3 left alone the new run rolls within 5 s of the last hit, pressed at once within 3 s.
#   M4 the world stands still behind the picture; the page with the numbers stays away until it is asked for.
#   M5 a key still held or hammered from the fight does not skip the picture.
#   M6 the ball leaves the gate as a fresh run does, and does not move behind the card.
#   M7 Moss has a line for everything that hits, and it fits the card.
#   M9 the ball bursts and its plates come to rest while the world stands still; nothing lies over the picture
#      but the loop, which has the whole screen; the next run has a whole ball and its hud again.
#   M10 after a death in a later park the first one is built behind the picture, while that park still stands
#      in it. A press before it is there leaves the card moving and does not start the run.
#   M11 the facts of the new run hold the morning, the last killer and its park.
#   M12 the card's words stay readable for ten seconds of the run that rolls, with what went and what stayed, and
#      one press of the notes key brings them back for as long as it is held.
#   M13 the card sends the next pilot for the part that was left only when that pilot can wear it.
#   M8 the thing that did it is the nearest of its kind, and what is off screen has no loop.

const DIR := "user://next_morning_test/"
const PATH := DIR + "run.json"
const DT := 0.02
# The picture of what did it stands at most this far from its loop or arrow.
const NEAR_PX := 130.0

var _t := T.new("next_morning_test")
var _game
var _morning


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_wipe()
	_run.call_deferred()


func _wipe() -> void:
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)


func _boot() -> void:
	if _game != null:
		_keep_profile_over(_game)
	_game = Game.new()
	_game.test_mode = true
	# A bot keeps no kit and is told no morning, and test mode counts as one.
	_game.bot_driven = false
	_game.table = "park"
	_game.run_store_path = PATH
	root.add_child(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_morning = _game.next_morning
	_morning.enabled = true
	_morning.set_process(false)
	await _frames(3)


# A test game deletes its own folder when it goes, so what a player's folder would keep is put back.
func _keep_profile_over(old) -> void:
	var path: String = old.storage_dir.path_join("profile.json")
	var kept := FileAccess.get_file_as_bytes(path)
	BackgroundLoads.settle()
	old.free()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(kept)
	file.close()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# Somebody steered in this run: a run nobody touched is next_morning_hands_test's.
func _die(source: String) -> void:
	root.push_input(_key(KEY_W))
	_game.run.damage(9999.0, source)
	await _frames(1)


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


# Steps the way back until the ball is free. Presses a key on every step when `eager`.
func _to_rolling(eager: bool) -> float:
	var spent := 0.0
	while spent < 20.0 and not (_game.flow.in_play() and not _game.player.frozen() and _morning.phase != NextMorning.HELD):
		if eager:
			_morning.press(_key(KEY_SPACE))
		_morning.step(DT)
		spent += DT
	return spent


func _fetch() -> void:
	var pilot: String = _game.run.class_def.id
	var own := ""
	var other := ""
	for part: String in Parts.ids():
		var only := str(Parts.row(part).get("class_id", ""))
		if only == pilot and LastPart.pick([part]) == part:
			own = part
		elif only != "" and only != pilot and LastPart.pick([part]) == part:
			other = part
	var morning: NextMorning = _morning
	@warning_ignore_start("return_value_discarded")
	for part: String in ["long_barrel", own, other]:
		LeftDays.put(_game.ctx, LastPart.row_of([part], "park_dam", Vector3.ZERO))
		var said := morning.last_words()
		_t.eq("M13 %s for %s" % [part, pilot], said.get("fetch", ""), "" if part == other else Parts.display_name(part))
		_t.eq("M13 and %s stays where it lies" % part, LastPart.read(LeftDays.row(_game.ctx)).get("part"), part)
	@warning_ignore_restore("return_value_discarded")
	LeftDays.take_back(_game.ctx)


func _run() -> void:
	await _boot()
	_game.flow.launch_from_title(_game.flow.classes[0])
	await _frames(3)
	var profile = _game.ctx.profile
	_t.eq("M1 a fresh save has no morning", LastDay.mornings(profile), 0)
	_t.check("M2 and nothing is known of a day before", LastDay.last_killer(profile) == "" and LastDay.last_place(profile).is_empty())
	_t.check("M11 nor told to the first run", RunFacts.of(_game.run).is_empty())
	var first: String = _game.run.run_id
	var spot: Vector3 = _game.player.ball_position()
	await _die("chaser")
	_t.eq("M1 a death makes one", LastDay.mornings(profile), 1)
	_t.check("M1 the same run is not counted again", not LastDay.note_death(profile, first, "lobber", "", "x", Vector3.ZERO) and LastDay.mornings(profile) == 1)
	_t.eq("M2 what did it is kept", LastDay.last_killer(profile), "chaser")
	_t.check("M2 with its picture", LastDay.last_hit(profile)["foe"] == "chaser" and _morning.hit.foe == "chaser")
	var place: Dictionary = LastDay.last_place(profile)
	_t.check("M2 and where", place["map"] == String(_game.flow.stage_def().get("map", "")) and place["map"] != "" and place["at"].distance_to(spot) < 0.5,
		"%s, ball %s" % [place, spot])

	_fetch()
	_t.check("M4 the world stands still", paused and _morning.holding())
	_t.check("M4 the page is away", not _game.screens.visible)
	_broken()
	_morning.press(_key(KEY_SPACE))
	_morning.step(DT)
	_t.eq("M5 a key from the fight does not skip the picture", _morning.phase, NextMorning.HELD)
	var alone := DT + _to_rolling(false)
	print("TIMING last hit to rolling, left alone %.2f s" % alone)
	_t.check("M3 left alone it rolls within 5 s", alone <= 5.0 and _game.flow.in_stage() and _game.run.run_id != first, "%.2f s" % alone)
	_t.check("M4 and the world moves", not paused)
	_t.check("M11 the next run knows the morning, what did it and in which park", RunFacts.happened(_game.run, "mornings=1")
		and RunFacts.happened(_game.run, "last_killer=chaser") and RunFacts.happened(_game.run, "last_place=" + place["map"]), str(RunFacts.of(_game.run)))
	_t.check("M9 and everything draws again", root.canvas_cull_mask == NextMorning.ALL_LAYERS)
	_t.check("M9 the next run has a whole ball and its hud", not _game.presentation.ball_break.broken() and _shell().visible and _game.hud.visible)
	await physics_frame
	await physics_frame
	_t.check("M6 the ball leaves the gate rolling", _game.player.state.velocity.length() > 1.0, str(_game.player.state.velocity))
	while _morning.busy():
		_morning.step(DT)

	_game.run.add_cogs(555)
	_game.run.parts.append_array(["scrap_armor", "heavy_breech"])
	var fitted: Array[String] = _game.run.panels
	fitted.append_array(["punch_rivet", "punch_rivet", "range_sight"])
	await _die("lobber")
	var eager := _to_rolling(true)
	print("TIMING last hit to rolling, pressed at once %.2f s" % eager)
	_t.check("M3 pressed at once within 3 s", eager <= 3.0 and _game.flow.in_stage(), "%.2f s" % eager)
	while _morning.busy():
		_morning.step(DT)
	_after_the_card(profile)

	await _die("hooker")
	_morning.step(NextMorning.HOLD_S)
	_morning.step(NextMorning.COVER_S)
	_morning.step(NextMorning.BUILD_AT_S)
	var waits: Vector3 = _game.player.ball_position()
	for i in 5:
		await physics_frame
	_t.check("M6 the ball waits while the card covers it", _game.flow.in_stage() and _game.player.frozen() and _game.player.ball_position().is_equal_approx(waits))
	_to_rolling(true)
	while _morning.busy():
		_morning.step(DT)

	await _die("chaser")
	_morning.step(DT)
	# The real way in: the field notes listen for the same key.
	root.push_input(_key(KEY_TAB))
	_t.check("M4 one key opens the page with the numbers", _game.screens.visible and not _morning.busy() and _game.flow.state_name() == "summary")
	_t.check("M4 and not the field notes", not _game.notes_held() and _game.hud.visible)
	_t.eq("M1 four deaths are four mornings", LastDay.mornings(profile), 4)
	_game.summary_latched = false
	_game.screen_key(KEY_N)
	_t.check("M4 and the page still starts a run", _game.flow.in_stage())
	await _culprit()
	await _from_a_later_park()
	_game.flow.end_run_summary(true)
	_t.check("M1 a won day is followed by a morning too, and leaves no killer", LastDay.mornings(profile) == 7 and LastDay.deaths(profile).size() == 6)

	await _boot()
	_t.eq("M1 the mornings are there after a new launch", LastDay.mornings(_game.ctx.profile), 7)
	BackgroundLoads.settle()
	_game.free()
	_profiles()
	_lines()
	_wipe()
	quit(_t.verdict())


func _after_the_card(profile) -> void:
	var slip = _morning.slip
	var words := MossMornings.line(LastDay.last_hit(profile))
	var rows: Array = MorningCard.ledger_rows(slip.said)
	_t.check("M12 the slip says why, what went and what stayed", slip.said.get("line") == words and rows[0] == ["Gone", "cogs", "555 cogs"] and rows[3][0] == "Kept" and rows[4] == ["Fetch", "", slip.said["fetch"]] and rows[-1][0] == "Trail", str(slip.said))
	var _apart: bool = _t.check("M12 every number has its word beside it, parts and panels apart", rows.size() == 7 and String(rows[1][2]).ends_with(" parts") and String(rows[2][2]) == "%d panels" % slip.said["panels"]
		and slip.said["panels"] >= 3, str(rows))
	var _one: bool = _t.eq("M12 one of a thing has the word for one", MorningCard.counted("panels", 1), "1 panel")
	var stood := 0.0
	while stood < 30.0:
		_morning.step_slip(DT)
		if not slip.visible:
			break
		stood += DT
	_t.check("M12 it stands long enough to be read while the ball rolls", not _game.player.frozen() and stood >= 9.0 and stood <= 11.0, "%.2f s" % stood)
	slip.open(_morning.last_words())
	_morning.step_slip(DT)
	root.push_input(_key(KEY_TAB))
	_t.check("M12 the notes key brings it back, and the world waits", _game.notes_held() and paused and _game.notes.current_page() == "notes"
		and words in _read_notes() and "555 cogs" in _read_notes(), _read_notes().left(200))
	_morning.step_slip(DT)
	_t.check("M12 the slip is not there twice", not slip.visible)
	var up := _key(KEY_TAB)
	up.pressed = false
	root.push_input(up)
	_t.check("M12 letting go goes on", not _game.notes_held() and not paused)
	_game.notes.show_page(0)
	root.push_input(_key(KEY_TAB))
	_t.eq("M12 read once, the notes open where they were left", _game.notes.current_page(), "keys")
	root.push_input(up)


func _read_notes() -> String:
	for list: RichTextLabel in _game.notes.find_children("*", "RichTextLabel", true, false):
		if list.visible:
			return list.text
	return ""


func _from_a_later_park() -> void:
	var terrain = _game.ctx.terrain
	SimClock.ticks = false
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	_t.check("M10 the first park is gone in the second", not terrain.is_ready(1) and terrain.is_ready(2))
	await _die("lobber")
	_t.check("M10 it is on its way at once, and the park of the picture stands", terrain.under_way(1) and terrain.is_ready(2) and terrain.geometry_root(2).visible)
	_morning.step(NextMorning.DEAF_S)
	_morning.press(_key(KEY_SPACE))
	_morning.step(DT)
	_morning.step(NextMorning.COVER_S)
	_morning.press(_key(KEY_SPACE))
	_morning.step(DT)
	_t.check("M10 a press before it is there starts no run", _morning.phase == NextMorning.CARD and _game.flow.state_name() == "summary")
	for i in 6000:
		if not terrain.under_way(1):
			break
		await process_frame
	_t.check("M10 it gets ready while the world stands still", terrain.is_ready(1) and paused and _game.flow.state_name() == "summary")
	_morning.step(DT)
	_t.check("M10 and then the run starts in it", _game.flow.in_stage() and _game.run.stage == 1 and terrain.geometry_root(1).visible)
	_to_rolling(true)
	while _morning.busy():
		_morning.step(DT)
	SimClock.ticks = true

	await _die("chaser")
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	_t.check("M4 a park started from elsewhere takes the picture away and moves", _morning.phase == NextMorning.OFF and not paused
		and root.canvas_cull_mask == NextMorning.ALL_LAYERS)
	var slip = _morning.slip
	slip.open(_morning.last_words())
	_game.flow.new_run()
	_morning.step_slip(DT)
	_t.check("M12 a run started some other way has no slip of the one before", not slip.visible and slip.left == 0.0)


func _shell() -> Node3D:
	return _game.player.roll_node().get_parent()


func _broken() -> void:
	var shown: Vector2 = root.get_visible_rect().size
	_t.check("M9 the loop has the whole screen", _morning.hit.is_visible_in_tree() and _morning.hit.size.is_equal_approx(shown), "%s of %s" % [_morning.hit.size, shown])
	_t.check("M9 the hud is out of the picture", not _game.hud.visible)
	var notice := Label.new()
	_game.add_child(notice)
	var drawn := func(item: CanvasItem) -> bool: return item.visibility_layer & root.canvas_cull_mask != 0
	_t.check("M9 no notice or sign draws over it, the loop does", not drawn.call(notice) and drawn.call(_morning.hit) and drawn.call(_morning.card))
	notice.free()
	var fall = _game.presentation.ball_break
	_t.check("M9 the shell is gone and lies about in plates", fall.broken() and not _shell().visible and fall.plates().size() >= 12)
	for i in 220:
		fall._process(DT)
	var low := INF
	var high := -INF
	var far := 0.0
	for plate in fall.plates():
		var over: float = plate.global_position.y - _game.ctx.terrain.ground_below(plate.global_position)
		low = minf(low, over)
		high = maxf(high, over)
		far = maxf(far, Vector2(plate.position.x, plate.position.z).length())
	_t.check("M9 the plates rest on the ground near by", low > 0.0 and high < 0.6 and far > 1.5 and far < 12.0, "%.2f to %.2f, %.1f m" % [low, high, far])


func _culprit() -> void:
	var made := []
	var ball: Vector3 = _game.player.shown_position()
	for far in [30.0, 6.0]:
		var body = _game.combat.spawn_enemy("lobber", ball + Vector3(far, 2.0, 0.0))
		made.append(body)
	var hit = _morning.hit
	hit.show_hit({"by": "lobber", "foe": "lobber"}, {})
	_t.check("M8 the nearest of its kind did it", made[1] != null and hit.place().is_equal_approx(made[1].global_position), str(hit.place()))
	var cam := Camera3D.new()
	root.add_child(cam)
	var frame := Vector2(root.get_visible_rect().size)
	cam.look_at_from_position(made[1].global_position + Vector3(0.0, 2.0, 14.0), made[1].global_position)
	var loop: Dictionary = hit.loop_on(cam, frame)
	_t.check("M8 in the picture it gets a loop", not loop.is_empty())
	_clear(cam, frame, "a loop")
	var low := INF
	var high := -INF
	for view: MeshInstance3D in made[1].visual_root().find_children("*", "MeshInstance3D", true, false):
		if view.is_visible_in_tree():
			var box := view.global_transform * view.get_aabb()
			low = minf(low, cam.unproject_position(Vector3(made[1].global_position.x, box.end.y, made[1].global_position.z)).y)
			high = maxf(high, cam.unproject_position(Vector3(made[1].global_position.x, box.position.y, made[1].global_position.z)).y)
	_t.check("M8 from its feet to its head", is_finite(low) and maxf(absf(low - loop["centre"].y), absf(high - loop["centre"].y)) < loop["half"].y
		and high - low > loop["half"].y * 0.8, "%.0f to %.0f in %s" % [low, high, loop])
	var alone: Array = hit.cut.views() if hit.cut != null else []
	_t.check("M8 it is seen alone in its colours", not alone.is_empty() and alone.all(func(view): return made[1].is_ancestor_of(view) and view.layers & hit.CutOut.LAYER != 0))
	_t.check("M8 and the sparks of the blow burn out", _game.presentation.vfx.process_mode == Node.PROCESS_MODE_ALWAYS)
	cam.look_at_from_position(made[1].global_position + Vector3(0.0, 2.0, 14.0), made[1].global_position + Vector3(0.0, 0.0, 40.0))
	_t.check("M8 behind the camera it gets none", hit.loop_on(cam, frame).is_empty())
	cam.look_at_from_position(made[1].global_position + Vector3(0.0, 9.0, 4.0), made[1].global_position + Vector3(0.0, 3.0, 24.0))
	_game.player.reset_to(made[1].global_position + Vector3(0.0, 0.0, 14.0))
	_clear(cam, frame, "an arrow")
	_t.check("M8 what stands behind is shown at the bottom, however the camera is tilted", hit.arrow_way(cam).y > 0.95, str(hit.arrow_way(cam)))
	var under: Vector3 = _game.player.shown_position()
	under.y = _game.ctx.terrain.ground_below(under) + 1.0
	_game.player.reset_to(under)
	hit.show_hit({"by": "silt_boil"}, {"source": "silt_boil", "from": under + Vector3.DOWN * 4.0})
	cam.look_at_from_position(under + Vector3(0.0, 3.0, 8.0), under)
	loop = hit.loop_on(cam, frame)
	var ground := Vector3(under.x, _game.ctx.terrain.ground_below(under), under.z)
	_t.check("M8 what comes up under the ball gets a loop on the ground, wider than high", hit.kind == hit.FLOOR and not loop.is_empty()
		and absf(loop["centre"].x - cam.unproject_position(ground).x) < 2.0 and loop["half"].x > loop["half"].y * 1.5, str(loop))
	_clear(cam, frame, "a loop on the ground")
	_t.check("M8 the other thing is let go", alone.all(func(view): return view.layers & hit.CutOut.LAYER == 0))
	await _warden_seen(cam, frame)
	hit.show_hit({"by": "a thing nobody knows"}, {})
	_t.check("M8 what nobody can point at still has its picture, the plain one", hit.foe == "" and not hit.place().is_finite()
		and FoeShapes.texture(hit.foe) == FoeShapes.texture(FoeShapes.NEUTRAL))
	_clear(cam, frame, "nothing")
	hit.clear()
	_t.check("M8 afterwards the effects stand and fall with the game again", _game.presentation.vfx.process_mode == Node.PROCESS_MODE_INHERIT and hit.cut == null)
	_t.check("M8 nothing is pointed at when nothing is known", not hit.place().is_finite())
	cam.free()


func _clear(cam: Camera3D, frame: Vector2, what: String) -> void:
	var hit = _morning.hit
	var piece := Rect2(hit.foe_at(cam, frame), Vector2.ZERO).grow(hit.foe_px(frame) * 0.5)
	_t.check("M8 the picture beside %s is on the screen, clear of the mark and the ball" % what, Rect2(Vector2.ZERO, frame).encloses(piece)
		and not piece.intersects(hit.mark_on(cam, frame)) and not piece.intersects(hit.ball_on(cam)),
		"%s, mark %s, ball %s" % [piece, hit.mark_on(cam, frame), hit.ball_on(cam)])
	_t.check("M8 and it stands close beside %s" % what, piece.grow(NEAR_PX).intersects(hit.mark_on(cam, frame)),
		"%s, mark %s" % [piece, hit.mark_on(cam, frame)])


# A Warden may be drawn by its place and not by its own body.
func _warden_seen(cam: Camera3D, frame: Vector2) -> void:
	var hit = _morning.hit
	var warden = _game.combat.spawn_enemy("warden", _game.ctx.terrain.beacon_point(1))
	await _frames(3)
	_t.check("M8 the Dam's Warden is drawn by its winch", warden.figure().size() > 0 and not warden.figure().has(warden), str(warden.figure()))
	hit.show_hit({"by": "warden", "foe": "dam"}, {"source": "warden", "by": warden, "from": warden.global_position})
	var middle: Vector3 = warden.figure()[0].global_position
	cam.look_at_from_position(middle + Vector3(0.0, -6.0, -45.0), middle)
	var loop: Dictionary = hit.loop_on(cam, frame)
	_t.check("M8 a Warden in the picture gets a loop round what is drawn of it", hit.cut != null and not loop.is_empty()
		and loop["half"].y < frame.y * 0.45 and loop["centre"].distance_to(frame * 0.5) < 80.0, "%s, %s" % [hit.cut, loop])
	_clear(cam, frame, "a Warden")
	warden.queue_free()


func _profiles() -> void:
	var path := DIR + "old-profile.json"
	var profile = Profile.new(path)
	profile.load_profile()
	profile.save()
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	doc.erase("days")
	_write(path, doc)
	var old = Profile.new(path)
	_t.check("M2 a profile from before days loads", old.load_profile() and LastDay.mornings(old) == 0, old.last_error)
	for i in LastDay.KEPT + 3:
		LastDay.note_death(old, "run-%d" % i, "chaser", "E01", "dam", Vector3(i, 0.0, 0.0))
	_t.check("M2 ten days are kept and every morning counted", LastDay.deaths(old).size() == LastDay.KEPT and LastDay.mornings(old) == LastDay.KEPT + 3)
	_t.eq("M2 the last one is the latest", LastDay.last_place(old)["at"], Vector3(LastDay.KEPT + 2, 0.0, 0.0))
	old.save()
	var again = Profile.new(path)
	again.load_profile()
	_t.check("M2 and they come back from the file", LastDay.mornings(again) == LastDay.KEPT + 3 and LastDay.places(again, "dam").size() == LastDay.KEPT)
	var bare: Dictionary = again.days().duplicate(true)
	for row in bare["ends"]:
		row.erase("foe")
	again.set_days(bare)
	_t.check("M2 days from before the pictures load without one", LastDay.deaths(again).size() == LastDay.KEPT and LastDay.last_hit(again)["foe"] == "")
	again.set_days({"mornings": "many", "ends": [1, {"by": 3}, {"by": "chaser", "map": "dam", "at": ["x", 0, 0]}], "run": 7})
	_t.check("M2 a damaged one reads as never", LastDay.mornings(again) == 0 and LastDay.deaths(again).is_empty() and LastDay.last_killer(again) == "")


func _write(path: String, doc: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(doc))
	file.close()


func _lines() -> void:
	var plain := []
	for id in EventKinds.attack_ids():
		var row := EventKinds.attack_row(id)
		if row["allegiance"] == "hostile" and row["owner_kind"] in ["roster", "rogue"] and MossMornings.line({"by": row["owner"], "attack": id}) == MossMornings.PLAIN:
			plain.append(id)
	_t.eq("M7 everything that hits has its line", plain, [])
	var long := []
	for table in [MossMornings.ROWS, MossMornings.BY_THREAT, MossMornings.BY_OWNER, {"": MossMornings.PLAIN}]:
		for key in table:
			var words: String = table[key]
			if words.length() > MossMornings.LONGEST or MorningCard.wrapped(words, MorningCard.CARD.size.x - MorningCard.LINE_AT.x * 2.0).size() > 3:
				long.append(key)
	_t.eq("M7 every line fits the card", long, [])
	_t.eq("M7 nothing known is said plainly", MossMornings.line({}), MossMornings.PLAIN)
	_t.check("M7 a card of thirty-two holes is followed by a fresh one", MorningCard.holes_shown(32) == 32 and MorningCard.holes_shown(33) == 1)
